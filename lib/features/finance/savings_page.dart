import '../../app/components.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../home/state.dart';
import 'models.dart';
import 'shared.dart';
import 'school_forms.dart';
import 'repository.dart';

class SavingsPage extends ConsumerWidget {
  const SavingsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(localTimeProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Savings goals'),
        actions: const [
          BadgeIcon(Icons.savings_outlined, InkTone.sage),
          SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        child: FinanceView((f) {
          final school = f.school;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: VisibilityButton(f),
              ),
              if (f.hidden)
                const Text('Show amounts to manage savings.')
              else ...[
                Panel([
                  Figure('Owned', php(f.available)),
                  Figure('Reserved', php(f.reserved)),
                  Figure('Spendable', php(f.spendable), large: true),
                  for (final a in f.active)
                    if (school.inAccount(a.id) > 0)
                      Figure(
                        'Reserved in ${a.name}',
                        php(school.inAccount(a.id)),
                      ),
                ]),
                FilledButton.icon(
                  onPressed: () => newGoal(context),
                  icon: const Icon(Icons.add),
                  label: const Text('New goal'),
                ),
                const SizedBox(height: 16),
                if (school.goals.isEmpty) const Text('No savings goals yet.'),
                for (final g in school.goals.values) _GoalPanel(f, g, now),
                if (school.goals.isNotEmpty)
                  const Text(
                    'Estimates assume all planned savings from future school days go to one goal at a time. They use your current split, term and known exceptions. Actual receipts may vary. No automatic contributions.',
                  ),
              ],
            ],
          );
        }),
      ),
    );
  }
}

class _GoalPanel extends StatelessWidget {
  const _GoalPanel(this.f, this.goal, this.now);
  final Finance f;
  final Goal goal;
  final DateTime now;
  @override
  Widget build(BuildContext context) {
    final school = f.school;
    final saved = school.inGoal(goal.id);
    final estimate = school.estimate(goal.id, now);
    final rate = school.rate;
    final history = school.movements.values.where((m) => m.goal == goal.id);
    return Panel([
      Row(
        children: [
          if (goal.icon.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 48),
                child: Text(
                  goal.icon,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          Expanded(
            child: Text(
              goal.title,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          Text(
            '${(saved * 100) ~/ goal.target}%',
            style: const TextStyle(
              color: InkTone.sage,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
      if (goal.description.isNotEmpty)
        Text(goal.description, style: Theme.of(context).textTheme.bodySmall),
      if (goal.deadline != null)
        Text(
          'Deadline · ${dateLabel(context, DateTime.parse(goal.deadline!))}',
        ),
      Figure('Reserved', php(saved)),
      Figure('Target', php(goal.target)),
      LinearProgressIndicator(
        color: InkTone.sage,
        value: (saved / goal.target).clamp(0, 1),
        minHeight: 8,
        semanticsLabel: 'Goal progress',
      ),
      const SizedBox(height: 8),
      if (goal.reached != null)
        Text(
          'Achieved · ${stamp(context, DateTime.fromMicrosecondsSinceEpoch(goal.reached!))}',
          style: const TextStyle(color: InkTone.sage),
        )
      else ...[
        Figure('Remaining', php(goal.target - saved)),
        if (estimate != null)
          Text(
            'Estimated completion · ${dateLabel(context, estimate)} at $rate% savings',
          )
        else
          Text(
            rate == null
                ? 'Choose your allowance split for an estimate.'
                : rate == 0
                ? 'No estimate at 0% savings.'
                : 'No estimated finish within 10 years on this schedule.',
          ),
        FilledButton(
          onPressed: () => contribute(context, f, goal),
          child: const Text('Add savings'),
        ),
      ],
      ExpansionTile(
        key: PageStorageKey('goal-${goal.id}'),
        tilePadding: EdgeInsets.zero,
        title: const Text('Contribution history'),
        children: [
          if (history.isEmpty) const Text('No contributions yet.'),
          for (final movement in history) _MovementTile(f, movement),
        ],
      ),
    ]);
  }
}

class _MovementTile extends ConsumerWidget {
  const _MovementTile(this.f, this.m);
  final Finance f;
  final Movement m;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final left = m.amount > 0 ? f.school.left(m) : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        Figure(
          m.amount > 0
              ? 'Contribution'
              : m.undo
              ? 'Undone'
              : 'Released',
          php(m.amount.abs()),
        ),
        Text('${f.accounts[m.account]!.name} · ${stamp(context, m.localTime)}'),
        if (m.allowance != null) Text('Allowance · ${m.allowance}'),
        if (left > 0) ...[
          Figure('Still reserved', php(left)),
          Wrap(
            children: [
              TextButton(
                onPressed: () => releaseSavings(context, f, m),
                child: const Text('Release'),
              ),
              if (left == m.amount)
                TextButton(
                  onPressed: () async {
                    final undo = await confirm(
                      context,
                      'Undo contribution?',
                      'This releases the reserve and revokes the contribution activity and any achievement that falls below target.',
                      'Undo',
                    );
                    if (undo && context.mounted) {
                      await perform(
                        context,
                        () => ref
                            .read(financeRepositoryProvider)
                            .release(
                              operationKey(),
                              m.id,
                              m.amount,
                              undo: true,
                            ),
                      );
                    }
                  },
                  child: const Text('Undo contribution'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
