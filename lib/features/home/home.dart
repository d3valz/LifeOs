import 'package:flutter/services.dart';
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

class HomePage extends ConsumerWidget {
  const HomePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(localTimeProvider);
    final theme = Theme.of(context);
    ref.watch(weekProvider);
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
      child: ScheduleView(
        day: null,
        builder: (view) {
          final unfinished = view.yesterday
              .where((task) => !task.done)
              .toList();
          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
            children:
                <Widget>[
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  dates.formatFullDate(now),
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                                Semantics(
                                  header: true,
                                  child: Text(
                                    name == null
                                        ? greeting
                                        : '$greeting, $name.',
                                    softWrap: true,
                                    style: theme.textTheme.headlineMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Settings',
                            onPressed: () => context.push('/settings'),
                            icon: const Icon(Icons.settings_outlined),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      DailyProgress(
                        counts: view.stats[dayKey(now)] ?? const Counts(0, 0),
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
                      WeekStrip(now: now, stats: view.stats, open: browse),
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
                              "Today's main tasks",
                              style: theme.textTheme.titleLarge,
                            ),
                          ),
                          IconButton.filled(
                            tooltip: 'Add task',
                            onPressed: () => editTask(context, now),
                            icon: const Icon(Icons.add),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (view.tasks.isEmpty)
                        const Text('Tap + to add your first task for today.'),
                      for (final task in view.tasks) TaskTile(task: task),
                      const WeeklySection(),
                      const Pins(nearest: true),
                      const HomeFinance(),
                    ]
                    .map(
                      (child) => child is WeekStrip
                          ? child
                          : Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: child,
                            ),
                    )
                    .toList(),
          );
        },
      ),
    );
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
        skipLoadingOnReload: false,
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
    final colors = Theme.of(context).colorScheme;
    final minute = draft.minute;
    final info = [
      if (minute != null)
        TimeOfDay(hour: minute ~/ 60, minute: minute % 60).format(context),
      if (draft.priority != 'Normal') '${draft.priority} priority',
      if (archived) task.done ? 'Completed' : 'Unfinished',
    ].join('  ·  ');
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: task.done ? const Color(0xff302116) : colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (!archived)
                  Checkbox(
                    value: task.done,
                    semanticLabel: task.done
                        ? 'Uncomplete ${draft.title}'
                        : 'Complete ${draft.title}',
                    onChanged: (done) async {
                      final saved = await change(
                        ref,
                        (repo) => repo.setDone(task, done!),
                      );
                      if (saved && done == true) HapticFeedback.lightImpact();
                    },
                  ),
                Expanded(
                  child: InkWell(
                    excludeFromSemantics: true,
                    onTap: archived
                        ? null
                        : () => editTask(
                            context,
                            DateTime.parse(draft.day),
                            task,
                          ),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            draft.title,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  decoration: task.done
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: task.done
                                      ? colors.onSurfaceVariant
                                      : null,
                                ),
                          ),
                          if (draft.description.isNotEmpty)
                            Text(draft.description),
                          if (info.isNotEmpty)
                            Text(
                              info,
                              style: TextStyle(color: colors.onSurfaceVariant),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (!archived)
                  IconButton(
                    tooltip: 'Edit ${draft.title}',
                    onPressed: () =>
                        editTask(context, DateTime.parse(draft.day), task),
                    icon: const Icon(Icons.edit_outlined),
                  ),
              ],
            ),
            if (archived && !task.done)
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
    final today = shift(ref.watch(localTimeProvider), 0);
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
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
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
                  TextButton.icon(
                    onPressed: () => editTask(context, day),
                    icon: const Icon(Icons.add),
                    label: const Text('Add task'),
                  ),
                const SizedBox(height: 12),
                if (view.tasks.isEmpty) const Text('No tasks assigned.'),
                for (final task in view.tasks)
                  TaskTile(task: task, archived: archived),
              ],
            );
          },
        ),
      ),
    );
  }
}
