import '../finance/allowance_page.dart';
import '../../app/swipe.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../finance/tracker.dart';
import '../settings/display_name.dart';
import '../planner/events.dart';
import 'weekly.dart';
import '../planner/state.dart';
import 'editor.dart';
import 'progress.dart';
import 'state.dart';
import 'tasks.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});
  @override
  ConsumerState<HomePage> createState() => _HomeState();
}

class _HomeState extends ConsumerState<HomePage> {
  bool expanded = true;
  @override
  Widget build(BuildContext context) {
    final now = ref.watch(
      localTimeProvider.select((d) => DateTime(d.year, d.month, d.day, d.hour)),
    );
    final theme = Theme.of(context);
    final currentLength = ref.watch(
      weekProvider.select((v) => v.value?.current.length ?? 0),
    );
    final name = ref.watch(displayNameProvider).value;
    final greeting = now.hour < 12
        ? 'Good morning'
        : now.hour < 18
        ? 'Good afternoon'
        : 'Good evening';
    final dates = MaterialLocalizations.of(context);
    void browse([DateTime? selected]) {
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(builder: (_) => DaysPage(initial: selected)),
      );
    }

    return SafeArea(
      child: _HomeSchedule(
        builder: (view) {
          final unfinished = view.yesterday
              .where((task) => !task.done)
              .toList();
          final top = <Widget>[
            Brand(
              action: IconButton(
                tooltip: 'Settings',
                onPressed: () => context.push('/settings'),
                icon: const Icon(Icons.settings_outlined),
              ),
            ),
            Text(
              dates.formatMediumDate(now),
              style: const TextStyle(color: InkTone.muted, fontSize: 16),
            ),
            const SizedBox(height: 4),
            Semantics(
              header: true,
              child: Text(
                name == null ? greeting : '$greeting, $name.',
                style: theme.textTheme.headlineMedium,
              ),
            ),
            const SizedBox(height: 16),
            Consumer(
              builder: (_, ref, _) {
                final count = ref.watch(
                  homeScheduleProvider.select(
                    (v) => v.value?.stats[dayKey(now)],
                  ),
                );
                return DailyProgress(counts: count ?? const Counts(0, 0));
              },
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('This week', style: theme.textTheme.titleMedium),
                TextButton.icon(
                  onPressed: () => browse(),
                  icon: const Icon(Icons.history),
                  label: const Text('History & plans'),
                ),
              ],
            ),
            Consumer(
              builder: (_, ref, _) => WeekStrip(
                now: now,
                stats:
                    ref.watch(
                      homeScheduleProvider.select((s) => s.value?.stats),
                    ) ??
                    view.stats,
                open: browse,
              ),
            ),
            const SizedBox(height: 12),
            if (unfinished.isNotEmpty)
              Card(
                child: ExpansionTile(
                  title: const Text('Unfinished yesterday'),
                  subtitle: Text(
                    '${unfinished.where((t) => !t.recovered).length} available to recover',
                  ),
                  children: [
                    for (final task in unfinished)
                      TaskTile(task: task, archived: true),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    "Today's tasks",
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                Plus('Add task', () => editTask(context, now)),
              ],
            ),
            const SizedBox(height: 8),
            if (view.tasks.isEmpty)
              const Text('Tap + to add your first task for today.'),
          ];
          final weeklyCount = expanded ? currentLength : 0;
          final bottom = [
            if (expanded) const WeeklyRecovery(),
            const Pins(nearest: true),
            const AllowancePrompt(),
            const HomeFinance(),
          ];
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount:
                top.length +
                view.tasks.length +
                1 +
                weeklyCount +
                bottom.length,
            itemBuilder: (_, index) {
              if (index < top.length) {
                return top[index];
              }
              final i = index - top.length;
              final j = i - view.tasks.length;
              if (j == 0) {
                return WeeklySection(
                  expanded: expanded,
                  onExpand: (v) => setState(() => expanded = v),
                );
              }
              if (j > weeklyCount) {
                return bottom[j - weeklyCount - 1];
              }
              if (j > 0) {
                return _ObjectiveAt(j - 1, j == weeklyCount);
              }
              return _TaskAt(i);
            },
          );
        },
      ),
    );
  }
}

// Rebuild the list structure only when membership or recovery changes.
class _HomeSchedule extends ConsumerWidget {
  const _HomeSchedule({required this.builder});
  final Widget Function(Schedule) builder;
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final source = homeScheduleProvider;
    ref.watch(
      source.select((state) {
        final data = state.value;
        return (
          state.hasError,
          data?.tasks.map((t) => t.id).join(','),
          data?.yesterday
              .map((t) => '${t.id}:${t.revision}:${t.recovered}')
              .join(','),
        );
      }),
    );
    final state = ref.read(source);
    if (state.hasError) {
      return Center(
        child: TextButton(
          onPressed: () => ref.invalidate(source),
          child: const Text('Unable to load tasks. Retry'),
        ),
      );
    }
    return state.value == null
        ? const Center(child: CircularProgressIndicator())
        : builder(state.value!);
  }
}

