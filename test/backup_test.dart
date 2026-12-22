import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/features/settings/backup.dart';
import 'package:life_os/features/settings/preferences.dart';
import 'package:life_os/features/finance/repository.dart';
import 'package:life_os/features/vault/archive.dart';

void main() {
  for (final version in [6, 7, 8, 9]) {
    test(
      'Upgrade v$version and transfer funded goal to isolated install',
      () async {
        final sql = await File('docs/development/schema/v$version.sql')
            .readAsString();
        final db = LifeDatabase(
          NativeDatabase.memory(
            setup: (d) {
              d.execute(sql);
              d.execute(
                "INSERT INTO savings_goals(title,target,created_utc) VALUES('Existing',15000,1)",
              );
              if (version == 8) {
                d.execute(
                  "INSERT INTO vault_items(kind,title,body,day) VALUES('Milestone','Test','','2026-01-01')",
                );
              }
            },
          ),
        );
        final other = LifeDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        addTearDown(other.close);
        final now = DateTime(2026, 12, 21);
        final r = FinanceRepository(db, () => now);
        await r.configureSchool('rate', mask: 23, amount: 30000, rate: 50);
        await r.receiveAllowance('income', now, 30000, 1);
        await r.contribute('reserve', 1, 1, 15000);
        final bytes = await snapshot(db);
        await validate(bytes);
        await replaceData(other, bytes);
        final f = await FinanceRepository(other, () => now).load();
        expect(f.available, 30000);
        expect(f.spendable, 15000);
        expect(f.school.goals[1]!.reached, isNotNull);
        expect((await activities(other)).single['achieved_goal_id'], 1);
        expect(await snapshot(other), bytes);
      },
    );
  }

  test('validate isolated copy with bytes and activity, reject incompatible or invalid restores atomically', () async {
    final db = LifeDatabase(NativeDatabase.memory());
    final other = LifeDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    addTearDown(other.close);
    await milestone(db, DateTime(2026), 'Test', '', '', {
      'mime': 'text/plain',
      'file': Uint8List.fromList([0, 1, 255]),
    });
    final bytes = await snapshot(db);
    await validate(bytes);
    await replaceData(other, bytes);
    expect(await snapshot(other), bytes);
    final map = jsonDecode(utf8.decode(bytes));
    map['accounts'] = [];
    await expectLater(
      replaceData(other, utf8.encode(jsonEncode(map))),
      throwsA(anything),
    );
    expect(await snapshot(other), bytes);
    map['version'] = 999;
    await expectLater(
      validate(utf8.encode(jsonEncode(map))),
      throwsA(anything),
    );
  });
  test('only enabled and upcoming reminders are scheduled', () async {
    final db = LifeDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime(2026, 12, 21, 10);
    final f = await FinanceRepository(db, () => now).load();
    await db.customStatement(
      "INSERT INTO events(title,day,minute,description,pinned) VALUES('Test','2026-12-21',735,'',0)",
    );
    expect(await times(db, f, now, {}), isEmpty);
    expect(await times(db, f, now, {'events'}), ['2026-12-21 12:15']);
    await db.customStatement('DELETE FROM events');
    expect(await times(db, f, now, {'events'}), isEmpty);
    expect((await times(db, f, now, {'allowance'})).first, '2026-12-21 16:00');
  });
}
