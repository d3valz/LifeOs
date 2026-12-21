import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/features/vault/archive.dart';
import 'package:life_os/features/vault/collections.dart';

void main() {
  test('managed bytes survive reopen and trash restore', () async {
    final dir = await Directory.systemTemp.createTemp();
    final file = File('${dir.path}/test.sqlite');
    final db = LifeDatabase(NativeDatabase(file));
    await saveItem(db, {
      'title': 'Copy',
      'kind': 'Document',
      'day': '2026-01-01',
      'extra': '{}',
      'body': '',
      'folder': '',
      'tags': '',
      'pinned': 0,
      'mime': 'text/plain',
      'file': Uint8List.fromList([65, 66]),
    }, DateTime(2026));
    await db.customStatement("UPDATE vault_items SET deleted=1");
    await db.close();
    final reopened = LifeDatabase(NativeDatabase(file));
    await reopened.customStatement("UPDATE vault_items SET deleted=0");
    expect(
      (await reopened
              .customSelect('SELECT file FROM vault_items WHERE deleted=0')
              .getSingle())
          .data['file'],
      [65, 66],
    );
    await reopened.close();
    await dir.delete(recursive: true);
  });
  test('journal stays redacted, idea reactivation and linked tasks', () async {
    final db = LifeDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime(2026, 1, 2);
    await db.customStatement("INSERT INTO preferences VALUES('journal','1')");
    final item = <String, dynamic>{
      'title': 'Private',
      'kind': 'Journal',
      'day': '2025-02-01',
      'extra': '{}',
      'body': 'text',
      'folder': '',
      'tags': '',
      'pinned': 0,
    };
    item['id'] = await saveItem(db, item, now);
    await saveItem(db, item, DateTime(2026, 1, 3));
    expect((await activities(db)).single['title_snapshot'], 'Journal entry');
    item.remove('id');
    item['kind'] = 'Idea';
    item['extra'] = '{"status":"Realized"}';
    final id = await saveItem(db, item, now);
    item['id'] = id;
    expect(await activities(db), hasLength(2));
    item['extra'] = '{}';
    await saveItem(db, item, now);
    expect(await activities(db), hasLength(1));
    await convertItem(db, () => now, id, 'Build', false);
    await convertItem(db, () => now, id, 'Build', true);
    await expectLater(
      convertItem(db, () => now, id, 'Build', false),
      throwsA(anything),
    );
    expect(await db.customSelect('SELECT * FROM tasks').get(), hasLength(1));
    expect(
      await db.customSelect('SELECT * FROM conversions').get(),
      hasLength(2),
    );
  });
}
