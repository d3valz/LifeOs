import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:life_os/core/db/life_database.dart';

import 'dart:io';

void main() {
  test('protection defaults off, persists, rolls back on failure and can be disabled', () async {
    final dir = await Directory.systemTemp.createTemp('lifeos_screen');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/settings.sqlite');
    var db = LifeDatabase(NativeDatabase(file));
    Future<bool> enabled() async =>
        (await db
                .customSelect(
                  "SELECT value FROM preferences WHERE key='screen_protection'",
                )
                .getSingleOrNull())
            ?.data['value'] ==
        '1';
    expect(await enabled(), false);
    final calls = <bool>[];
    await saveScreenProtection(db, true, apply: (v) async => calls.add(v));
    await db.close();
    db = LifeDatabase(NativeDatabase(file));
    addTearDown(db.close);
    expect(await enabled(), true);
    await expectLater(
      saveScreenProtection(
        db,
        false,
        apply: (v) async {
          calls.add(v);
          if (!v) {
            throw StateError('failed');
          }
        },
      ),
      throwsStateError,
    );
    expect(await enabled(), true);
    await saveScreenProtection(db, false, apply: (v) async => calls.add(v));
    expect(await enabled(), false);
    expect(calls, [true, false, true, false]);
  });
}
