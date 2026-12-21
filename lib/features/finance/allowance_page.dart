import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../home/state.dart';
import 'history.dart';
import 'models.dart';
import 'school_forms.dart';
import 'shared.dart';

class AllowancePage extends ConsumerStatefulWidget {
  const AllowancePage({super.key});
  @override
  ConsumerState<AllowancePage> createState() => _AllowanceState();
}

class _AllowanceState extends ConsumerState<AllowancePage> {
  DateTime? selected;
  @override
  Widget build(BuildContext context) {
    final now = ref.watch(localTimeProvider);
    final day = selected ?? now;
    final monday = calendarDay(day, 1 - day.weekday);
    final days = List.generate(7, (i) => calendarDay(monday, i));
    return Scaffold(
      appBar: AppBar(title: const Text('Allowance')),
      body: SafeArea(
        child: FinanceView((f) {
          final school = f.school;
          final records = days
              .map((d) => school.allocations[schoolDay(d)])
              .whereType<Allocation>();
          int sum(int Function(Allocation) get) =>
              records.fold(0, (total, a) => total + get(a));
          final rate = school.rate;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              VisibilityButton(f),
              if (f.hidden)
                const Text('Show amounts to manage allowance.')
              else ...[
                Panel([
                  if (rate == null)
                    const Text(
                      'Choose a spending and savings split before confirming your first receipt.',
                    )
                  else
                    Text(
                      '${100 - rate}% spending · $rate% savings',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  OutlinedButton.icon(
                    onPressed: () => setupSchool(context, f, now),
                    icon: const Icon(Icons.tune),
                    label: const Text('Schedule and split'),
                  ),
                ]),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous week',
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () =>
                          setState(() => selected = calendarDay(monday, -7)),
                    ),
                    Expanded(
                      child: TextButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            firstDate: DateTime(1),
                            lastDate: DateTime(9999, 12, 31),
                            initialDate: day,
                            currentDate: now,
                          );
                          if (mounted && picked != null) {
                            setState(() => selected = picked);
                          }
                        },
                        child: Text(
                          '${dateLabel(context, monday)} – ${dateLabel(context, days.last)}',
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next week',
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () =>
                          setState(() => selected = calendarDay(monday, 7)),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: () => setState(() => selected = null),
                  child: const Text('This week'),
                ),
                Panel([
                  Figure(
                    'Expected',
                    php(days.fold<int>(0, (n, d) => n + school.expected(d))),
                  ),
                  Figure('Confirmed', php(sum((a) => a.received))),
                  const Divider(),
                  Figure(
                    'Planned spending',
                    php(sum((a) => a.plannedSpending)),
                  ),
                  Figure('Planned savings', php(sum((a) => a.plannedSaving))),
                  Figure('Actual spending', php(sum((a) => a.spent))),
                  Figure('Actual savings', php(sum((a) => a.saved))),
                  Figure(
                    'Spending plan left',
                    php(sum((a) => a.remainingSpend)),
                  ),
                  Figure('Unallocated', php(sum((a) => a.unallocated))),
                  const Text(
                    'By scheduled week. Only expenses and reserves linked to these receipts count. Unallocated is the remainder of those receipts. Check your spendable account balance before using it.',
                  ),
                ]),
                for (final date in days) _DayCard(f, date, now),
                if (school.allocations.isNotEmpty)
                  ExpansionTile(
                    title: const Text('All confirmed receipts'),
                    children: [
                      for (final a in school.allocations.values)
                        ListTile(
                          title: Text(a.receipt.day),
                          subtitle: Text(
                            '${php(a.received)} · ${a.receipt.rate}% savings plan',
                          ),
                          onTap: () => openPage(context, Details(a.receipt.id)),
                        ),
                    ],
                  ),
              ],
            ],
          );
        }),
      ),
    );
  }
}

class _DayCard extends StatelessWidget {
  const _DayCard(this.f, this.date, this.now);
  final Finance f;
  final DateTime date, now;
  @override
  Widget build(BuildContext context) {
    final day = schoolDay(date);
    final school = f.school;
    final receipt = school.allocations[day];
    final exception = school.exceptions[day];
    final expected = school.expected(date);
    final future = day.compareTo(schoolDay(now)) > 0;
    return Panel([
      Text(
        MaterialLocalizations.of(context).formatFullDate(date),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      if (exception != null)
        Text(
          [
            exception.reason,
            if (exception.note.isNotEmpty) exception.note,
          ].join(' · '),
        ),
      if (expected > 0) Figure('Expected', php(expected)),
      if (receipt == null) ...[
        Text(
          expected == 0
              ? exception == null
                    ? 'Not scheduled'
                    : 'Skipped'
              : future
              ? 'Upcoming'
              : 'Unconfirmed',
        ),
        Wrap(
          children: [
            if (!future && expected > 0)
              FilledButton(
                onPressed: () => school.rate == null
                    ? setupSchool(context, f, now)
                    : confirmAllowance(context, f, date),
                child: Text(
                  school.rate == null ? 'Choose split' : 'Receive allowance',
                ),
              ),
            TextButton(
              onPressed: () => editException(context, f, date),
              child: Text(
                exception == null ? 'Date exception' : 'Edit exception',
              ),
            ),
          ],
        ),
      ] else ...[
        Figure(
          'Received · ${f.accounts[receipt.receipt.account]!.name}',
          php(receipt.received),
        ),
        Figure('Planned spending', php(receipt.plannedSpending)),
        Figure(
          'Planned savings · ${receipt.receipt.rate}%',
          php(receipt.plannedSaving),
        ),
        Figure('Spent', php(receipt.spent)),
        Figure('Reserved', php(receipt.saved)),
        Figure('Unallocated', php(receipt.unallocated)),
        Wrap(
          children: [
            if (receipt.unallocated > 0) ...[
              TextButton(
                onPressed: () => recordSpending(context, f, receipt),
                child: const Text('Record spending'),
              ),
              TextButton(
                onPressed: () => _chooseGoal(context, receipt),
                child: const Text('Save to goal'),
              ),
            ],
            TextButton(
              onPressed: () => openPage(context, Details(receipt.receipt.id)),
              child: const Text('Receipt details'),
            ),
          ],
        ),
        for (final link in school.links.values.where(
          (e) => e.day == day && e.rate == null,
        ))
          TextButton(
            onPressed: () => openPage(context, Details(link.id)),
            child: Text('Expense #${link.id} · ${php(link.amount)}'),
          ),
      ],
    ]);
  }

  Future<void> _chooseGoal(BuildContext context, Allocation allocation) async {
    final goals = f.school.goals.values.where((goal) => goal.reached == null);
    if (goals.isEmpty) {
      newGoal(context);
      return;
    }
    final goal = await showDialog<Goal>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Choose a goal'),
        children: [
          for (final g in goals)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, g),
              child: Text(g.title),
            ),
        ],
      ),
    );
    if (context.mounted && goal != null) {
      contribute(context, f, goal, receipt: allocation.receipt.day);
    }
  }
}
