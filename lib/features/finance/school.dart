part of 'models.dart';

String schoolDay(DateTime date) => date.toIso8601String().substring(0, 10);
DateTime calendarDay(DateTime date, int offset) =>
    DateTime(date.year, date.month, date.day + offset);
int savingShare(int cents, int percent) => (cents * percent + 50) ~/ 100;

class SchoolRule {
  final String effective;
  final int mask, amount;
  final String? start, end;
  SchoolRule(QueryRow row)
    : effective = row.read('effective_day'),
      mask = row.read('weekday_mask'),
      amount = row.read('amount'),
      start = row.readNullable('term_start'),
      end = row.readNullable('term_end');
  bool includes(int weekday) => mask & (1 << (weekday - 1)) != 0;
  int expected(DateTime date) {
    final key = schoolDay(date);
    if (start != null && key.compareTo(start!) < 0 ||
        end != null && key.compareTo(end!) > 0) {
      return 0;
    }
    return includes(date.weekday) ? amount : 0;
  }
}

class DayException {
  final int amount;
  final String reason, note;
  DayException(QueryRow row)
    : amount = row.read('amount'),
      reason = row.read('reason'),
      note = row.read('note');
}

class SchoolEntry {
  final String day;
  final int id, expected, amount, account;
  final int? rate, saving;
  SchoolEntry(QueryRow row)
    : day = row.read('day'),
      id = row.read('entry_id'),
      amount = row.read('amount'),
      expected = row.read('expected'),
      account = row.read('account'),
      rate = row.readNullable('rate'),
      saving = row.readNullable('saving');
}

class Goal {
  final int id, target;
  final String title;
  final String? deadline;
  final int? reached;
  final String description, icon;
  Goal(QueryRow row)
    : id = row.read('id'),
      target = row.read('target'),
      description = row.read('description'),
      icon = row.read('icon'),
      title = row.read('title'),
      deadline = row.readNullable('deadline'),
      reached = row.readNullable('reached_utc');
}

class Movement {
  final int id, goal, account, amount, stamp, offset;
  final int? original;
  final bool undo;
  final String? allowance;
  Movement(QueryRow row)
    : id = row.read('id'),
      goal = row.read('goal_id'),
      account = row.read('account_id'),
      amount = row.read('amount'),
      stamp = row.read('confirmed_utc'),
      offset = row.read('offset_minutes'),
      original = row.readNullable('original_id'),
      undo = row.read<int>('undo') == 1,
      allowance = row.readNullable('allowance_day');
  DateTime get localTime => DateTime.fromMicrosecondsSinceEpoch(
    stamp,
    isUtc: true,
  ).add(Duration(minutes: offset));
}

class Allocation {
  final SchoolEntry receipt;
  final int spent, saved;
  Allocation(this.receipt, this.spent, this.saved);
  int get received => receipt.amount;
  int get plannedSaving => receipt.saving!;
  int get plannedSpending => received - plannedSaving;
  int get unallocated => received - spent - saved;
  int get remainingSpend => (plannedSpending - spent).clamp(0, unallocated);
}

class School {
  final List<SchoolRule> rules;
  final Map<String, DayException> exceptions;
  final Map<int, SchoolEntry> links;
  final Map<int, Goal> goals;
  final Map<int, Movement> movements;
  final int? rate;
  final allocations = <String, Allocation>{};
  final _accounts = <int, int>{},
      _goals = <int, int>{},
      _released = <int, int>{};
  int get reserved => _accounts.values.fold(0, (v, a) => v + a);
  int inAccount(int id) => _accounts[id] ?? 0;
  int inGoal(int id) => _goals[id] ?? 0;
  int left(Movement deposit) => deposit.amount - (_released[deposit.id] ?? 0);
  School._(
    this.rules,
    this.exceptions,
    this.links,
    this.goals,
    this.movements,
    this.rate,
  );

