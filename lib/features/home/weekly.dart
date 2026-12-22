import '../../app/swipe.dart';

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
  if (first.month == last.month) {
    return '${dates.formatMonthYear(first).split(" ").first} ${first.day}–${last.day}, ${last.year}';
  }
  return '${dates.formatMediumDate(first)} – ${dates.formatMediumDate(last)}';
}

class WeeklySection extends StatelessWidget {
  const WeeklySection({
    required this.expanded,
    required this.onExpand,
    super.key,
  });
  final bool expanded;
  final ValueChanged<bool> onExpand;
  @override
  Widget build(BuildContext context) => PlannerData(weekProvider, (view) {
    final counts = Counts(
      view.current.where((o) => o.done).length,
      view.current.length,
    );
    final last = !expanded || view.current.isEmpty;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: InkTone.card,
        border: Border.all(color: InkTone.border),
        borderRadius: BorderRadius.vertical(
          top: const Radius.circular(18),
          bottom: Radius.circular(last ? 18 : 0),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Weekly history and recovery',
                icon: const Icon(Icons.history, color: InkTone.blue),
                onPressed: () =>
                    Navigator.of(context, rootNavigator: true).push(
                      MaterialPageRoute<void>(builder: (_) => const _History()),
                    ),
              ),
              Expanded(
                child: InkWell(
                  onTap: () => onExpand(!expanded),
                  child: Column(
                    children: [
                      Text(
                        'Weekly Objectives',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        _weekRange(context, view.week),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              Plus('Add Weekly Objective', () => editWeekly(context)),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox.square(
            dimension: 82,
            child: Stack(
              fit: StackFit.expand,
              children: [
                TweenAnimationBuilder<double>(
                  duration: motion(context, 250),
                  tween: Tween(
                    begin: 0,
                    end: counts.total == 0 ? 0.0 : counts.done / counts.total,
                  ),
                  builder: (_, v, _) => CircularProgressIndicator(
                    value: v,
                    color: InkTone.blue,
                    strokeCap: StrokeCap.round,
                    strokeWidth: 7,
                  ),
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${counts.percent}%',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: () => onExpand(!expanded),
            icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
            label: Text(
              '${counts.done} of ${counts.total} completed',
              style: const TextStyle(color: InkTone.text),
            ),
          ),
          if (expanded && view.current.isEmpty)
            const Text('No weekly objectives assigned.'),
        ],
      ),
    );
  });
}

class WeeklyRecovery extends StatelessWidget {
  const WeeklyRecovery({super.key});
  @override
  Widget build(BuildContext c) => PlannerData(
    weekProvider,
    (v) => v.past.any((o) => !o.done && !o.recovered)
        ? TextButton.icon(
            onPressed: () => Navigator.of(
              c,
              rootNavigator: true,
            ).push(MaterialPageRoute<void>(builder: (_) => const _History())),
            icon: const Icon(Icons.restore),
            label: const Text('Recover unfinished weekly objectives'),
          )
        : const SizedBox.shrink(),
  );
}

class WeeklyTile extends ConsumerWidget {
  const WeeklyTile(
    this.task, {
    super.key,
    this.past = false,
    this.last = false,
  });
  final Objective task;
  final bool past, last;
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
    final face = TaskFace(task.title, task.done, task.category, info);
    if (past) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              face,
              if (!task.done && !task.recovered)
                TextButton(
                  onPressed: () =>
                      mutate(ref, (r) => r.recover(task), weekly: true),
                  child: const Text('Recover this week'),
                ),
            ],
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: InkTone.card,
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(last ? 18 : 0),
        ),
      ),
      child: SwipeCard(
        tint: task.done
            ? Color.alphaBlend(
                InkTone.sage.withValues(alpha: .06),
                InkTone.card,
              )
            : InkTone.card,
        key: ValueKey('week-${task.id}'),
        title: task.title,
        done: task.done,
        edit: () => editWeekly(context, task),
        remove: () => mutate(ref, (r) => r.deleteWeekly(task), weekly: true),
        toggle: (v) => mutate(ref, (r) => r.complete(task, v), weekly: true),
        child: face,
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
                  WeeklyTile(task, past: true),
              ],
            );
          },
        );
      }),
    ),
  );
}
