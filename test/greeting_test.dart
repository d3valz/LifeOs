import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/clock.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/features/settings/display_name.dart';
import 'package:life_os/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('local greeting boundaries, wrapping and editing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var now = DateTime(2026, 12, 21, 11, 59, 59);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          databaseProvider.overrideWith((ref) {
            final db = LifeDatabase(NativeDatabase.memory());
            ref.onDispose(db.close);
            return db;
          }),
        ],
        child: const LifeApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Good morning, Denver.'), findsOneWidget);
    now = DateTime(2026, 12, 21, 12);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final greeting = find.text('Good afternoon, Denver.');
    expect(greeting, findsOneWidget);
    final settings = find.byTooltip('Settings');
    expect(tester.getRect(greeting).overlaps(tester.getRect(settings)), false);
    expect(tester.getSize(greeting).height, greaterThan(40));
    now = DateTime(2026, 12, 21, 17, 59);
    await tester.pump(const Duration(minutes: 1));
    expect(greeting, findsOneWidget);
    now = DateTime(2026, 12, 21, 18);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('Good evening, Denver.'), findsOneWidget);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '  ');
    await tester.tap(find.text('Save name'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a display name.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '  Alex  ');
    await tester.tap(find.text('Save name'));
    await tester.pumpAndSettle();
    expect(find.text('Good evening, Alex.'), findsOneWidget);
  });

  test(
    'v2 upgrade preserves tasks and activity and name survives reopen',
    () async {
      final dir = await Directory.systemTemp.createTemp('lifeos_name');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/db.sqlite');
      final schema = await File('docs/development/schema/v2.sql')
          .readAsString();
      final db = LifeDatabase(
        NativeDatabase(
          file,
          setup: (sqlite) {
            sqlite.execute(schema);
            sqlite.execute(
              """INSERT INTO tasks(title,description,priority,scheduled_date,created_utc,updated_utc,completed_utc)
 VALUES('Test','','Normal','2026-12-21',1,1,2);
 INSERT INTO activity_records(source_module,entity_id,occurrence_key,category,title_snapshot,completed_utc,completion_date,offset_minutes,zone_name,status)
 VALUES('tasks','1','completion','Tasks','Test',2,'2026-12-21',480,'PHT','active');""",
            );
          },
        ),
      );
      final scope = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      try {
        expect(await scope.read(displayNameProvider.future), 'Denver');
        await scope.read(displayNameProvider.notifier).save('Alex');
      } finally {
        scope.dispose();
        await db.close();
      }
      final reopened = LifeDatabase(NativeDatabase(file));
      addTearDown(reopened.close);
      final fresh = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(reopened)],
      );
      addTearDown(fresh.dispose);
      expect(await fresh.read(displayNameProvider.future), 'Alex');
      for (final table in ['tasks', 'activity_records']) {
        expect(
          (await reopened
                  .customSelect('SELECT completed_utc FROM $table')
                  .getSingle())
              .data['completed_utc'],
          2,
        );
      }
    },
  );
}
