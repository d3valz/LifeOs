import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'tasks.dart';
import '../planner/editor.dart';
import '../planner/repository.dart';
import '../planner/state.dart';

String _weekRange(BuildContext context, String week) {
  final first = DateTime.parse(week);
  final dates = MaterialLocalizations.of(context);
  final last = shift(first, 6);
  final year = first.year == last.year ? '' : ', ${first.year}';
  return '${dates.formatMediumDate(first)}$year – ${dates.formatMediumDate(last)}, ${last.year}';
}

class WeeklySection extends StatelessWidget {
  const WeeklySection({super.key});
  @override
  Widget build(BuildContext context) => PlannerData(weekProvider, (view) {
    final counts = Counts(
      view.current.where((o) => o.done).length,
      view.current.length,
    );
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text(
          'Weekly Objectives',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(
          _weekRange(context, view.week),
          style: TextStyle(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: LinearProgressIndicator(
                value: counts.total == 0 ? 0 : counts.done / counts.total,
                minHeight: 8,
                borderRadius: BorderRadius.circular(8),
                backgroundColor: colors.outlineVariant,
              ),
            ),
            const SizedBox(width: 12),
            Text('${counts.done}/${counts.total} · ${counts.percent}%'),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextButton.icon(
                onPressed: () => editWeekly(context),
                icon: const Icon(Icons.add),
                label: const Text('Add Weekly Objective'),
              ),
            ),
            IconButton(
              tooltip: 'Weekly history and recovery',
              icon: const Icon(Icons.history),
              onPressed: () => Navigator.of(
                context,
                rootNavigator: true,
              ).push(MaterialPageRoute<void>(builder: (_) => const _History())),
            ),
          ],
        ),
        ExpansionTile(
          key: const PageStorageKey('weekly-objectives'),
          initiallyExpanded: true,
          tilePadding: EdgeInsets.zero,
          title: const Text('This week’s objectives'),
          children: [
            if (view.current.isEmpty)
              const Text('No weekly objectives assigned.'),
            for (final o in view.current) _WeeklyTile(o),
            if (view.past.any((o) => !o.done && !o.recovered))
              TextButton.icon(
                onPressed: () =>
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(builder: (_) => const _History()),
                    ),
                icon: const Icon(Icons.restore),
                label: const Text('Recover unfinished weekly objectives'),
              ),
          ],
        ),
      ],
    );
  });
}

class _WeeklyTile extends ConsumerWidget {
  const _WeeklyTile(this.task, {this.past = false});
  final Objective task;
  final bool past;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = [
      if (task.description.isNotEmpty) task.description,
      if (!past && task.repeating) 'Repeats Mondays',
      if (past)
        task.done
            ? 'Completed'
            : task.recovered
            ? 'Already carried into this week'
            : 'Unfinished',
    ];
    return Card(
      color: task.done
          ? const Color(0xff302116)
          : Theme.of(context).colorScheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            onTap: past ? null : () => editWeekly(context, task),
            leading: past
                ? null
                : Checkbox(
                    value: task.done,
                    semanticLabel: task.done
                        ? 'Undo ${task.title}'
                        : 'Complete ${task.title}',
                    onChanged: (value) async {
                      final ok = await mutate(
                        ref,
                        (repo) => repo.complete(task, value!),
                        weekly: true,
                      );
                      if (ok && value == true) HapticFeedback.lightImpact();
                    },
                  ),
            title: Text(
              task.title,
              style: TextStyle(
                decoration: task.done ? TextDecoration.lineThrough : null,
              ),
            ),
            subtitle: info.isEmpty ? null : Text(info.join('\n')),
            trailing: past ? null : const Icon(Icons.edit_outlined),
          ),
          if (past && !task.done && !task.recovered)
            TextButton(
              onPressed: () =>
                  mutate(ref, (repo) => repo.recover(task), weekly: true),
              child: const Text('Recover this week'),
            ),
        ],
      ),
    );
  }
}

class _History extends StatelessWidget {
  const _History();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Weekly history')),
    body: SafeArea(
      child: PlannerData(weekProvider, (view) {
        final weeks = view.history.keys.toList();
        if (weeks.isEmpty) {
          return const Center(child: Text('No past weekly objectives.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: weeks.length,
          itemBuilder: (_, index) {
            final week = weeks[index];
            final counts = view.history[week]!;
            return ExpansionTile(
              key: PageStorageKey(week),
              initiallyExpanded: index == 0,
              title: Text(_weekRange(context, week)),
              subtitle: Text(
                '${counts.done} / ${counts.total} completed · ${counts.percent}%',
              ),
              children: [
                for (final task in view.past.where((o) => o.week == week))
                  _WeeklyTile(task, past: true),
              ],
            );
          },
        );
      }),
    ),
  );
}
