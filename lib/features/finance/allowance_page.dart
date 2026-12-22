import 'repository.dart';
import '../../app/components.dart';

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
      appBar: AppBar(
        actions: const [
          BadgeIcon(Icons.school_outlined, InkTone.peach),
          SizedBox(width: 16),
        ],
        title: const Text('Allowance'),
      ),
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
              Align(
                alignment: Alignment.centerRight,
                child: VisibilityButton(f),
              ),
              if (f.hidden)
                const Text('Show amounts to manage allowance.')
              else ...[
                AllocationPreview(f, day, key: ValueKey(rate)),
                Panel([
                  if (rate == null)
                    const Text(
                      'Choose a spending and savings split before confirming your first receipt.',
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
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final d in days)
                      if (school.expected(d) > 0 ||
                          school.exceptions.containsKey(schoolDay(d)))
                        ActionChip(
                          label: Text(weekdayPreview(school, d)),
                          onPressed: () => setState(() => selected = d),
                        ),
                  ],
                ),
                const SizedBox(height: 10),
                Panel([
                  Figure(
                    'Weekly projection',
                    php(days.fold<int>(0, (n, d) => n + school.expected(d))),
                  ),
                  Figure('Received this week', php(sum((a) => a.received))),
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

String weekdayPreview(School school, DateTime date) {
  final paid = school.allocations.containsKey(schoolDay(date));
  final value = school.expected(date);
  final name = const [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ][date.weekday - 1];
  return '$name · ${paid
      ? "Received"
      : value == 0
      ? "Skipped"
      : "Expected"}';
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

class AllowancePrompt extends ConsumerWidget {
  const AllowancePrompt({super.key});
  @override
  Widget build(BuildContext c, WidgetRef ref) {
    final date = ref.watch(localTimeProvider.select((d) => calendarDay(d, 0)));
    final f = ref.watch(financeProvider).value;
    if (f == null ||
        f.hidden ||
        f.school.expected(date) == 0 ||
        f.school.allocations.containsKey(schoolDay(date))) {
      return const SizedBox.shrink();
    }
    final amount = f.school.expected(date);
    return Panel([
      Figure('Allowance today', php(amount)),
      Wrap(
        spacing: 6,
        children: [
          FilledButton(
            onPressed: () => f.school.rate == null
                ? setupSchool(c, f, date)
                : confirmAllowance(c, f, date),
            child: const Text('Confirm Received'),
          ),
          TextButton(
            onPressed: () => editExpected(c, f, date),
            child: const Text('Edit Amount'),
          ),
          TextButton(
            onPressed: () async {
              final repo = ref.read(financeRepositoryProvider);
              if (await confirm(
                    c,
                    'Skip today’s allowance?',
                    'No income will be recorded. You can restore this date in Allowance.',
                    'Skip',
                  ) &&
                  c.mounted) {
                await perform(
                  c,
                  () => repo.exception(
                    operationKey(),
                    date,
                    amount: 0,
                    reason: 'Skipped',
                  ),
                );
              }
            },
            child: const Text('Skip'),
          ),
        ],
      ),
      if (f.school.rate == null)
        const Text('Choose your split first, then confirm the receipt.'),
    ]);
  }
}

class AllocationPreview extends ConsumerStatefulWidget {
  const AllocationPreview(this.finance, this.selected, {super.key});
  final Finance finance;
  final DateTime selected;
  @override
  ConsumerState<AllocationPreview> createState() => _AllocationState();
}

class _AllocationState extends ConsumerState<AllocationPreview> {
  int? draft;
  @override
  Widget build(BuildContext c) {
    final school = widget.finance.school;
    final rate = draft ?? school.rate;
    final base = school.rule(widget.selected).amount;
    final date = widget.selected;
    final month = List.generate(
      DateTime(date.year, date.month + 1, 0).day,
      (i) => DateTime(date.year, date.month, i + 1),
    );
    final expected = month.fold<int>(0, (n, d) => n + school.expected(d));
    final received = month.fold<int>(
      0,
      (n, d) => n + (school.allocations[schoolDay(d)]?.received ?? 0),
    );
    return Column(
      children: [
        Panel([
          Figure('Expected per school day', php(base), large: true),
          if (rate != null) ...[
            Text('Spending ${100 - rate}% · Savings $rate%'),
            Slider(
              value: rate.toDouble(),
              max: 100,
              divisions: 100,
              label: '$rate% savings',
              semanticFormatterCallback: (v) => '${v.round()}% savings',
              onChanged: (v) => setState(() => draft = v.round()),
            ),
            BalancePair(
              'Spend · ${100 - rate}%',
              php(base - savingShare(base, rate)),
              'Save · $rate%',
              php(savingShare(base, rate)),
              InkTone.peach,
              InkTone.sage,
            ),
            if (draft != null && draft != school.rate)
              FilledButton(
                onPressed: () => perform(
                  c,
                  () => ref
                      .read(financeRepositoryProvider)
                      .split(operationKey(), rate),
                ),
                child: const Text('Apply split to future receipts'),
              ),
          ],
        ]),
        Panel([
          Text(
            MaterialLocalizations.of(c).formatMonthYear(date),
            style: Theme.of(c).textTheme.titleMedium,
          ),
          Figure(
            'Daily projection · ${dateLabel(c, date)}',
            php(school.expected(date)),
          ),
          Figure(
            'Received for this date',
            php(school.allocations[schoolDay(date)]?.received ?? 0),
          ),
          const Divider(),
          Figure('Monthly projection', php(expected)),
          Figure('Received this month', php(received)),
          const Text('By allowance date'),
        ]),
      ],
    );
  }
}
