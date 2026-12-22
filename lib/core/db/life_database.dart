import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'schema.dart';
import 'finance_schema.dart';
import 'school_schema.dart';

final databaseProvider = Provider<LifeDatabase>((ref) {
  final db = LifeDatabase(
    LazyDatabase(() async {
      const storage = MethodChannel('life_os/storage');
      final path = await storage.invokeMethod<String>('databasePath');
      if (path == null || path.isEmpty) {
        throw StateError('Missing database path');
      }
      return NativeDatabase.createInBackground(File(path));
    }),
  );
  ref.onDispose(db.close);
  return db;
});

final storageReadyProvider = FutureProvider<void>((ref) async {
  final db = ref.watch(databaseProvider);
  final row = await db
      .customSelect(
        "SELECT value FROM preferences WHERE key='screen_protection'",
      )
      .getSingleOrNull();
  if (ref.mounted) {
    await applyScreenProtection(row?.data['value'] == '1');
  }
});

Future<void> applyScreenProtection(bool enabled) async {
  if (Platform.isAndroid) {
    await const MethodChannel('life_os/storage')
        .invokeMethod<void>('screenProtection', enabled);
  }
}

Future<void> saveScreenProtection(
  LifeDatabase db,
  bool enabled, {
  Future<void> Function(bool) apply = applyScreenProtection,
}) async {
  try {
    await db.transaction(() async {
      await db.customStatement(
        "INSERT OR REPLACE INTO preferences(key,value) VALUES('screen_protection',?)",
        [enabled ? '1' : '0'],
      );
      await apply(enabled);
    });
  } catch (_) {
    final row = await db
        .customSelect(
          "SELECT value FROM preferences WHERE key='screen_protection'",
        )
        .getSingleOrNull();
    await apply(row?.data['value'] == '1');
    rethrow;
  }
}

class LifeDatabase extends GeneratedDatabase {
  LifeDatabase(super.executor);

  Future<void> _upgrade(int from, int to) => transaction(() async {
    if (to != 11 || from < 0 || from >= to) {
      throw StateError('Unsupported LifeOS schema migration from $from to $to');
    }
    if (from < 2) await installV2(this);
    if (from < 3) await installV3(this);
    if (from < 4) await installV4(this);
    if (from < 5) await installV5(this);
    if (from < 6) await installV6(this);
    if (from < 7) {
      await customStatement(
        "ALTER TABLE savings_goals ADD COLUMN description TEXT NOT NULL DEFAULT ''",
      );
      await customStatement(
        "ALTER TABLE savings_goals ADD COLUMN icon TEXT NOT NULL DEFAULT ''",
      );
    }
    if (from < 8) {
      await customStatement(
        """CREATE TABLE vault_items(
id INTEGER PRIMARY KEY, kind TEXT NOT NULL,title TEXT NOT NULL, body TEXT NOT NULL, day TEXT NOT NULL,
folder TEXT NOT NULL DEFAULT '', tags TEXT NOT NULL DEFAULT '', pinned INTEGER NOT NULL DEFAULT 0,
extra TEXT NOT NULL DEFAULT '{}', file BLOB, mime TEXT, deleted INTEGER NOT NULL DEFAULT 0)""",
      );
      await customStatement(
        "CREATE UNIQUE INDEX unique_milestone ON vault_items(day,lower(trim(title))) WHERE kind='Milestone'",
      );
    }
    if (from < 9) {
      await customStatement(
        'ALTER TABLE vault_items ADD COLUMN receipt INTEGER REFERENCES finance_entries(id)',
      );
      await customStatement(
        """CREATE TABLE conversions(item INTEGER NOT NULL REFERENCES vault_items(id),label TEXT NOT NULL,task INTEGER REFERENCES tasks(id),objective INTEGER REFERENCES weekly_tasks(id),CHECK((task IS NULL)!=(objective IS NULL)),UNIQUE(item,label,task),UNIQUE(item,label,objective))""",
      );
      await customStatement(
        'CREATE UNIQUE INDEX conversion_once ON conversions(item,label,(task IS NULL))',
      );
    }
    if (from < 10) {
      for (final table in ['tasks', 'weekly_tasks', 'events']) {
        await customStatement(
          "ALTER TABLE $table ADD COLUMN category TEXT CHECK(category IN ('Personal','Academic','House-work'))",
        );
      }
      await customStatement(
        "ALTER TABLE events ADD COLUMN accent INTEGER CHECK(accent BETWEEN 0 AND 5)",
      );
    }
    await customStatement(
      """ALTER TABLE activity_records ADD COLUMN finalized INTEGER NOT NULL DEFAULT 0 CHECK(finalized IN(0,1))""",
    );
    await customStatement(
      """ALTER TABLE activity_records ADD COLUMN removed_utc INTEGER""",
    );
    await customStatement("""CREATE TABLE spending_plans(
 id INTEGER PRIMARY KEY AUTOINCREMENT,title TEXT NOT NULL CHECK(length(trim(title))>0),
 price INTEGER NOT NULL CHECK(typeof(price)='integer' AND price BETWEEN 1 AND 9000000000000000),
 description TEXT NOT NULL,due TEXT,preferred INTEGER REFERENCES accounts(id),
 status TEXT NOT NULL CHECK(status IN ('Planned','Ordered','Cancelled','Paid')),
 selected INTEGER NOT NULL DEFAULT 1 CHECK(selected IN (0,1)),revision INTEGER NOT NULL DEFAULT 0,
 deleted INTEGER NOT NULL DEFAULT 0 CHECK(deleted IN (0,1)))""");
    await customStatement(
      """CREATE TABLE plan_payments(
 entry INTEGER PRIMARY KEY REFERENCES finance_entries(id),plan INTEGER NOT NULL REFERENCES spending_plans(id),
 prior TEXT NOT NULL CHECK(prior IN ('Planned','Ordered')),active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1)))""",
    );
    await customStatement(
      """CREATE UNIQUE INDEX one_payment ON plan_payments(plan) WHERE active=1""",
    );
  });
  @override
  int get schemaVersion => 11;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => _upgrade(0, schemaVersion),
    onUpgrade: (m, from, to) => _upgrade(from, to),
    beforeOpen: (_) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
