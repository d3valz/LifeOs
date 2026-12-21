import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/clock.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('choose split, receive, spend, save to goal and release', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(370, 1900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 12)),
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

    Future<void> back() async {
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    await tap(find.text('Tracker'));
    await tap(find.text('Allowance'));
    expect(find.text('₱1,200.00'), findsOneWidget);
    await tap(find.text('Schedule and split'));
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller!.text,
      isEmpty,
    );
    await tester.enterText(find.byType(TextFormField).last, '40');
    await tap(find.text('Save'));
    await tap(find.text('Receive allowance'));
    await tap(find.byType(DropdownButtonFormField<int>));
    await tap(find.text('Cash').last);
    await tap(find.text('Confirm receipt'));
    expect(find.text('₱120.00'), findsWidgets);
    await tap(find.text('Record spending'));
    await tester.enterText(find.byType(TextFormField).first, 'Lunch');
    await tester.enterText(find.byType(TextFormField).last, '50');
    await tap(find.text('Confirm expense'));
    expect(find.text('₱250.00'), findsWidgets);
    await tap(find.text('Save to goal'));
    await tester.enterText(find.byType(TextFormField).first, 'Books');
    await tester.enterText(find.byType(TextFormField).last, '120');
    await tap(find.text('Create goal'));
    await tap(find.text('Save to goal'));
    await tap(find.text('Books'));
    await tester.enterText(find.byType(TextFormField).last, '120');
    await tap(find.text('Confirm contribution'));
    expect(find.text('₱130.00'), findsWidgets);
    await back();
    expect(find.text('Spendable'), findsOneWidget);
    await tap(find.text('Savings'));
    expect(find.textContaining('Achieved'), findsOneWidget);
    await tap(find.text('Contribution history'));
    await tap(find.text('Release'));
    await tester.enterText(find.byType(TextFormField).last, '20');
    await tap(find.text('Confirm release'));
    expect(find.textContaining('Achieved'), findsNothing);
    expect(find.textContaining('Estimated completion'), findsOneWidget);
    expect(find.text('₱150.00'), findsOneWidget);
    await back();
    await tap(find.byTooltip('Hide amounts'));
    await tap(find.text('Allowance'));
    expect(find.textContaining('₱'), findsNothing);
  });
}
