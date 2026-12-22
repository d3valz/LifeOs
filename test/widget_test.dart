import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('four tabs and secondary settings at scale $scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 600);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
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
      expect(find.byType(NavigationDestination), findsNWidgets(4));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      for (final entry in {
        'Planner': 'Next month',
        'Tracker': 'Finances',
        'Vault': 'Life Archive',
        'Home': 'Denver.',
      }.entries) {
        await tester.tap(find.text(entry.key).last);
        await tester.pumpAndSettle();
        if (entry.key == 'Planner') {
          expect(find.byTooltip(entry.value), findsOneWidget);
        } else if (entry.key == 'Home') {
          expect(find.textContaining(entry.value), findsOneWidget);
          final scroll = find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first;
          await tester.scrollUntilVisible(
            find.text('Daily progress'),
            100,
            scrollable: scroll,
          );
          expect(find.text('Daily progress'), findsOneWidget);
          await tester.scrollUntilVisible(
            find.byTooltip('Settings'),
            -100,
            scrollable: scroll,
          );
          await tester.pumpAndSettle();
        } else {
          expect(find.text(entry.value), findsOneWidget);
        }
      }
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Preferences'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.textContaining('Denver.'), findsOneWidget);
    });
  }
}
