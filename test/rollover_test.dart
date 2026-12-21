import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/features/home/progress.dart';
import 'package:life_os/features/home/tasks.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test(
    'cold start across New Year finalizes missed days exactly once',
    () async {
      final dir = await Directory.systemTemp.createTemp('lifeos_rollover');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/days.sqlite');
      var now = DateTime(2026, 12, 30, 23, 59);
      final db = LifeDatabase(NativeDatabase(file));
      try {
        final tasks = TaskRepository(db, () => now);
        for (final day in [
          '2026-12-30',
          '2026-12-30',
          '2026-12-31',
          '2027-01-02',
        ]) {
          await tasks.save(TaskDraft('Review', day));
        }
        await tasks.setDone((await tasks.load(now)).tasks.first, true);
      } finally {
        await db.close();
      }
      now = DateTime(2027, 1, 2, 8);
      final reopened = LifeDatabase(NativeDatabase(file));
      addTearDown(reopened.close);
      final tasks = TaskRepository(reopened, () => now);
      for (var i = 0; i < 2; i++) {
        final view = await tasks.load(now);
        expect(view.tasks.single.draft.day, '2027-01-02');
        expect(view.yesterday, isEmpty);
        expect(view.stats['2026-12-30']!.percent, 50);
        expect(view.stats['2026-12-31']!.percent, 0);
        expect(view.stats.containsKey('2027-01-01'), isFalse);
        expect(
          await reopened.customSelect('SELECT * FROM daily_summaries').get(),
          hasLength(2),
        );
        expect(
          await reopened.customSelect('SELECT * FROM activity_records').get(),
          hasLength(1),
        );
      }
    },
  );

  testWidgets(
    'Monday to Sunday distinguishes no tasks, progress and future dates',
    (tester) async {
      DateTime? selected;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WeekStrip(
              now: DateTime(2027, 1, 1, 12),
              stats: const {
                '2026-12-28': Counts(1, 1),
                '2026-12-30': Counts(0, 1),
                '2026-12-31': Counts(1, 4),
                '2027-01-01': Counts(2, 4),
                '2027-01-02': Counts(0, 2),
              },
              open: (date) => selected = date,
            ),
          ),
        ),
      );
      for (final label in ['100%', '·', '0%', '25%', '50%']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('—'), findsNWidgets(2));
      await tester.tap(find.text('Mon'));
      expect(selected, DateTime(2026, 12, 28));
      await tester.tap(find.text('Sun'));
      expect(selected, DateTime(2027, 1, 3));
    },
  );
}
