import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/clock.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('event-only calendar, pins and collapsible Home objectives', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 1450);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var now = DateTime(2028, 2, 28, 11);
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
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    Future<void> create(String kind, String title, {String? toggle}) async {
      await tap(
        kind == 'weekly objective'
            ? find.byTooltip('Add Weekly Objective')
            : find.byTooltip('Add $kind'),
      );
      await tester.enterText(find.byType(TextFormField).first, title);
      if (toggle != null) await tap(find.text(toggle));
      await tap(find.text('Save $kind'));
    }

    await tap(find.byTooltip('Add task'));
    await tester.enterText(find.byType(TextFormField).first, 'Today task');
    await tap(find.text('Save task'));
    await create(
      'weekly objective',
      'This week only',
      toggle: 'Repeat every Monday',
    );
    await tester.drag(find.text('This week only'), const Offset(220, 0));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('1 of 1 completed'), findsOneWidget);
    expect(find.text('0 / 1'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Weekly Objectives')).dy,
      greaterThan(tester.getTopLeft(find.text('Today task')).dy),
    );
    await tap(find.text('Weekly Objectives'));
    expect(find.text('This week only'), findsNothing);
    expect(find.byTooltip('Add Weekly Objective'), findsOneWidget);
    expect(find.text('1 of 1 completed'), findsOneWidget);
    await tap(find.text('Weekly Objectives'));
    await tap(find.text('Planner'));
    expect(find.text('Today task'), findsNothing);
    expect(find.text('This week only'), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text('Add task'), findsNothing);
    expect(find.text('Weekly Objectives'), findsNothing);
    expect(find.text('No events scheduled.'), findsOneWidget);
    await tester.longPress(find.text('28'));
    await tester.pumpAndSettle();
    expect(find.text('New event'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('February 2028'), findsOneWidget);
    await tap(find.byTooltip('Previous month'));
    expect(find.text('January 2028'), findsOneWidget);
    await tap(find.byTooltip('Previous month'));
    expect(find.text('December 2027'), findsOneWidget);
    await tap(find.byTooltip('Next month'));
    await tester.drag(find.text('12'), const Offset(-140, 0));
    await tester.pumpAndSettle();
    expect(find.text('February 2028'), findsOneWidget);
    await tap(find.text('29'));
    expect(find.textContaining('February 29'), findsOneWidget);

    await create('event', 'Later', toggle: 'Pin event');
    expect(
      find.bySemanticsLabel(RegExp('February 29.*Events')),
      findsOneWidget,
    );
    await tap(find.text('Later').first);
    await tester.enterText(find.byType(TextFormField).last, 'Event details');
    await tap(find.text('Save event'));
    expect(find.textContaining('Event details'), findsNWidgets(2));
    await tap(find.text('Today').first);
    await create('event', 'Nearest', toggle: 'Pin event');
    expect(find.text('All events'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Later').last).dy,
      lessThan(tester.getTopLeft(find.text('Nearest').last).dy),
    );
    await tap(find.text('Home').last);
    expect(find.text('This week only'), findsOneWidget);
    expect(find.text('Today task'), findsOneWidget);
    expect(find.text('Weekly Objectives'), findsOneWidget);
    expect(find.text('Nearest'), findsOneWidget);
    expect(find.text('Later'), findsNothing);
    expect(find.text('0 / 1'), findsOneWidget);
    await tap(find.byTooltip('Unpin event'));
    expect(find.text('Later'), findsOneWidget);
    now = DateTime(2028, 2, 29);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('Today task'), findsNothing);
    now = DateTime(2028, 3, 6);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('0 of 1 completed'), findsOneWidget);
    await tap(find.byTooltip('Weekly history and recovery'));
    expect(find.textContaining('100%'), findsOneWidget);
  });
}
