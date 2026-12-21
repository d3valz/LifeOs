import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/features/finance/models.dart';
import 'package:life_os/features/finance/repository.dart';

void main() {
  final invalid = throwsA(isA<FinanceError>());
  test('v5 upgrade and reopen keep ledger and contributions', () async {
    final dir = await Directory.systemTemp.createTemp('school_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/test.sqlite');
    final schema = await File('docs/development/schema/v5.sql').readAsString();
    final db = LifeDatabase(
      NativeDatabase(
        file,
        setup: (sql) {
          sql.execute(schema);
          sql.execute("""INSERT INTO preferences VALUES('display_name','Test');
 INSERT INTO finance_operations VALUES('original',1);
 INSERT INTO finance_entries(kind,amount,credit,title,notes,effective_utc,local_day,offset_minutes,recorded_utc,operation_key)
 VALUES('income',50000,1,'Test','',1,'2026-01-01',480,1,'original');""");
        },
      ),
    );
    try {
      final repo = FinanceRepository(db, DateTime.now);
      await repo.createGoal('g', 'Laptop', 50000);
      await repo.contribute('c', 1, 1, 50000);
    } finally {
      await db.close();
    }
    final fresh = LifeDatabase(NativeDatabase.createInBackground(file));
    addTearDown(fresh.close);
    final data = await FinanceRepository(fresh, DateTime.now).load();
    expect(data.available, 50000);
    expect(data.spendable, 0);
    expect(data.school.goals[1]!.reached, isNotNull);
    expect(data.accounts.length, 3);
    expect(
      (await fresh.customSelect('SELECT value FROM preferences').getSingle())
          .data['value'],
      'Test',
    );
  });
  group('school', () {
    late LifeDatabase db;
    late FinanceRepository r;
    late DateTime now;
    setUp(() {
      now = DateTime(2026, 12, 21, 12, 15, 1, 234, 567);
      db = LifeDatabase(NativeDatabase.memory());
      r = FinanceRepository(db, () => now);
    });
    tearDown(() => db.close());
    Future<void> setup(int rate) =>
        r.configureSchool('config$rate', mask: 23, amount: 30000, rate: rate);
    test('forecasts, date exceptions, manual confirmation, duplicate guard and rate snapshots', () async {
      final days = List.generate(7, (i) => calendarDay(now, i));
      var f = await r.load();
      expect(days.map(f.school.expected), [
        30000,
        30000,
        30000,
        0,
        30000,
        0,
        0,
      ]);
      expect(f.school.rate, isNull);
      await expectLater(r.receiveAllowance('none', now, 30000, 1), invalid);
      await setup(50);
      await r.exception('s', days[1], amount: 0, reason: 'Suspension');
      f = await r.load();
      expect(days.map(f.school.expected).reduce((a, b) => a + b), 90000);
      expect(f.available + f.pending + f.projected, 0);
      expect(f.school.allocations, isEmpty);
      await expectLater(
        r.receiveAllowance('future', days[2], 30000, 1),
        invalid,
      );
      now = days.last;
      await expectLater(r.receiveAllowance('skip', days[1], 30000, 1), invalid);
      for (final i in [0, 2, 4]) {
        await r.receiveAllowance('income$i', days[i], 30000, 1);
      }
      await expectLater(
        r.receiveAllowance('again', days[0], 30000, 1),
        invalid,
      );
      f = await r.load();
      expect(f.available, 90000);
      expect(f.entries.length, 3);
      expect(
        f.school.allocations.values
            .map((a) => a.plannedSaving)
            .reduce((a, b) => a + b),
        45000,
      );
      await setup(40);
      now = calendarDay(now, 1);
      await r.receiveAllowance('next', now, 30000, 2);
      f = await r.load();
      expect(f.school.allocations[schoolDay(now)]!.plannedSaving, 12000);
      expect(f.school.allocations[schoolDay(days.first)]!.plannedSaving, 15000);
      expect(f.reserved, 0);
      expect(savingShare(1, 50), 1);
      expect(savingShare(1, 0), 0);
      expect(
        await db.customSelect('SELECT * FROM activity_records').get(),
        isEmpty,
      );
    });
    test(
      'explicit spending, corrections and linked savings never count twice',
      () async {
        await setup(50);
        final day = schoolDay(now);
        await r.receiveAllowance('pay', now, 30001, 3);
        await r.spendAllowance('snack', day, 5000, 'Snack');
        await r.createGoal('goal', 'Book', 20000);
        await r.contribute('save', 1, 3, 10000, allowanceDay: day);
        await r.post(
          'unrelated',
          const Posting(Kind.expense, 500, 'Other', debit: 3),
        );
        var f = await r.load();
        final a = f.school.allocations[day]!;
        expect(
          [a.plannedSaving, a.plannedSpending, a.spent, a.saved, a.unallocated],
          [15001, 15000, 5000, 10000, 15001],
        );
        await expectLater(r.correct('undo', 1), invalid);
        await expectLater(
          r.spendAllowance('over', day, 15002, 'Extra'),
          invalid,
        );
        await setup(40);
        await r.correct(
          'fix',
          1,
          replacement: const Posting(Kind.income, 25000, 'Updated', credit: 3),
        );
        f = await r.load();
        expect(f.school.allocations[day]!.plannedSaving, 12500);
        await r.correct('undoExpense', 2);
        await r.release('out', 1, 5000);
        f = await r.load();
        expect(f.school.allocations[day]!.unallocated, 20000);
        expect(f.available, 24500);
        expect(f.reserved, 5000);
      },
    );
    test(
      'reserve across accounts, prevent overspend, revoke and re-fund once',
      () async {
        await r.post(
          'i',
          const Posting(Kind.income, 50000, 'Funds', credit: 1),
        );
        await r.createGoal('g', 'School', 50000);
        await r.createGoal('g2', 'Other', 1000);
        await r.contribute('one', 1, 1, 50000);
        var f = await r.load();
        expect([f.available, f.spendable, f.reserved], [50000, 0, 50000]);
        expect(f.school.goals[1]!.reached, now.microsecondsSinceEpoch);
        await expectLater(r.contribute('one', 1, 1, 1), invalid);
        await expectLater(r.contribute('two', 2, 1, 1), invalid);
        await expectLater(r.correct('undo', 1), invalid);
        for (final p in [
          const Posting(Kind.expense, 1, 'Spend', debit: 1),
          const Posting(Kind.transfer, 1, 'Move', debit: 1, credit: 2),
          const Posting(
            Kind.adjustment,
            10,
            'Change',
            credit: 1,
            expectedBalance: 50000,
          ),
        ]) {
          await expectLater(r.post('bad', p), invalid);
        }
        final first = await db
            .customSelect('SELECT * FROM activity_records')
            .getSingle();
        expect(first.data['completed_utc'], now.microsecondsSinceEpoch);
        expect(first.data['achieved_goal_id'], 1);
        await r.release('out', 1, 1000);
        expect((await r.load()).school.goals[1]!.reached, isNull);
        expect(
          (await db.customSelect('SELECT * FROM activity_records').getSingle())
              .data['achieved_goal_id'],
          isNull,
        );
        await r.post(
          't',
          const Posting(Kind.transfer, 1000, 'Move', debit: 1, credit: 2),
        );
        now = DateTime(2027, 1, 1, 0, 0, 1);
        await r.contribute('again', 1, 2, 1000);
        f = await r.load();
        expect(f.school.goals[1]!.reached, now.microsecondsSinceEpoch);
        expect(
          await db
              .customSelect(
                'SELECT * FROM savings_milestones WHERE revoked_utc IS NULL',
              )
              .get(),
          hasLength(1),
        );
        expect(
          await db.customSelect('SELECT * FROM activity_records').get(),
          hasLength(2),
        );
        await r.release('undoLast', 3, 1000, undo: true);
        expect((await r.load()).school.goals[1]!.reached, isNull);
        expect(
          await db
              .customSelect(
                "SELECT * FROM activity_records WHERE status='active'",
              )
              .get(),
          hasLength(1),
        );
      },
    );
    test(
      'conditional estimate, zero rate, exceptions and term bounds',
      () async {
        await r.createGoal('g', 'Goal', 30000);
        await setup(0);
        expect((await r.load()).school.estimate(1, now), isNull);
        await setup(50);
        await r.exception(
          'skip',
          calendarDay(now, 1),
          amount: 0,
          reason: 'Holiday',
        );
        expect((await r.load()).school.estimate(1, now), calendarDay(now, 4));
        await r.configureSchool(
          'new',
          mask: 8,
          amount: 12345,
          rate: 100,
          end: calendarDay(now, 4),
        );
        final school = (await r.load()).school;
        expect(school.expected(calendarDay(now, 3)), 12345);
        expect(school.estimate(1, now), isNull);
      },
    );
    test(
      'activity failure rolls back reserves, idempotency and achievement',
      () async {
        await r.post('i', const Posting(Kind.income, 500, 'Test', credit: 1));
        await r.createGoal('g', 'Goal', 500);
        await db.customStatement(
          "CREATE TRIGGER fail BEFORE INSERT ON savings_milestones BEGIN SELECT RAISE(ABORT,'fixture'); END",
        );
        await expectLater(r.contribute('c', 1, 1, 500), throwsA(anything));
        expect((await r.load()).reserved, 0);
        expect(
          await db.customSelect('SELECT * FROM activity_records').get(),
          isEmpty,
        );
        await db.customStatement('DROP TRIGGER fail');
        await r.contribute('c', 1, 1, 500);
      },
    );
  });
}
