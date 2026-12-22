import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_os/core/clock.dart';
import 'package:life_os/core/db/life_database.dart';
import 'package:life_os/features/finance/shared.dart';
import 'package:life_os/features/home/state.dart';
import 'package:life_os/features/planner/state.dart';
import 'package:life_os/features/settings/preferences.dart';
import 'package:life_os/features/vault/archive.dart';
import 'package:life_os/features/vault/collections.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'reminders skip unrelated data and refresh after an event change',
    (tester) async {
      final db = LifeDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      var now = DateTime(2026, 12, 21, 10);
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(() => now),
        ],
      );
      final calls = <List>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(storage, (call) async {
        if (call.method == 'schedule') calls.add(call.arguments as List);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(storage, null));
      container.listen(syncProvider, (_, _) {});
      await container.read(syncProvider.future);
      expect(calls.single, isEmpty);
      expect(container.read(financeProvider.exists), isFalse);
      expect(container.read(allEventsProvider.exists), isFalse);
      await db.customStatement("INSERT INTO preferences VALUES('events','1')");
      container.invalidate(flagsProvider);
      await container.read(syncProvider.future);
      expect(calls, hasLength(2));
      now = now.add(const Duration(minutes: 1));
      await tester.pump(const Duration(minutes: 1));
      container.invalidate(taskRevision);
      await container.read(syncProvider.future);
      expect(calls, hasLength(2));
      await db.customStatement(
        "INSERT INTO events(title,day,minute,description,pinned) VALUES('Test','2026-12-21',735,'',0)",
      );
      container.invalidate(eventRevision);
      await container.read(syncProvider.future);
      expect(calls.last, ['2026-12-21 12:15']);
      expect(container.read(allEventsProvider.exists), isFalse);
      expect(container.read(financeProvider.exists), isFalse);
      container.dispose();
    },
  );

  testWidgets('collection counts, search, trash and restore stay in sync', (
    tester,
  ) async {
    final db = LifeDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.runAsync(
      () => saveItem(db, {
        'title': 'A note',
        'kind': 'Note',
        'body': 'Find me',
        'day': '2026-12-21',
        'folder': '',
        'tags': '',
        'extra': '{}',
        'pinned': 0,
      }, DateTime(2026, 12, 21)),
    );
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
    container.listen(collectionCountsProvider, (_, _) {});
    expect(await container.read(collectionCountsProvider.future), {'Note': 1});
    expect(container.read(itemsProvider.exists), isFalse);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: CollectionsPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pumpAndSettle();
    expect(find.text('No items here yet.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'find ME');
    await tester.pumpAndSettle();
    expect(find.text('A note'), findsOneWidget);
    await tester.tap(find.byTooltip('Move to trash'));
    await tester.pumpAndSettle();
    expect(await container.read(collectionCountsProvider.future), isEmpty);
    await tester.tap(find.text('Trash'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Restore'));
    await tester.pumpAndSettle();
    expect(await container.read(collectionCountsProvider.future), {'Note': 1});
  });
}
