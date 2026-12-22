import 'package:drift/drift.dart';

import '../../core/activity/ledger.dart';
import '../../core/db/life_database.dart';
import '../../core/clock.dart';
import 'models.dart';

part 'school_operations.dart';
part 'plans.dart';

class FinanceRepository {
  final LifeDatabase db;
  final DeviceClock clock;
  final void Function()? changed;
  FinanceRepository(this.db, this.clock, {this.changed});

  Future<Finance> load() => db.transaction(_read);
  Future<Finance> _read() async {
    final accounts = await db
        .customSelect('SELECT * FROM accounts ORDER BY sort_order,id')
        .get();
    final dues = await db
        .customSelect(
          'SELECT * FROM receivables ORDER BY expected_day IS NULL,expected_day,id DESC',
        )
        .get();
    final entries = await db
        .customSelect('SELECT * FROM finance_entries ORDER BY id')
        .get();
    final pref = await db
        .customSelect("SELECT value FROM preferences WHERE key='hide_balances'")
        .getSingleOrNull();
    return Finance.fromRows(
      accounts,
      dues,
      entries,
      pref?.data['value'] == '1',
      await School.read(db),
    );
  }

  Future<void> _write(
    String key,
    Future<void> Function(Finance, DateTime) action,
  ) async {
    final now = clock();
    require(key.trim().isNotEmpty, 'Missing operation identifier.');
    await db.transaction(() async {
      await db.customStatement(
        'INSERT OR IGNORE INTO finance_operations VALUES(?,?)',
        [key, now.microsecondsSinceEpoch],
      );
      final inserted = await db
          .customSelect('SELECT changes() AS count')
          .getSingle();
      require(
        inserted.read<int>('count') == 1,
        'This operation was already saved.',
      );
      await action(await _read(), now);
      // Validate the complete resulting ledger before committing any leg.
      await _read();
    });
    changed?.call();
  }

  Future<void> hide(bool hidden) async {
    await db.customStatement(
      """INSERT INTO preferences(key,value) VALUES('hide_balances',?)
 ON CONFLICT(key) DO UPDATE SET value=excluded.value""",
      [hidden ? '1' : '0'],
    );
    changed?.call();
  }

  void _active(Finance f, int? id) {
    require(
      id != null && f.accounts[id]?.archived == false,
      'Select an active account.',
    );
  }

  Future<void> account(
    String key,
    String name,
    int icon, {
    int? id,
    int opening = 0,
  }) => _write(key, (f, now) async {
    final label = name.trim();
    require(label.isNotEmpty, 'Enter an account name.');
    require(
      !f.accounts.values.any(
        (a) => a.id != id && a.name.toLowerCase() == label.toLowerCase(),
      ),
      'Choose a different account name.',
    );
    require(icon >= 0, 'Select an icon.');
    if (id != null) {
      _active(f, id);
      require(opening == 0, 'Use an adjustment to change a balance.');
      await db.customStatement('UPDATE accounts SET name=?,icon=? WHERE id=?', [
        label,
        icon,
        id,
      ]);
      return;
    }
    require(opening >= 0 && opening <= maxCentavos, 'Invalid opening balance.');
    await db.customStatement(
      'INSERT INTO accounts(name,icon,sort_order,created_utc) VALUES(?,?,?,?)',
      [label, icon, f.accounts.length, now.microsecondsSinceEpoch],
    );
    if (opening > 0) {
      final row = await db
          .customSelect('SELECT last_insert_rowid() AS id')
          .getSingle();
      await _append(
        key,
        Posting(
          Kind.opening,
          opening,
          'Opening balance',
          credit: row.read<int>('id'),
        ),
        now,
        now,
      );
    }
  });

  Future<void> archive(String key, int id, bool archived) =>
      _write(key, (f, now) async {
        require(
          f.accounts.containsKey(id) && f.balances[id] == 0,
          'Only zero-balance accounts can be archived.',
        );
        await db.customStatement('UPDATE accounts SET archived=? WHERE id=?', [
          archived ? 1 : 0,
          id,
        ]);
      });