  static Future<School> read(GeneratedDatabase db) async {
    final rules = await db
        .customSelect(
          'SELECT * FROM allowance_rules ORDER BY effective_day DESC',
        )
        .map(SchoolRule.new)
        .get();
    final exceptions = await db
        .customSelect('SELECT * FROM allowance_exceptions')
        .get();
    final entries = await db
        .customSelect("""
 SELECT a.*,e.amount,coalesce(e.credit,e.debit) AS account FROM allowance_links a
 JOIN finance_entries e ON e.id=a.entry_id WHERE a.active=1 ORDER BY a.day DESC
 """)
        .map(SchoolEntry.new)
        .get();
    final goals = await db
        .customSelect("""
 SELECT g.*,m.reached_utc FROM savings_goals g LEFT JOIN savings_milestones m
 ON m.goal_id=g.id AND m.revoked_utc IS NULL ORDER BY g.id
 """)
        .map(Goal.new)
        .get();
    final movements = await db
        .customSelect('SELECT * FROM reserve_movements ORDER BY id DESC')
        .map(Movement.new)
        .get();
    final pref = await db
        .customSelect(
          "SELECT value FROM preferences WHERE key='saving_percent'",
        )
        .getSingleOrNull();
    return School._(
      rules,
      {for (final r in exceptions) r.read<String>('day'): DayException(r)},
      {for (final e in entries) e.id: e},
      {for (final g in goals) g.id: g},
      {for (final m in movements) m.id: m},
      pref == null ? null : int.parse(pref.read('value')),
    );
  }

  void validate(Map<int, int> balances) {
    final receipts = {
      for (final e in links.values)
        if (e.rate != null) e.day: e,
    };
    final spent = <String, int>{}, saved = <String, int>{};
    void track(Map<String, int> sums, String day, int amount, int account) {
      require(
        receipts[day]?.account == account,
        'Undo linked expenses and release linked savings before changing this receipt or account.',
      );
      sums[day] = (sums[day] ?? 0) + amount;
    }

    for (final e in links.values) {
      if (e.rate == null) track(spent, e.day, e.amount, e.account);
    }
    for (final m in movements.values) {
      if (m.original != null) {
        _released[m.original!] = (_released[m.original!] ?? 0) - m.amount;
      }
    }
    for (final m in movements.values.where((m) => m.amount > 0)) {
      final amount = left(m);
      require(amount >= 0, 'Release exceeds this contribution.');
      if (amount == 0) continue;
      _accounts[m.account] = inAccount(m.account) + amount;
      _goals[m.goal] = inGoal(m.goal) + amount;
      if (m.allowance != null) track(saved, m.allowance!, amount, m.account);
    }
    for (final a in _accounts.entries) {
      require(
        a.value <= balances[a.key]!,
        'This would spend reserved savings. Release funds first.',
      );
    }
    for (final receipt in receipts.values) {
      final day = receipt.day;
      final allocation = Allocation(receipt, spent[day] ?? 0, saved[day] ?? 0);
      require(
        allocation.unallocated >= 0,
        'Amount exceeds unallocated allowance.',
      );
      allocations[day] = allocation;
    }
  }

  SchoolRule rule(DateTime date) =>
      rules.firstWhere((r) => r.effective.compareTo(schoolDay(date)) <= 0);
  int expected(DateTime date) {
    final day = schoolDay(date);
    return allocations[day]?.receipt.expected ??
        exceptions[day]?.amount ??
        rule(date).expected(date);
  }

  // Forecast only future unconfirmed dates. Use calendar arithmetic across DST.
  DateTime? estimate(int goal, DateTime now) {
    var left = goals[goal]!.target - inGoal(goal);
    if (left <= 0 || rate == null || rate == 0) return null;
    final limit = DateTime(now.year + 10, now.month, now.day);
    for (
      var day = calendarDay(now, 1);
      !day.isAfter(limit);
      day = calendarDay(day, 1)
    ) {
      if (allocations.containsKey(schoolDay(day))) continue;
      left -= savingShare(expected(day), rate!);
      if (left <= 0) return day;
    }
    return null;
  }
}
