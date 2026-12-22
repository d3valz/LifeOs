import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/clock.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'create, complete, undo, edit, cross midnight, recover and delete',
    (tester) async {
      var now = DateTime(2026, 12, 21, 23, 59, 50);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => now),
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
      Future<void> showHeader() async {
        await tester.drag(find.byType(ListView).first, const Offset(0, 800));
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      expect(find.text('Good evening, Denver.'), findsOneWidget);
      await tap(find.byTooltip('Add task'));
      await tap(find.text('Save task'));
      expect(find.text('Enter a task title'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'Read');
      await tap(find.text('Save task'));
      await showHeader();
      expect(find.text('0 / 1'), findsOneWidget);
      await tester.ensureVisible(find.text('Read'));
      await tester.pumpAndSettle();
      await tester.drag(find.text('Read'), const Offset(240, 0));
      await tester.pumpAndSettle();
      await showHeader();
      expect(find.text('1 / 1'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await tap(find.text('Read'));
      await tap(find.text('Mark incomplete'));
      await tap(find.text('Read'));
      await tap(find.text('Edit'));
      await tester.enterText(find.byType(TextFormField).first, 'Read book');
      await tap(find.text('Save task'));
      now = DateTime(2026, 12, 22);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      await showHeader();
      expect(find.text('Good morning, Denver.'), findsOneWidget);
      expect(find.text('0 / 0'), findsOneWidget);
      await tap(find.text('History & plans'));
      await tap(find.textContaining('0 / 1 completed'));
      expect(find.text('Read book'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(find.text('Unfinished yesterday'));
      await tap(find.text('Recover for today'));
      expect(find.text('Recovered today'), findsOneWidget);
      await showHeader();
      expect(find.text('0 / 1'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('day-2')),
        100,
        scrollable: find
            .descendant(
              of: find.byType(ListView).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.drag(
        find.byKey(const ValueKey('day-2')),
        const Offset(-140, 0),
      );
      await tester.pumpAndSettle();
      await tap(find.byTooltip('Edit Read book'));
      await tap(find.text('Delete task'));
      await tap(find.text('Delete'));
      await showHeader();
      expect(find.text('0 / 0'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = DateTime(2026, 12, 25, 14);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await showHeader();
      expect(find.text('Good afternoon, Denver.'), findsOneWidget);
      await tap(find.text('History & plans'));
      await tap(find.textContaining('0 / 1 completed'));
      await tap(find.text('Recover for today'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await showHeader();
      expect(find.text('0 / 1'), findsOneWidget);
    },
  );
}
