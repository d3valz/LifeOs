import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/core/activity/ledger.dart';
import 'package:life_os/features/finance/models.dart';
import 'package:life_os/features/finance/repository.dart';
import 'package:life_os/features/home/tasks.dart';
import 'package:life_os/features/planner/repository.dart';
import 'package:life_os/features/vault/archive.dart';
import 'package:life_os/features/settings/backup.dart';

void main() {
  late LifeDatabase db;
  late FinanceRepository repo;
  late DateTime now;
  final rejected = throwsA(isA<FinanceError>());
  setUp(() {
    now = DateTime(2026, 12, 21, 23, 59, 59, 123, 456);
    db = LifeDatabase(NativeDatabase.memory());
    repo = FinanceRepository(db, () => now);
  });
  tearDown(() => db.close());
  test('daily deletion revokes provisional, rollover preserves history, manual removal is isolated', () async {
    final t = TaskRepository(db, () => now);
    for (final name in ['Test', 'Real']) {
      await t.save(TaskDraft(name, dayKey(now)));
      await t.setDone((await t.load(now)).tasks.last, true);
    }
    expect(await activities(db), hasLength(2));
    await t.delete((await t.load(now)).tasks.first);
    final row = (await activities(db)).single;
    expect(row['finalized'], 0);
    final stamp = now.microsecondsSinceEpoch;
    final task = (await t.load(now)).tasks.single;
    now = DateTime(2026, 12, 22);
    await ActivityLedger(db).finalize(now);
    await t.delete(task);
    final saved = (await activities(db)).single;
    expect(saved['finalized'], 1);
    expect(saved['completed_utc'], stamp);
    await ActivityLedger(db).remove(saved['id'], stamp, now);
    expect(await activities(db), isEmpty);
    expect(await db.customSelect('SELECT * FROM tasks').get(), hasLength(2));
  });
  test('weekly deletion today revokes and later changes preserve one finalized occurrence', () async {
    final p = PlannerRepository(db, () => now);
    for (final title in ['One', 'Two']) {
      await p.saveWeekly(title: title, description: '', repeating: false);
      await p.complete(
        (await p.weeks()).current.firstWhere((e) => e.title == title),
        true,
      );
    }
    await p.deleteWeekly((await p.weeks()).current.last);
    expect(await activities(db), hasLength(1));
    final stamp = now.microsecondsSinceEpoch;
    now = DateTime(2026, 12, 22);
    await ActivityLedger(db).finalize(now);
    await p.complete((await p.weeks()).current.single, false);
    await p.complete((await p.weeks()).current.single, true);
    await p.deleteWeekly((await p.weeks()).current.single);
    expect((await activities(db)).single['completed_utc'], stamp);
  });
  test(
    'new money vs existing money, rollback, idempotency, releases and reversal',
    () async {
      await repo.createGoal('g', 'Books', 12000);
      await repo.contribute('fresh', 1, 3, 6000, newFunds: true);
      await expectLater(
        repo.contribute('fresh', 1, 3, 6000, newFunds: true),
        rejected,
      );
      await expectLater(
        repo.contribute('above', 1, 3, 7000, newFunds: true),
        rejected,
      );
      final first = await repo.load();
      expect(first.available, 6000);
      expect(first.spendable, 0);
      await expectLater(
        repo.correct('invalid', first.entries.single.id),
        rejected,
      );
      await repo.release('rel', 1, 3000);
      await repo.contribute('existing', 1, 3, 3000);
      expect((await repo.load()).entries, hasLength(1));
      expect((await repo.load()).reserved, 6000);
      await repo.release('rel2', 1, 3000);
      await repo.release('rel3', 3, 3000);
      await repo.correct('reverse', first.entries.single.id);
      expect((await repo.load()).available, 0);
    },
  );
  test('late direct allowance reserves once, snapshots rates and rolls back both legs', () async {
    final monday = now;
    await repo.configureSchool('setup', mask: 23, amount: 30000, rate: 50);
    await repo.createGoal('g', 'Books', 18000);
    now = DateTime(2026, 12, 22);
    await repo.exception('skip', now, reason: 'Holiday', amount: 0);
    expect((await repo.load()).school.expected(now), 0);
    await expectLater(
      repo.receiveAllowance('large', monday, 40000, 3, goal: 1),
      rejected,
    );
    expect((await repo.load()).entries, isEmpty);
    await repo.receiveAllowance('paid', monday, 30001, 3, goal: 1);
    await expectLater(
      repo.receiveAllowance('twice', monday, 30001, 3),
      rejected,
    );
    await repo.split('change', 25);
    final f = await repo.load();
    final a = f.school.allocations[dayKey(monday)]!;
    expect(f.available, 30001);
    expect(f.spendable, 15000);
    expect(f.entries, hasLength(1));
    expect(a.plannedSaving, 15001);
    expect(a.plannedSpending, 15000);
    expect(a.saved, 15001);
    expect(a.unallocated, 15000);
    expect(f.school.rate, 25);
    expect(
      (await activities(db)).single['completed_utc'],
      now.microsecondsSinceEpoch,
    );
    await expectLater(repo.correct('reverse', a.receipt.id), rejected);
    await repo.release('release', 1, 15001);
    await repo.correct('reverse', a.receipt.id);
    expect((await repo.load()).school.allocations, isEmpty);
  });
  test(
    'a past task survives later undo and removing a different historical entry',
    () async {
      final t = TaskRepository(db, () => now);
      for (final name in ['Keep', 'Remove']) {
        await t.save(TaskDraft(name, dayKey(now)));
        await t.setDone((await t.load(now)).tasks.last, true);
      }
      final task = (await t.load(now)).tasks.first;
      final stamp = now.microsecondsSinceEpoch;
      now = DateTime(2026, 12, 22);
      await ActivityLedger(db).finalize(now);
      await t.setDone(task, false);
      final target = (await activities(db))
          .firstWhere((r) => r['title_snapshot'] == 'Remove');
      await ActivityLedger(db).remove(target['id'], stamp, now);
      final saved = (await activities(db)).single;
      expect(saved['title_snapshot'], 'Keep');
      expect(saved['completed_utc'], stamp);
      expect(
        await db
            .customSelect("SELECT id FROM tasks WHERE deleted_utc IS NULL")
            .get(),
        hasLength(2),
      );
    },
  );
  test('v10 upgrade, purchase forecast, atomic payment, corrections, reopen and backup', () async {
    final dir = await Directory.systemTemp.createTemp('plans');
    final file = File('${dir.path}/test.db');
    final sql = await File('docs/development/schema/v10.sql').readAsString();
    await db.close();
    db = LifeDatabase(NativeDatabase(file, setup: (d) => d.execute(sql)));
    repo = FinanceRepository(db, () => now);
    await repo.post(
      'income',
      const Posting(Kind.income, 50000, 'Test', credit: 3),
    );
    await repo.createGoal('goal', 'Books', 15000);
    await repo.contribute('save', 1, 3, 10000);
    await repo.savePlan(
      'a',
      'Expense',
      24500,
      preferred: 3,
      due: now,
      status: 'Ordered',
    );
    await repo.savePlan('b', 'Other', 20000);
    final first = (await repo.plans()).first;
    expect(
      Forecast(await repo.plans(), await repo.load()).projectedFree,
      -4500,
    );
    await repo.selectPlan('deselect', (await repo.plans()).last, false);
    final forecast = Forecast(await repo.plans(), await repo.load());
    expect(forecast.fraction, 0.6125);
    expect(forecast.projectedFree, 15500);
    expect(forecast.projectedOwned, 25500);
    await expectLater(repo.payPlan('over', first, 40001, 3), rejected);
    expect((await repo.plans()).first.status, 'Ordered');
    await repo.payPlan('payment', first, 24000, 3);
    await expectLater(repo.payPlan('again', first, 24000, 3), rejected);
    expect((await repo.load()).available, 26000);
    expect(await activities(db), hasLength(1));
    await db.close();
    db = LifeDatabase(NativeDatabase(file));
    repo = FinanceRepository(db, () => now);
    final paid = (await repo.plans()).first;
    expect(paid.status, 'Paid');
    await validate(await snapshot(db));
    await repo.correct(
      'changed',
      paid.entry!,
      replacement: const Posting(Kind.expense, 23000, 'Expense', debit: 3),
    );
    expect((await repo.load()).available, 27000);
    await repo.correct('reversed', (await repo.plans()).first.entry!);
    expect((await repo.plans()).first.status, 'Ordered');
    expect((await repo.load()).available, 50000);
    await repo.deletePlan('delete', (await repo.plans()).first);
    expect(await repo.plans(), hasLength(1));
    await db.close();
    await dir.delete(recursive: true);
    db = LifeDatabase(NativeDatabase.memory());
  });
}
