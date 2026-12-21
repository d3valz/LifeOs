import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'custom account, adjustment, expense, transfer, archive and restore',
    (tester) async {
      tester.view.physicalSize = const Size(350, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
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

      Future<void> text(String value, int index) =>
          tester.enterText(find.byType(TextField).at(index), value);
      Future<void> back() async {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }

      await tap(find.text('Tracker'));
      await tap(find.byTooltip('Add account'));
      await text('Personal', 0);
      await text('80.00', 1);
      await tap(find.text('Save'));
      await tap(find.text('Personal').last);
      await tap(find.text('Adjust balance'));
      await text('100', 1);
      await tap(find.text('Confirm adjustment'));
      expect(find.text('₱100.00'), findsOneWidget);
      await back();
      await tap(find.text('Expense'));
      await text('Book', 0);
      await tap(find.byType(DropdownButtonFormField<int>));
      await tap(find.textContaining('Personal ·').last);
      await text('20.01', 1);
      await tap(find.text('Save'));
      expect(find.text('₱79.99'), findsWidgets);
      await tap(find.text('Transfer'));
      await text('Move', 0);
      await tap(find.byType(DropdownButtonFormField<int>).first);
      await tap(find.textContaining('Personal ·').last);
      await tap(find.byType(DropdownButtonFormField<int>).last);
      await tap(find.textContaining('Bank ·').last);
      await text('79.99', 1);
      await tap(find.text('Save'));
      expect(find.text('₱79.99'), findsWidgets);
      await tap(find.text('Personal').first);
      await tap(find.text('Archive account'));
      await tap(find.text('Archive'));
      await tap(find.text('Restore account'));
      expect(find.text('Adjust balance'), findsOneWidget);
    },
  );
}