class _TaskAt extends ConsumerWidget {
  const _TaskAt(this.index);
  final int index;
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final source = homeScheduleProvider;
    ref.watch(
      source.select((s) {
        final row = s.value?.tasks.elementAtOrNull(index);
        return (row?.id, row?.revision);
      }),
    );
    final task = ref.read(source).value?.tasks.elementAtOrNull(index);
    return task == null
        ? const SizedBox.shrink()
        : TaskTile(key: ValueKey(task.id), task: task);
  }
}

class _ObjectiveAt extends ConsumerWidget {
  const _ObjectiveAt(this.index, this.last);
  final int index;
  final bool last;
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    ref.watch(
      weekProvider.select((s) {
        final row = s.value?.current.elementAtOrNull(index);
        return (row?.id, row?.revision);
      }),
    );
    final task = ref.read(weekProvider).value?.current.elementAtOrNull(index);
    return task == null
        ? const SizedBox.shrink()
        : WeeklyTile(task, key: ValueKey(task.id), last: last);
  }
}

class ScheduleView extends ConsumerWidget {
  const ScheduleView({super.key, required this.day, required this.builder});
  final String? day;
  final Widget Function(Schedule) builder;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(scheduleProvider(day))
      .when(
        data: builder,
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: FilledButton(
            onPressed: () => ref.invalidate(scheduleProvider(day)),
            child: const Text('Unable to load tasks. Retry'),
          ),
        ),
      );
}

class TaskTile extends ConsumerWidget {
  const TaskTile({super.key, required this.task, this.archived = false});
  final Task task;
  final bool archived;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = task.draft;
    final minute = draft.minute;
    final info = [
      if (minute != null && MediaQuery.textScalerOf(context).scale(16) > 22)
        TimeOfDay(hour: minute ~/ 60, minute: minute % 60).format(context),
      if (draft.priority != 'Normal') '${draft.priority} priority',
      if (archived) task.done ? 'Completed' : 'Unfinished',
    ].join('  ·  ');
    final face = TaskFace(
      draft.title,
      task.done,
      draft.category,
      time: minute != null && MediaQuery.textScalerOf(context).scale(16) <= 22
          ? TimeOfDay(hour: minute ~/ 60, minute: minute % 60).format(context)
          : null,
      [
        if (draft.description.isNotEmpty) draft.description,
        if (info.isNotEmpty) info,
      ],
    );
    if (archived) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              face,
              if (!task.done)
                task.recovered
                    ? const Text('Recovered today')
                    : TextButton.icon(
                        onPressed: () =>
                            change(ref, (repo) => repo.recover(task)),
                        icon: const Icon(Icons.restore),
                        label: const Text('Recover for today'),
                      ),
            ],
          ),
        ),
      );
    }
    return SwipeCard(
      key: ValueKey('day-${task.id}'),
      title: draft.title,
      done: task.done,
      edit: () => editTask(context, DateTime.parse(draft.day), task),
      remove: () => change(ref, (repo) => repo.delete(task)),
      toggle: (v) => change(ref, (r) => r.setDone(task, v)),
      child: face,
    );
  }
}

class DaysPage extends ConsumerStatefulWidget {
  const DaysPage({super.key, this.initial});
  final DateTime? initial;
  @override
  ConsumerState<DaysPage> createState() => _DaysState();
}

class _DaysState extends ConsumerState<DaysPage> {
  late DateTime? selected = widget.initial;
  @override
  Widget build(BuildContext context) {
    final today = ref.watch(localTimeProvider.select((d) => shift(d, 0)));
    final day = selected;
    final dates = MaterialLocalizations.of(context);
    final archived = day != null && day.isBefore(today);
    return Scaffold(
      appBar: AppBar(title: const Text('History & plans')),
      body: SafeArea(
        child: ScheduleView(
          day: day == null ? null : dayKey(day),
          builder: (view) {
            if (day == null) {
              final days = view.stats.keys.toList();
              return days.isEmpty
                  ? const Center(child: Text('No assigned days yet.'))
                  : ListView.builder(
                      itemCount: days.length,
                      itemBuilder: (_, index) {
                        final date = DateTime.parse(days[index]);
                        final counts = view.stats[days[index]]!;
                        return ListTile(
                          title: Text(dates.formatFullDate(date)),
                          subtitle: Text(
                            date.isAfter(today)
                                ? '${counts.total} scheduled'
                                : '${counts.done} / ${counts.total} completed · ${counts.percent}%',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => setState(() => selected = date),
                        );
                      },
                    );
            }
            final counts = view.stats[dayKey(day)];
            final header = <Widget>[
              TextButton(
                onPressed: () => setState(() => selected = null),
                child: const Text('All assigned days'),
              ),
              Text(
                dates.formatFullDate(day),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              if (counts != null)
                Text(
                  day.isAfter(today)
                      ? '${counts.total} scheduled'
                      : '${counts.done} / ${counts.total} completed · ${counts.percent}%',
                ),
              if (!archived)
                Align(
                  alignment: Alignment.centerRight,
                  child: Plus('Add task', () => editTask(context, day)),
                ),
              const SizedBox(height: 12),
              if (view.tasks.isEmpty) const Text('No tasks assigned.'),
            ];
            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: header.length + view.tasks.length,
              itemBuilder: (_, i) => i < header.length
                  ? header[i]
                  : TaskTile(
                      task: view.tasks[i - header.length],
                      archived: archived,
                    ),
            );
          },
        ),
      ),
    );
  }
}
