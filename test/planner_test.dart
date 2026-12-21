import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/features/home/tasks.dart';
import 'package:life_os/features/planner/repository.dart';

void main() {
  late DateTime now;
  late LifeDatabase db;
  late PlannerRepository planner;
  late TaskRepository tasks;
  setUp(() {
    now = DateTime(2026, 12, 27, 23, 59, 59, 123, 456);
    db = LifeDatabase(NativeDatabase.memory());
    planner = PlannerRepository(db, () => now);
    tasks = TaskRepository(db, () => now);
  });
  tearDown(() => db.close());
  Future<void> add(String title, {bool repeat = false}) =>
      planner.saveWeekly(title: title, description: '', repeating: repeat);
  test(
    'Sunday completion, missed Mondays, manual recovery and stopping a series',
    () async {
      await add('Weekly', repeat: true);
      await add('Recover');
      await add('Finished');
      final old = (await planner.weeks()).current;
      await planner.complete(old.last, true);
      now = DateTime(2026, 12, 28);
      expect((await planner.weeks()).current.single.title, 'Weekly');
      now = DateTime(2027, 1, 11);
      final view = await planner.weeks();
      expect(view.history.length, 3);
      expect(view.history['2026-12-21']!.percent, 33);
      expect(view.current.single.done, false);
      for (final o in old) {
        await planner.recover(o);
        await planner.recover(o);
      }
      final week = await planner.weeks();
      expect(week.current.map((e) => e.title), ['Weekly', 'Recover']);
      expect(week.past.where((o) => o.week == '2026-12-21').length, 3);
      await planner.saveWeekly(
        original: week.current.first,
        title: 'Stopped',
        description: '',
        repeating: false,
      );
      await planner.deleteWeekly(week.current.last);
      now = shift(now, 7);
      expect((await planner.weeks()).current, isEmpty);
      expect((await tasks.load(now)).tasks, isEmpty);
    },
  );
  test('v3 upgrade retains preferences, tasks and summaries and reopens weekly data', () async {
    final directory = await Directory.systemTemp.createTemp('lifeos_planner');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/planner.sqlite');
    final schema = await File('docs/development/schema/v3.sql').readAsString();
    await db.close();
    final old = LifeDatabase(
      NativeDatabase(
        file,
        setup: (sqlite) {
          sqlite.execute(schema);
          sqlite.execute(
            """INSERT INTO preferences VALUES('display_name','Test');
        INSERT INTO tasks(title,description,priority,scheduled_date,created_utc,updated_utc)
        VALUES('Task','','Normal','2026-12-26',1,1);
        INSERT INTO daily_summaries VALUES('2026-12-26',1,0,2);""",
          );
        },
      ),
    );
    try {
      final repo = PlannerRepository(old, () => now);
      await repo.saveWeekly(title: 'Series', description: '', repeating: true);
      await repo.saveEvent(
        title: 'Calendar',
        description: '',
        day: shift(now, 1),
        pinned: true,
      );
    } finally {
      await old.close();
    }
    final fresh = LifeDatabase(NativeDatabase(file));
    addTearDown(fresh.close);
    now = shift(now, 1);
    final repo = PlannerRepository(fresh, () => now);
    expect(
      (await fresh.customSelect('PRAGMA user_version').getSingle())
          .data
          .values
          .single,
      fresh.schemaVersion,
    );
    expect(
      (await fresh.customSelect('SELECT value FROM preferences').getSingle())
          .data['value'],
      'Test',
    );
    final schedule = await TaskRepository(
      fresh,
      () => now,
    ).load(now, selected: '2026-12-26');
    expect(schedule.tasks.single.draft.title, 'Task');
    expect(schedule.stats['2026-12-26']!.total, 1);
    expect((await repo.weeks()).current.single.title, 'Series');
    expect((await repo.pins(now)).single.title, 'Calendar');
  });
  test('weekly exact tap, replay, undo, recompletion and rollback', () async {
    await add('Goal');
    Future<Objective> item() async => (await planner.weeks()).current.single;
    Future<Map<String, Object?>> activity() async =>
        (await db.customSelect('SELECT * FROM activity_records').getSingle())
            .data;
    final o = await item();
    final tap = now;
    final pending = planner.complete(o, true);
    now = now.add(const Duration(milliseconds: 200));
    await pending;
    await planner.complete(o, true);
    expect((await activity())['completed_utc'], tap.microsecondsSinceEpoch);
    expect((await activity())['completion_date'], '2026-12-27');
    expect((await activity())['scheduled_date'], '2026-12-21');
    await planner.complete(await item(), false);
    expect((await activity())['status'], 'revoked');
    await planner.complete(await item(), true);
    expect((await activity())['completed_utc'], now.microsecondsSinceEpoch);
    await db.customStatement(
      "CREATE TRIGGER fail BEFORE UPDATE ON activity_records BEGIN SELECT RAISE(ABORT,'test'); END",
    );
    await expectLater(planner.complete(await item(), false), throwsA(anything));
    expect((await item()).done, true);
  });
  test('shared agenda, late completion and frozen statistics', () async {
    await tasks.save(const TaskDraft('Tomorrow', '2026-12-28'));
    expect((await tasks.load(now)).tasks, isEmpty);
    now = shift(now, 1);
    final scheduled = (await tasks.load(now)).tasks.single;
    now = shift(now, 1);
    await tasks.setDone(scheduled, true);
    expect((await tasks.load(now)).stats['2026-12-28']!.done, 0);
    final past = (await tasks.load(now, selected: '2026-12-28')).tasks.single;
    await tasks.save(const TaskDraft('Edited', '2026-12-28'), original: past);
    await tasks.delete(
      (await tasks.load(now, selected: '2026-12-28')).tasks.single,
    );
    expect((await tasks.load(now)).stats['2026-12-28']!.total, 1);
    expect((await tasks.load(now, selected: '2026-12-28')).tasks, isEmpty);
  });
  test(
    'pins ordered by local day and minute, past retained and unpin independent',
    () async {
      now = DateTime(2028, 2, 29, 13);
      for (final minute in [900, 600, 840, null]) {
        await planner.saveEvent(
          title: 'Event',
          description: '',
          day: minute == null ? shift(now, 1) : now,
          minute: minute,
          pinned: true,
        );
      }
      final pins = await planner.pins(now);
      expect(pins.map((e) => e.minute), [840, 900, null]);
      expect(daysUntil(DateTime.parse(pins.last.day), now), 1);
      await planner.pin(pins.first);
      expect((await planner.pins(now)).first.minute, 900);
      expect(await planner.events(dayKey(now)), hasLength(3));
      await planner.deleteEvent(pins[1]);
      expect((await planner.allEvents()).map((event) => event.minute), [
        null,
        840,
        600,
      ]);
      expect((await tasks.load(now)).stats, isEmpty);
      expect(
        await db.customSelect('SELECT * FROM activity_records').get(),
        isEmpty,
      );
    },
  );
}