  Future<void> move(String key, int id, int direction) =>
      _write(key, (f, now) async {
        final list = f.active;
        final i = list.indexWhere((a) => a.id == id);
        final j = i + direction;
        require(
          i >= 0 && j >= 0 && j < list.length && direction.abs() == 1,
          'Account position has changed.',
        );
        await db.customStatement(
          'UPDATE accounts SET sort_order=? WHERE id=?',
          [list[j].order, id],
        );
        await db.customStatement(
          'UPDATE accounts SET sort_order=? WHERE id=?',
          [list[i].order, list[j].id],
        );
      });

  Future<void> pendingMoney(
    String key,
    String title,
    int expected, {
    String notes = '',
    String payer = '',
    DateTime? date,
    int? id,
  }) => _write(key, (f, now) async {
    require(title.trim().isNotEmpty, 'Enter a title.');
    require(
      expected > 0 && expected <= maxCentavos,
      'Enter a positive amount.',
    );
    final stamp = now.microsecondsSinceEpoch;
    final values = [
      title.trim(),
      expected,
      notes.trim(),
      payer.trim(),
      date?.toIso8601String().substring(0, 10),
      stamp,
    ];
    if (id == null) {
      await db.customStatement(
        'INSERT INTO receivables(title,expected,description,payer,expected_day,updated_utc,created_utc) VALUES(?,?,?,?,?,?,?)',
        [...values, stamp],
      );
    } else {
      require(
        f.dues[id]?.cancelled == false,
        'This entry is no longer editable.',
      );
      await db.customStatement(
        'UPDATE receivables SET title=?,expected=?,description=?,payer=?,expected_day=?,updated_utc=? WHERE id=?',
        [...values, id],
      );
    }
  });

  Future<void> cancel(String key, int id) => _write(key, (f, now) async {
    require(
      (f.dues[id]?.remaining ?? 0) > 0,
      'There is no remaining amount to cancel.',
    );
    await db.customStatement(
      'UPDATE receivables SET cancelled_utc=?,updated_utc=? WHERE id=?',
      [now.microsecondsSinceEpoch, now.microsecondsSinceEpoch, id],
    );
  });

  Future<void> post(String key, Posting posting) =>
      _write(key, (f, now) => _post(key, posting, f, now));

  Future<void> _post(
    String key,
    Posting p,
    Finance f,
    DateTime now, {
    Entry? original,
  }) async {
    require(p.title.trim().isNotEmpty, 'Enter a title.');
    require(p.amount >= 0 && p.amount <= maxCentavos, 'Invalid amount.');
    require(
      p.kind == Kind.adjustment || p.amount > 0,
      'Amount must be positive.',
    );
    require(
      p.kind != Kind.reversal &&
          (p.kind != Kind.opening || original?.kind == Kind.opening),
      'Invalid transaction.',
    );
    final effective = p.effective ?? original?.effective.toLocal() ?? now;
    require(!effective.isAfter(now), 'Use a date and time no later than now.');
    if (p.credit != null) _active(f, p.credit);
    if (p.debit != null) _active(f, p.debit);
    require(p.debit != p.credit, 'Select different accounts.');
    require(
      (p.kind == Kind.receipt) == (p.receivable != null),
      'Invalid payment link.',
    );
    switch (p.kind) {
      case Kind.receipt:
      case Kind.income:
      case Kind.opening:
        require(
          p.credit != null && p.debit == null,
          'Choose the destination account.',
        );
      case Kind.expense:
        require(
          p.debit != null && p.credit == null,
          'Choose the spending account.',
        );
      case Kind.transfer:
        require(p.debit != null && p.credit != null, 'Choose both accounts.');
      case Kind.adjustment:
        require(p.credit != null && p.debit == null, 'Choose one account.');
      case Kind.reversal:
        throw const FinanceError('Invalid operation.');
    }
    if (p.kind == Kind.receipt) {
      final due = f.dues[p.receivable];
      if (due == null || due.cancelled) {
        throw const FinanceError('Payment is no longer pending.');
      }
      final paid = due.paid - (original?.amount ?? 0);
      require(
        original != null || p.expectedPaid == paid,
        'Payment changed. Reopen to review.',
      );
      require(
        p.amount <= due.expected - paid,
        'Payment exceeds the outstanding balance.',
      );
    }
    if (p.kind == Kind.adjustment) {
      final id = p.credit!;
      final prior = original?.prior ?? f.balances[id]!;
      require(
        original != null || p.expectedBalance == prior,
        'Balance changed. Reopen to review.',
      );
      final delta = p.amount - prior;
      require(delta != 0, 'The balance is unchanged.');
      final leg = Posting(
        Kind.adjustment,
        delta.abs(),
        p.title,
        notes: p.notes,
        debit: delta < 0 ? id : null,
        credit: delta > 0 ? id : null,
      );
      return _append(
        key,
        leg,
        now,
        original?.effective.toLocal() ?? now,
        prior: prior,
        target: p.amount,
        replaced: original,
      );
    }
    await _append(key, p, now, effective, replaced: original);
  }

