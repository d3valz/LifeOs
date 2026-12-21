import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'schema.dart';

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
  await ref.watch(databaseProvider).customSelect('SELECT 1').getSingle();
});

class LifeDatabase extends GeneratedDatabase {
  LifeDatabase(super.executor);
  @override
  int get schemaVersion => 2;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => installV2(this),
    onUpgrade: (m, from, to) async {
      if (from == 1 && to == 2) return installV2(this);
      throw StateError('Unsupported LifeOS schema migration from $from to $to');
    },
    beforeOpen: (_) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
