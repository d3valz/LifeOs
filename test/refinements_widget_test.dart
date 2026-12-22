import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/clock.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/features/finance/repository.dart';
import 'package:life_os/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'skip clears the shared prompt without credit and slider saves only a preference',
    (t) async {
      t.view.physicalSize = const Size(360, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final db = LifeDatabase(NativeDatabase.memory());
      DateTime now() => DateTime(2026, 12, 21, 12);
      final r = FinanceRepository(db, now);
      await t.runAsync(() => r.split('rate', 30));
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(now),
          ],
          child: const LifeApp(),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.text('Skip'));
      await tap(find.text('Skip').last);
      expect((await r.load()).school.expected(now()), 0);
      await tap(find.text('Tracker'));
      expect(find.text('Confirm Received'), findsNothing);
      await tap(find.text('Allowance'));
      await tap(find.byType(Slider));
      await tap(find.text('Apply split to future receipts'));
      final f = await r.load();
      expect(f.school.rate, 50);
      expect(f.available, 0);
      expect(f.entries, isEmpty);
      expect(f.school.expected(DateTime(2026, 12, 22)), 30000);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    },
  );

  testWidgets(
    'Home and Tracker share receipt state, forecast, pay, and new savings',
    (t) async {
      t.view.physicalSize = const Size(360, 1800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final db = LifeDatabase(NativeDatabase.memory());
      DateTime now() => DateTime(2026, 12, 21, 12);
      final r = FinanceRepository(db, now);
      await t.runAsync(() async {
        await r.split('rate', 40);
        await r.createGoal('goal', 'Books', 100000);
      });
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(now),
          ],
          child: const LifeApp(),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.text('Edit Amount'));
      await t.enterText(find.byType(TextFormField).first, '200');
      await tap(find.text('Save'));
      expect((await r.load()).available, 0);
      await tap(find.text('Tracker'));
      await tap(find.text('Confirm Received'));
      await tap(find.text('Reserve savings now'));
      await tap(find.byType(DropdownButtonFormField<int>).last);
      await tap(find.text('Books').last);
      await tap(find.text('Confirm receipt'));
      expect((await r.load()).reserved, 8000);
      await tap(find.text('Home'));
      expect(find.text('Confirm Received'), findsNothing);
      await tap(find.text('Tracker'));
      await tap(find.text('Planned spending'));
      await tap(find.byTooltip('Add planned expense'));
      await t.enterText(find.byType(TextFormField).first, 'Paper');
      await t.enterText(find.byType(TextFormField).at(1), '25');
      await tap(find.text('Save'));
      expect((await r.load()).available, 20000);
      await tap(find.byType(PopupMenuButton<String>));
      await tap(find.text('Mark paid'));
      await tap(find.byType(DropdownButtonFormField<int>));
      await tap(find.textContaining('Cash ·').last);
      await tap(find.text('Confirm payment').last);
      expect((await r.load()).available, 17500);
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(find.text('Savings'));
      await tap(find.text('Add savings'));
      await tap(find.byType(DropdownButtonFormField<String>));
      await tap(find.text('Newly received funds').last);
      await tap(find.byType(DropdownButtonFormField<int>));
      await tap(find.text('Cash').last);
      await t.enterText(find.byType(TextFormField).last, '10');
      await tap(find.text('Confirm contribution'));
      expect((await r.load()).available, 18500);
      expect((await r.load()).reserved, 9000);
      await t.pumpWidget(const SizedBox());
      await t.runAsync(db.close);
    },
  );
}
