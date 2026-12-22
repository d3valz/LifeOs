import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/features/vault/archive.dart';

void main() {
  test('Leap weeks, intensity and original offset', () {
    expect(streak(['2024-02-28', '2024-02-29', '2024-03-01', '2024-03-01']), 3);
    expect(monthGrid(DateTime(2024, 2))[3].last, 29);
    expect(monthGrid(DateTime(2021, 2)).first.length, 4);
    expect(monthGrid(DateTime(2026, 3)).first.length, 6);
    expect(monthGrid(DateTime(2026, 12))[0][3], 21);
    expect(List.generate(9, intensity), [0, 1, 1, 2, 2, 3, 3, 4, 4]);
    expect(
      original({
        'completed_utc': DateTime.utc(2024, 2, 28, 23).microsecondsSinceEpoch,
        'offset_minutes': 480,
      }).day,
      29,
    );
  });
  test('milestone and attachment are atomic and unique', () async {
    final db = LifeDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime(2026, 1, 1, 11, 13);
    await milestone(db, now, 'Finish', 'text', 'Study', null);
    await expectLater(
      milestone(db, now, 'finish', '', 'Study', null),
      throwsA(anything),
    );
    expect(
      (await activities(db)).single['completed_utc'],
      now.microsecondsSinceEpoch,
    );
  });
}
