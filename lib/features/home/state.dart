import '../../core/activity/ledger.dart';

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clock.dart';
import '../../core/db/life_database.dart';
import 'tasks.dart';

final tasksProvider = Provider(
  (ref) =>
      TaskRepository(ref.watch(databaseProvider), ref.watch(clockProvider)),
);

final localTimeProvider = Provider<DateTime>((ref) {
  final now = ref.watch(clockProvider)();
  // Recalculate wall time every minute, including at local midnight.
  final timer = Timer(
    const Duration(minutes: 1) -
        Duration(
          seconds: now.second,
          milliseconds: now.millisecond,
          microseconds: now.microsecond,
        ),
    ref.invalidateSelf,
  );
  final listener = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  ref.onDispose(listener.dispose);
  return now;
});

final rolloverProvider = FutureProvider((ref) {
  ref.watch(localTimeProvider.select(dayKey));
  return ActivityLedger(ref.watch(databaseProvider))
      .finalize(ref.read(clockProvider)());
});
final taskRevision = Provider((ref) => Object());
final homeScheduleProvider = FutureProvider.autoDispose((ref) {
  ref.watch(taskRevision);
  ref.watch(localTimeProvider.select(dayKey));
  return ref
      .watch(tasksProvider)
      .load(ref.read(clockProvider)(), weekOnly: true);
});

final scheduleProvider = FutureProvider.autoDispose.family<Schedule, String?>((
  ref,
  selected,
) {
  ref.watch(localTimeProvider.select(dayKey));
  return ref
      .watch(tasksProvider)
      .load(ref.read(clockProvider)(), selected: selected);
});

Future<bool> change(
  WidgetRef ref,
  Future<void> Function(TaskRepository) operation,
) async {
  final scope = ProviderScope.containerOf(ref.context, listen: false);
  final messenger = ScaffoldMessenger.of(ref.context);
  try {
    await operation(ref.read(tasksProvider));
    return true;
  } catch (_) {
    if (messenger.mounted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Could not save. Check the task and date, then try again.',
          ),
        ),
      );
    }
    return false;
  } finally {
    if (messenger.mounted) {
      scope.invalidate(taskRevision);
      scope.invalidate(scheduleProvider);
    }
  }
}
