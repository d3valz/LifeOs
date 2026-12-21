import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/clock.dart';
import 'package:life_os/features/home/tasks.dart';
import 'package:life_os/core/db/life_database.dart';

void main() {
  test('clock can be fixed at the instant of confirmation', () {
    final now = DateTime(2026, 12, 22, 16, 15);
    final scope = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(() => now)],
    );
    addTearDown(scope.dispose);
    expect(scope.read(clockProvider)(), now);
  });
  test('v1 migrates, enforces foreign keys and survives reopening', () async {
    final dir = await Directory.systemTemp.createTemp('lifeos_test');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/test.sqlite');
    final db = LifeDatabase(
      NativeDatabase(
        file,
        setup: (db) {
          db.execute(
            'CREATE TABLE fixture (id INTEGER PRIMARY KEY); INSERT INTO fixture VALUES (1); PRAGMA user_version=1;',
          );
        },
      ),
    );
    try {
      expect(await db.customSelect("SELECT * FROM tasks").get(), isEmpty);
      expect(
        (await db.customSelect('PRAGMA user_version').getSingle())
            .data
            .values
            .single,
        db.schemaVersion,
      );
      final repo = TaskRepository(db, DateTime.now);
      await repo.save(TaskDraft('Persisted', dayKey(DateTime.now())));
      await repo.setDone((await repo.load(DateTime.now())).tasks.single, true);
    } finally {
      await db.close();
    }
    final reopened = LifeDatabase(NativeDatabase.createInBackground(file));
    addTearDown(reopened.close);
    for (final sql in [
      'PRAGMA foreign_keys',
      'SELECT id FROM fixture',
      'SELECT count(*) FROM tasks WHERE completed_utc IS NOT NULL',
      "SELECT count(*) FROM activity_records WHERE status='active'",
    ]) {
      expect(
        (await reopened.customSelect(sql).getSingle()).data.values.single,
        1,
      );
    }
  });
}
