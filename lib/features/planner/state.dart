import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clock.dart';
import '../../core/db/life_database.dart';
import '../home/state.dart';
import '../home/tasks.dart';
import 'repository.dart';

final plannerProvider = Provider(
  (ref) =>
      PlannerRepository(ref.watch(databaseProvider), ref.watch(clockProvider)),
);
final weekProvider = FutureProvider((ref) {
  ref.watch(localTimeProvider.select((date) => dayKey(monday(date))));
  return ref.watch(plannerProvider).weeks();
});
final pinsProvider = FutureProvider(
  (ref) => ref.watch(plannerProvider).pins(ref.watch(localTimeProvider)),
);
final eventRevision = Provider((ref) => Object());
final allEventsProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(plannerProvider).allEvents(),
);

// The calendar and agenda share the already loaded, latest-first event list.
final eventsByDayProvider = Provider.autoDispose((ref) {
  final events = ref.watch(allEventsProvider.select((state) => state.value));
  final days = <String, List<Event>>{};
  for (final event in events ?? const <Event>[]) {
    (days[event.day] ??= []).add(event);
  }
  return days;
});

Future<bool> mutate(
  WidgetRef ref,
  Future<void> Function(PlannerRepository) action, {
  bool weekly = false,
}) async {
  final container = ProviderScope.containerOf(ref.context, listen: false);
  final messenger = ScaffoldMessenger.of(ref.context);
  try {
    await action(ref.read(plannerProvider));
    return true;
  } catch (_) {
    if (messenger.mounted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not save. Check the date and try again.'),
        ),
      );
    }
    return false;
  } finally {
    if (messenger.mounted) {
      if (weekly) {
        container.invalidate(weekProvider);
      } else {
        container.invalidate(pinsProvider);
        container.invalidate(eventRevision);
        container.invalidate(allEventsProvider);
      }
    }
  }
}

class PlannerData<T> extends ConsumerWidget {
  const PlannerData(this.provider, this.builder, {super.key});
  final FutureProvider<T> provider;
  final Widget Function(T) builder;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(provider)
      .when(
        data: builder,
        skipLoadingOnReload: true,
        loading: () => const LinearProgressIndicator(),
        error: (_, _) => TextButton(
          onPressed: () => ref.invalidate(provider),
          child: const Text('Unable to load. Retry'),
        ),
      );
}
