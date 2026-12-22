import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/features/finance/models.dart';
import 'package:life_os/features/finance/repository.dart';

void main() {
  final invalid = throwsA(isA<FinanceError>());
  test('PHP centavos without floating point', () {
    expect(parseMoney('0.01'), 1);
    expect(parseMoney('18,000.5'), 1800050);
    expect(php(1800050), '₱18,000.50');
    for (final text in [
      '0',
      '-1',
      '1,00',
      '0.001',
      'NaN',
      '1e3',
      '9999999999999999999999',
      '',
    ]) {
      expect(() => parseMoney(text), invalid);
    }
  });
  test(
    'v4 upgrade retains data, opening once, balances and mask reopen',
    () async {
      final dir = await Directory.systemTemp.createTemp('finance_test');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/finance.sqlite');
      final sql = await File('docs/development/schema/v4.sql').readAsString();
      final db = LifeDatabase(
        NativeDatabase(
          file,
          setup: (s) {
            s.execute(sql);
            s.execute(
              "INSERT INTO preferences VALUES('display_name','Test'); INSERT INTO events(title,day,description,pinned) VALUES('Event','2026-01-01','',0)",
            );
          },
        ),
      );
      try {
        final r = FinanceRepository(db, DateTime.now);
        expect((await r.load()).active.map((a) => a.name), [
          'Online Bank',
          'Bank',
          'Cash',
        ]);
        expect((await r.load()).entries, isEmpty);
        await r.account('a', 'Other', 2, opening: 1);
        await expectLater(r.account('a', 'Other 2', 2, opening: 1), invalid);
        await r.account('b', 'Wallet', 3, id: 4);
        await r.move('c', 4, -1);
        await r.hide(true);
      } finally {
        await db.close();
      }
      final fresh = LifeDatabase(NativeDatabase.createInBackground(file));
      addTearDown(fresh.close);
      final data = await FinanceRepository(fresh, DateTime.now).load();
      expect(data.active[2].name, 'Wallet');
      expect(data.hidden, true);
      expect(data.entries.single.kind, Kind.opening);
      expect(data.available, 1);
      expect(
        (await fresh.customSelect('SELECT title FROM events').getSingle())
            .data['title'],
        'Event',
      );
    },
  );
  group('finance', () {
    late LifeDatabase db;
    late FinanceRepository r;
    late DateTime now;
    setUp(() {
      now = DateTime(2026, 12, 21, 11);
      db = LifeDatabase(NativeDatabase.memory());
      r = FinanceRepository(db, () => now);
    });
    tearDown(() => db.close());
    test('income, expense, transfer, archive, audit and filters', () async {
      await r.post(
        'i',
        const Posting(Kind.income, 100000, 'Income', credit: 1),
      );
      await r.post('e', const Posting(Kind.expense, 15000, 'Fare', debit: 1));
      await r.post(
        't',
        const Posting(Kind.transfer, 50000, 'Move', debit: 1, credit: 2),
      );
      var f = await r.load();
      expect(f.balances, {1: 35000, 2: 50000, 3: 0});
      expect(f.available, 85000);
      expect(f.history(account: 2, kind: Kind.transfer).single.net, 0);
      expect(f.history(from: '2026-12-22'), isEmpty);
      await expectLater(r.archive('a', 1, true), invalid);
      await r.archive('a', 3, true);
      for (final posting in [
        const Posting(Kind.transfer, 1, 'Self', debit: 1, credit: 1),
        const Posting(Kind.expense, 35001, 'Too much', debit: 1),
        const Posting(Kind.income, 1, 'Archived', credit: 3),
        const Posting(Kind.income, -1, 'Negative', credit: 1),
      ]) {
        await expectLater(r.post('bad', posting), invalid);
      }
      await expectLater(r.correct('undo', 1), invalid);
      await r.correct(
        'fix',
        1,
        replacement: const Posting(Kind.income, 110000, 'Corrected', credit: 1),
      );
      f = await r.load();
      expect(f.available, 95000);
      expect(f.entries.length, 5);
      expect(f.recent.map((entry) => entry.id), [5, 4, 3, 2, 1]);
      expect(f.reversed, {1});
      await expectLater(r.correct('again', 1), invalid);
      await r.archive('restore', 3, false);
      expect((await r.load()).active.length, 3);
    });
    test('partial/full receipt, replay, cancellation and correction', () async {
      await r.post(
        'open',
        const Posting(
          Kind.adjustment,
          1800000,
          'Start',
          credit: 1,
          expectedBalance: 0,
        ),
      );
      await r.pendingMoney('d', 'Debt', 350000);
      await r.pendingMoney('s', 'Second', 85000);
      var f = await r.load();
      expect([f.available, f.pending, f.projected], [1800000, 435000, 2235000]);
      const payment = Posting(
        Kind.receipt,
        100000,
        'Payment',
        credit: 1,
        receivable: 1,
        expectedPaid: 0,
      );
      await r.post('pay', payment);
      await expectLater(r.post('pay', payment), invalid);
      await expectLater(r.post('stale', payment), invalid);
      f = await r.load();
      expect([f.available, f.pending, f.projected], [1900000, 335000, 2235000]);
      expect(f.dues[1]!.remaining, 250000);
      await expectLater(r.pendingMoney('low', 'Debt', 99999, id: 1), invalid);
      for (final n in [0, -1, 250001]) {
        await expectLater(
          r.post(
            'bad',
            Posting(
              Kind.receipt,
              n,
              'Invalid',
              credit: 1,
              receivable: 1,
              expectedPaid: 100000,
            ),
          ),
          invalid,
        );
      }
      await r.post(
        'full',
        const Posting(
          Kind.receipt,
          250000,
          'Full',
          credit: 2,
          receivable: 1,
          expectedPaid: 100000,
        ),
      );
      expect((await r.load()).dues[1]!.status, 'Received');
      await r.correct(
        'fix',
        3,
        replacement: const Posting(
          Kind.receipt,
          150000,
          'Corrected',
          credit: 3,
          receivable: 1,
        ),
      );
      f = await r.load();
      expect(f.dues[1]!.remaining, 100000);
      expect(f.balances[2], 0);
      expect(f.balances[3], 150000);
      await r.cancel('cancel', 1);
      expect((await r.load()).pending, 85000);
      expect((await r.load()).available, 2050000);
      expect(
        await db.customSelect('SELECT * FROM activity_records').get(),
        isEmpty,
      );
    });
    test(
      'failed correction rolls back both entries and operation key',
      () async {
        await r.post('i', const Posting(Kind.income, 50, 'First', credit: 1));
        await db.customStatement(
          "CREATE TRIGGER fail BEFORE INSERT ON finance_entries WHEN NEW.replacement_of IS NOT NULL BEGIN SELECT RAISE(ABORT,'test'); END",
        );
        Future<void> fix() => r.correct(
          'fix',
          1,
          replacement: const Posting(Kind.income, 100, 'Next', credit: 2),
        );
        await expectLater(fix(), throwsA(anything));
        expect((await r.load()).entries.length, 1);
        await db.customStatement('DROP TRIGGER fail');
        await fix();
        expect((await r.load()).balances[2], 100);
      },
    );
    test(
      'concurrent taps with distinct keys cannot replay a partial receipt',
      () async {
        await r.pendingMoney('due', 'To receive', 1000);
        const payment = Posting(
          Kind.receipt,
          100,
          'Paid',
          credit: 2,
          receivable: 1,
          expectedPaid: 0,
        );
        Future<bool> submit(String key) async {
          try {
            await r.post(key, payment);
            return true;
          } on FinanceError {
            return false;
          }
        }

        final saved = await Future.wait([submit('first'), submit('second')]);
        expect(saved.where((value) => value), hasLength(1));
        final result = await r.load();
        expect(result.entries, hasLength(1));
        expect(result.available, 100);
        expect(result.dues[1]!.remaining, 900);
        await r.correct('undo', result.entries.single.id);
        final restored = await r.load();
        expect(restored.available, 0);
        expect(restored.dues[1]!.remaining, 1000);
      },
    );
    test(
      'a failed receipt leaves no operation, credit or payment link',
      () async {
        await r.pendingMoney('p', 'Test', 50);
        await db.customStatement(
          "CREATE TRIGGER abort_payment AFTER INSERT ON finance_entries BEGIN SELECT RAISE(ABORT,'test'); END",
        );
        await expectLater(
          r.post(
            'pay',
            const Posting(
              Kind.receipt,
              50,
              'Test',
              credit: 1,
              receivable: 1,
              expectedPaid: 0,
            ),
          ),
          throwsA(anything),
        );
        final f = await r.load();
        expect(f.available, 0);
        expect(f.pending, 50);
        expect(f.entries, isEmpty);
        expect(
          await db
              .customSelect(
                "SELECT * FROM finance_operations WHERE operation_key='pay'",
              )
              .get(),
          isEmpty,
        );
      },
    );
    test('effective-date validation and history filters', () async {
      await r.post('i', const Posting(Kind.income, 100, 'Test', credit: 1));
      await expectLater(
        r.post('missing', const Posting(Kind.income, 100, 'Test', credit: 99)),
        invalid,
      );
      await expectLater(
        r.post(
          'past',
          Posting(
            Kind.expense,
            1,
            'Test',
            debit: 1,
            effective: now.subtract(const Duration(days: 1)),
          ),
        ),
        invalid,
      );
      await expectLater(
        r.post(
          'future',
          Posting(
            Kind.expense,
            1,
            'Test',
            debit: 1,
            effective: now.add(const Duration(days: 1)),
          ),
        ),
        invalid,
      );
      now = DateTime(2026, 12, 23);
      await r.post(
        'backdate',
        Posting(
          Kind.expense,
          40,
          'Test',
          debit: 1,
          effective: DateTime(2026, 12, 22),
        ),
      );
      final f = await r.load();
      expect(
        f
            .history(
              from: '2026-12-22',
              to: '2026-12-22',
              account: 1,
              kind: Kind.expense,
            )
            .single
            .recorded,
        now.toUtc(),
      );
      expect(f.closes(), {'2026-12-21': 100, '2026-12-22': 60});
      await expectLater(
        r.correct(
          'correction',
          1,
          replacement: const Posting(Kind.income, 10, 'Lower', credit: 1),
        ),
        invalid,
      );
      expect((await r.load()).available, 60);
    });
    test('adjustments and change days survive year boundaries', () async {
      await r.post('i', const Posting(Kind.income, 123, 'Initial', credit: 2));
      now = DateTime(2027, 1, 2);
      await r.post(
        'a',
        const Posting(
          Kind.adjustment,
          15,
          'Count',
          credit: 2,
          expectedBalance: 123,
        ),
      );
      var f = await r.load();
      expect(f.closes(), {'2026-12-21': 123, '2027-01-02': 15});
      expect(f.entries.last.net, -108);
      await r.correct('undo', 2);
      f = await r.load();
      expect(f.available, 123);
      expect(f.closes(), {'2026-12-21': 123});
    });
  });
}