  Future<void> correct(
    String key,
    int id, {
    Posting? replacement,
    String reason = '',
  }) => _write(key, (f, now) async {
    final old = f.entries.where((e) => e.id == id).firstOrNull;
    if (old == null || old.kind == Kind.reversal || f.reversed.contains(id)) {
      throw const FinanceError('This transaction cannot be reversed again.');
    }
    if (old.kind == Kind.income && f.school.links[id] == null) {
      final source = await db
          .customSelect(
            """SELECT m.id FROM reserve_movements m JOIN finance_entries e ON e.operation_key=m.operation_key WHERE e.id=? AND m.amount>0""",
            variables: [Variable(id)],
          )
          .getSingleOrNull();
      if (source != null) {
        final movement = f.school.movements[source.read<int>('id')]!;
        require(
          f.school.left(movement) == 0,
          'Release the linked savings before correcting this income.',
        );
      }
    }
    if (old.debit != null) _active(f, old.debit);
    if (old.credit != null) _active(f, old.credit);
    await _append(
      key,
      Posting(
        Kind.reversal,
        old.amount,
        'Reversal of #$id',
        debit: old.credit,
        credit: old.debit,
        receivable: old.receivable,
        notes: reason,
      ),
      now,
      now,
      reversed: id,
    );
    final link = f.school.links[id];
    if (link != null) {
      await db.customStatement(
        'UPDATE allowance_links SET active=0 WHERE entry_id=?',
        [id],
      );
    }
    if (replacement != null) {
      require(
        replacement.kind == old.kind &&
            replacement.receivable == old.receivable,
        'Invalid correction type.',
      );
      if (old.kind == Kind.adjustment || old.kind == Kind.opening) {
        require(
          replacement.credit == (old.credit ?? old.debit),
          'Keep the original account for this correction.',
        );
      }
      await _post(key, replacement, f, now, original: old);
      if (link != null) {
        await _link(
          key,
          link.day,
          link.expected,
          replacement.amount,
          link.rate,
        );
      }
    }
    if (old.kind == Kind.expense) {
      await _reconcilePlan(id, replacement == null ? null : key);
    }
  });
  Future<void> _append(
    String key,
    Posting p,
    DateTime now,
    DateTime effective, {
    int? prior,
    int? target,
    int? reversed,
    Entry? replaced,
  }) {
    final unchanged =
        replaced != null && effective.isAtSameMomentAs(replaced.effective);
    return db.customStatement(
      """
 INSERT INTO finance_entries(kind,amount,debit,credit,title,notes,effective_utc,local_day,offset_minutes,
 recorded_utc,receivable,prior,target,reversal_of,replacement_of,operation_key)
 VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
 """,
      [
        p.kind.name,
        p.amount,
        p.debit,
        p.credit,
        p.title.trim(),
        p.notes.trim(),
        effective.microsecondsSinceEpoch,
        unchanged ? replaced.day : effective.toIso8601String().substring(0, 10),
        unchanged ? replaced.offset : effective.timeZoneOffset.inMinutes,
        now.microsecondsSinceEpoch,
        p.receivable,
        prior,
        target,
        reversed,
        replaced?.id,
        key,
      ],
    );
  }
}
