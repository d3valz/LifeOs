import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/features/finance/chart.dart';
import 'package:life_os/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('chart carries real closes and never invents earlier dates', () {
    final today = DateTime(2028, 3, 1);
    final closes = {'2028-02-01': 120, '2028-02-29': 160};
    final week = chartPoints(closes, today, '1W');
    expect(week.first.day, DateTime.utc(2028, 2, 24));
    expect(week.map((p) => p.amount), [120, 160, 160]);
    for (final period in periods) {
      expect(
        chartPoints({'2028-02-29': 15}, today, period).first.day,
        DateTime.utc(2028, 2, 29),
      );
    }
    expect(chartPoints({}, today, 'All'), isEmpty);
  });
  testWidgets('income, pending, receive, masking, Home and correction', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 2100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    try {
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
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      Future<void> selectAccount() async {
        await tap(find.byType(DropdownButtonFormField<int>));
        await tap(find.textContaining('Online Bank ·').last);
      }

      await tap(find.text('Finances'));
      await tap(find.text('Income'));
      await tester.enterText(find.byType(TextField).first, 'Deposit');
      await selectAccount();
      await tester.enterText(find.byType(TextField).at(1), '100.01');
      await tap(find.text('Save'));

      expect(find.text('₱100.01'), findsWidgets);
      await tap(find.text('Pending'));
      await tester.enterText(find.byType(TextField).first, 'Loan');
      await tester.enterText(find.byType(TextField).at(1), '23.45');
      await tap(find.text('Save'));
      expect(find.text('₱123.46'), findsOneWidget);
      await tap(find.text('Receive'));
      await selectAccount();
      await tap(find.text('Full amount'));
      await tap(find.text('Confirm payment'));
      expect(find.text('Receive'), findsNothing);
      expect(find.text('₱123.46'), findsWidgets);
      await tap(find.byTooltip('Hide amounts'));
      expect(find.textContaining('₱'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('123.46')), findsNothing);
      await tap(find.text('Home').last);
      expect(find.text('••••'), findsNWidgets(2));
      await tap(find.byTooltip('Show amounts'));
      expect(find.text('₱123.46'), findsOneWidget);
      await tap(find.text('Finances'));
      await tap(find.text('View all'));
      await tap(find.text('Deposit'));
      await tap(find.text('Correct transaction'));
      await tester.enterText(find.byType(TextField).at(1), '200.01');
      await tap(find.text('Save correction'));
      expect(find.textContaining('Replaced by'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('₱223.46'), findsWidgets);
      await tap(find.text('Balance history'));
      expect(find.text('1Y'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });
}
