import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/features/home/tasks.dart';

void main() {
  late DateTime now;
  late LifeDatabase db;
  late TaskRepository repo;
  setUp(() {
    now = DateTime(2024, 2, 26, 9);
    db = LifeDatabase(NativeDatabase.memory());
    repo = TaskRepository(db, () => now);
  });
  tearDown(() => db.close());
  Future<Task> first() async => (await repo.load(now)).tasks.first;
  Future<Map<String, Object?>> activity() async =>
      (await db.customSelect('SELECT * FROM activity_records').getSingle())
          .data;
  test(
    'Home loads Monday through Sunday without losing recovery or history',
    () async {
      for (final delta in [-1, 0, 6, 7]) {
        await repo.save(TaskDraft('Day $delta', dayKey(shift(now, delta))));
      }
      final home = await repo.load(now, weekOnly: true);
      expect(home.stats.keys, ['2024-03-03', '2024-02-26']);
      expect(home.yesterday.single.draft.title, 'Day -1');
      expect((await repo.load(now)).stats, hasLength(4));
      now = shift(now, 6);
      expect(
        (await repo.load(now, weekOnly: true)).stats.keys,
        home.stats.keys,
      );
    },
  );

  test('progress, edit, move, delete and undo', () async {
    Future<int> percent() async =>
        (await repo.load(now)).stats[dayKey(now)]?.percent ?? 0;
    for (var i = 0; i < 4; i++) {
      await repo.save(TaskDraft('Task $i', dayKey(now)));
    }
    await repo.setDone(await first(), true);
    expect(await percent(), 25);
    for (final task in (await repo.load(now)).tasks) {
      await repo.setDone(task, true);
    }
    expect(await percent(), 100);
    await repo.save(TaskDraft('Another', dayKey(now)));
    expect(await percent(), 80);
    await repo.setDone(await first(), false);
    expect(await percent(), 60);
    await repo.save(
      const TaskDraft('Edited', '2024-02-27', minute: 720, priority: 'High'),
      original: await first(),
    );
    expect(await percent(), 75);
    await repo.delete(await first());
    expect(await percent(), 67);
    now = shift(now, 1);
    expect((await first()).draft.title, 'Edited');
    expect((await first()).draft.minute, 720);
    expect((await repo.load(now)).stats['2024-02-26']!.percent, 67);
  });
  test(
    'late tap, stale retries, undo and recheck keep one occurrence',
    () async {
      await repo.save(TaskDraft('Monday', dayKey(now)));
      final task = await first();
      now = DateTime(2024, 2, 27, 16, 15, 0, 321, 123);
      final tap = now;
      final save = repo.setDone(task, true);
      now = shift(now, 1);
      await save;
      await repo.setDone(task, true);
      final row = await activity();
      expect(row['completed_utc'], tap.microsecondsSinceEpoch);
      expect(row['completion_date'], '2024-02-27');
      expect(row['offset_minutes'], tap.timeZoneOffset.inMinutes);
      Future<Task> past() async =>
          (await repo.load(now, selected: task.draft.day)).tasks.single;
      // Exercise undo within the original local confirmation day.
      now = tap.add(const Duration(minutes: 1));
      await repo.setDone(await past(), false);
      expect((await activity())['status'], 'revoked');
      await repo.setDone(task, true);
      expect((await activity())['status'], 'revoked');
      await repo.setDone(await past(), true);
      expect((await activity())['completed_utc'], now.microsecondsSinceEpoch);
      expect((await activity())['status'], 'active');
      expect((await repo.load(now)).stats[task.draft.day]!.done, 0);
    },
  );
  test(
    'skipped days and leap day preserve history and selective recovery',
    () async {
      await repo.save(TaskDraft('First', dayKey(now)));
      await repo.save(TaskDraft('Second', dayKey(now)));
      await repo.save(const TaskDraft('Scheduled', '2024-02-29'));
      final source = await first();
      now = DateTime(2024, 3, 1);
      expect((await repo.load(now)).tasks, isEmpty);
      await Future.wait([repo.recover(source), repo.recover(source)]);
      final view = await repo.load(now);
      expect(view.tasks.single.done, false);
      expect(view.stats['2024-02-29']!.total, 1);
      expect(view.stats['2024-02-26']!.total, 2);
      expect(view.stats.containsKey('2024-02-27'), false);
      expect(
        (await repo.load(now, selected: '2024-02-26')).tasks.first.recovered,
        true,
      );
      await repo.setDone(view.tasks.single, true);
      expect((await activity())['entity_id'], view.tasks.single.id.toString());
    },
  );
  test('duplicate completion, title change and deletion preserve one original timestamp', () async {
    await repo.save(TaskDraft('First title', dayKey(now)));
    final original = await first();
    final tap = now.microsecondsSinceEpoch;
    await Future.wait([
      repo.setDone(original, true),
      repo.setDone(original, true),
    ]);
    now = now.add(const Duration(hours: 2));
    await repo.save(
      TaskDraft('New title', dayKey(now)),
      original: await first(),
    );
    expect((await activity())['completed_utc'], tap);
    await repo.delete(await first());
    expect((await repo.load(now)).tasks, isEmpty);
    expect((await activity())['completed_utc'], tap);
  });
  test('ledger failure rolls back completion', () async {
    await repo.save(TaskDraft('Test', dayKey(now)));
    await db.customStatement(
      "CREATE TRIGGER fail BEFORE INSERT ON activity_records BEGIN SELECT RAISE(ABORT,'test'); END",
    );
    await expectLater(repo.setDone(await first(), true), throwsA(anything));
    expect((await first()).done, false);
  });
}
