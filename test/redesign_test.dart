import 'dart:io';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:life_os/main.dart';
import 'package:life_os/app/swipe.dart';
import 'package:life_os/core/clock.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/features/home/tasks.dart';
import 'package:life_os/features/planner/repository.dart';
import 'package:life_os/features/settings/backup.dart';
import 'package:life_os/features/vault/archive.dart';

void main() {
  testWidgets(
    'one open row, accessible editing and no event completion gesture',
    (t) async {
      int changed = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                for (final title in ['First', 'Second'])
                  SwipeCard(
                    title: title,
                    edit: () => changed++,
                    remove: () => changed--,
                    child: Text(title),
                  ),
              ],
            ),
          ),
        ),
      );
      for (final title in ['First', 'Second']) {
        await t.drag(find.text(title), const Offset(-180, 0));
        await t.pumpAndSettle();
        expect(find.byTooltip('Edit $title'), findsOneWidget);
      }
      expect(find.byTooltip('Edit First'), findsNothing);
      expect(changed, 0);
      await t.tap(find.byTooltip('Edit Second'));
      await t.pumpAndSettle();
      expect(changed, 1);
      await t.drag(find.text('First'), const Offset(230, 0));
      await t.pumpAndSettle();
      expect(changed, 1);
      expect(find.text('Undo'), findsNothing);
    },
  );

  test(
    'v9 migration and restore leave old rows unset and preserve ledger time',
    () async {
      final sql = await File('docs/development/schema/v9.sql').readAsString();
      final db = LifeDatabase(
        NativeDatabase.memory(
          setup: (s) {
            s.execute(sql);
            s.execute(
              """INSERT INTO tasks(title,description,priority,scheduled_date,created_utc,updated_utc,completed_utc) VALUES('Earlier','','Normal','2026-01-01',1,1,1234567);
 INSERT INTO weekly_tasks(title,description,week,repeat,created_utc) VALUES('Week','','2026-01-05',0,1);
 INSERT INTO activity_records(source_module,entity_id,occurrence_key,category,title_snapshot,completed_utc,completion_date,offset_minutes,zone_name,status) VALUES('tasks','1','completion','Tasks','Earlier',1234567,'1970-01-01',480,'PHT','active');""",
            );
          },
        ),
      );
      addTearDown(db.close);
      expect(
        (await db.customSelect('SELECT category FROM tasks').getSingle())
            .data['category'],
        isNull,
      );
      final data = jsonDecode(utf8.decode(await snapshot(db)));
      data['version'] = 9;
      for (final table in ['tasks', 'weekly_tasks']) {
        data[table][0].remove('category');
      }
      await replaceData(db, utf8.encode(jsonEncode(data)));
      expect((await activities(db)).single['completed_utc'], 1234567);
      expect(
        (await db.customSelect('SELECT completed_utc FROM tasks').getSingle())
            .data['completed_utc'],
        1234567,
      );
      expect(
        (await db.customSelect('SELECT category FROM weekly_tasks').getSingle())
            .data['category'],
        isNull,
      );
    },
  );
  test('optional categories persist after reopen, recurrence and selective recovery', () async {
    final dir = await Directory.systemTemp.createTemp('lifeos_phase9');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/test.sqlite');
    var now = DateTime(2026, 12, 21);
    var db = LifeDatabase(NativeDatabase(file));
    await TaskRepository(
      db,
      () => now,
    ).save(const TaskDraft('Study', '2026-12-21', category: 'Academic'));
    final p = PlannerRepository(db, () => now);
    await p.saveWeekly(
      title: 'Repeat',
      description: '',
      category: 'Personal',
      repeating: true,
    );
    await p.saveWeekly(
      title: 'Other',
      description: '',
      category: 'House-work',
      repeating: false,
    );
    await p.saveEvent(
      title: 'Meet',
      description: '',
      day: now,
      pinned: true,
      category: 'Academic',
      accent: 4,
    );
    await db.close();
    db = LifeDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final tasks = TaskRepository(db, () => now);
    final planner = PlannerRepository(db, () => now);
    final original = (await tasks.load(now)).tasks.single;
    expect(original.draft.category, 'Academic');
    expect((await planner.pins(now)).single.accent, 4);
    now = DateTime(2026, 12, 28);
    await tasks.recover(original);
    expect((await tasks.load(now)).tasks.single.draft.category, 'Academic');
    final week = await planner.weeks();
    expect(week.current.single.category, 'Personal');
    await planner.recover(week.past.firstWhere((e) => e.title == 'Other'));
    expect(
      (await planner.weeks()).current.map((e) => e.category),
      contains('House-work'),
    );
  });
  testWidgets(
    'release threshold, cancellation, exact timestamp, undo and confirmed swipe deletion',
    (t) async {
      t.view.physicalSize = const Size(360, 920);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var now = DateTime(2026, 12, 21, 10);
      final db = LifeDatabase(NativeDatabase.memory());
      final r = TaskRepository(db, () => now);
      await t.runAsync(() => r.save(TaskDraft('Swipe', dayKey(now))));
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(() => now),
          ],
          child: const LifeApp(),
        ),
      );
      await t.pumpAndSettle();
      final card = find.byType(SwipeCard).first;
      await t.drag(card, const Offset(65, 0));
      await t.pumpAndSettle();
      expect(await activities(db), isEmpty);
      Future<TestGesture> start() async {
        final g = await t.startGesture(
          t.getTopLeft(card) + const Offset(15, 25),
        );
        await g.moveBy(const Offset(30, 0));
        await g.moveBy(const Offset(165, 0));
        await t.pump();
        return g;
      }

      final cancel = await start();
      await cancel.cancel();
      await t.pumpAndSettle();
      expect(await activities(db), isEmpty);
      final bounds = t.getRect(card);
      final complete = await start();
      expect(await activities(db), isEmpty);
      now = DateTime(2026, 12, 21, 11, 8, 10, 222, 349);
      await complete.up();
      await t.pumpAndSettle();
      expect(
        (await activities(db)).single['completed_utc'],
        now.microsecondsSinceEpoch,
      );
      expect(t.getRect(card), bounds);
      expect(find.byType(SnackBar), findsNothing);
      await t.drag(card, const Offset(230, 0));
      await t.pumpAndSettle();
      expect(await activities(db), isEmpty);
      await t.drag(card, const Offset(-230, 0));
      await t.pumpAndSettle();
      expect(find.text('Swipe'), findsOneWidget);
      await t.tap(find.byTooltip('Delete Swipe'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(find.text('Swipe'), findsOneWidget);
      await t.drag(card, const Offset(-230, 0));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Delete Swipe'));
      await t.pumpAndSettle();
      await t.tap(find.text('Delete'));
      await t.pumpAndSettle();
      expect(find.text('Swipe'), findsNothing);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    },
  );
  testWidgets(
    'six-column month fits narrow screens and advances on local rollover',
    (t) async {
      t.view.physicalSize = const Size(320, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      var now = DateTime(2026, 3, 31, 23, 59, 59);
      final db = LifeDatabase(NativeDatabase.memory());
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(() => now),
          ],
          child: const LifeApp(),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Vault'));
      await t.pumpAndSettle();
      expect(find.text('March 2026'), findsOneWidget);
      final date = find.descendant(
        of: find.byType(MonthMap),
        matching: find.text('31'),
      );
      expect(t.getTopRight(date).dx, lessThanOrEqualTo(320));
      now = DateTime(2026, 4, 1);
      await t.pump(const Duration(seconds: 1));
      await t.pumpAndSettle();
      expect(find.text('April 2026'), findsOneWidget);
      await t.tap(find.byTooltip('Previous month'));
      await t.pumpAndSettle();
      expect(find.text('March 2026'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    },
  );
}
