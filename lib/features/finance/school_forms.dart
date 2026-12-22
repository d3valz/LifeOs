import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'repository.dart';
import 'shared.dart';

part 'plan_forms.dart';

typedef Fields = List<Widget> Function(BuildContext, VoidCallback);

Future<void> schoolForm(
  BuildContext context,
  String heading,
  Fields fields,
  Future<void> Function(FinanceRepository, String) submit, {
  String action = 'Save',
}) {
  final key = operationKey();
  bool busy = false;
  String? error;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => Consumer(
      builder: (context, ref, _) => StatefulBuilder(
        builder: (context, refresh) {
          void update() => refresh(() {});
          Future<void> save() async {
            if (busy) return;
            refresh(() {
              busy = true;
              error = null;
            });
            try {
              await submit(ref.read(financeRepositoryProvider), key);
              if (context.mounted) Navigator.pop(context);
            } catch (e) {
              if (context.mounted) {
                refresh(() {
                  busy = false;
                  error = e is FinanceError
                      ? e.message
                      : 'Could not save. Review the details and try again.';
                });
              }
            }
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                16 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(heading, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  ...fields(context, update),
                  if (error != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: busy ? null : save,
                    child: Text(action),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}

Widget _amount(
  String value,
  ValueChanged<String> change, {
  String label = 'Amount',
}) => TextFormField(
  initialValue: value,
  onChanged: change,
  keyboardType: const TextInputType.numberWithOptions(decimal: true),
  decoration: InputDecoration(labelText: label, prefixText: '₱ '),
);

Widget _text(String label, ValueChanged<String> change, {String? initial}) =>
    TextFormField(
      initialValue: initial,
      onChanged: change,
      decoration: InputDecoration(labelText: label),
      textCapitalization: TextCapitalization.sentences,
    );

Widget _date(
  BuildContext context,
  String label,
  DateTime? value,
  ValueChanged<DateTime?> change,
) => Wrap(
  children: [
    TextButton.icon(
      onPressed: () async {
        final date = await showDatePicker(
          context: context,
          initialDate: value ?? DateTime.now(),
          firstDate: DateTime(1),
          lastDate: DateTime(9999, 12, 31),
        );
        if (context.mounted && date != null) change(date);
      },
      icon: const Icon(Icons.event),
      label: Text(
        value == null ? label : '$label · ${dateLabel(context, value)}',
      ),
    ),
    if (value != null)
      IconButton(
        tooltip: 'Clear $label',
        onPressed: () => change(null),
        icon: const Icon(Icons.close),
      ),
  ],
);

Widget _accounts(
  Finance f,
  int? id,
  ValueChanged<int?> onChanged, {
  bool receiving = false,
}) => DropdownButtonFormField<int>(
  initialValue: id,
  isExpanded: true,
  onChanged: onChanged,
  decoration: InputDecoration(
    labelText: receiving ? 'Destination account' : 'Source account',
  ),
  items: [
    for (final a in f.active)
      DropdownMenuItem(
        value: a.id,
        child: Text(
          receiving ? a.name : '${a.name} · ${f.money(f.free(a.id))} free',
          overflow: TextOverflow.ellipsis,
        ),
      ),
  ],
);

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
void setupSchool(BuildContext context, Finance f, DateTime now) {
  final rule = f.school.rule(now);
  var mask = rule.mask;
  var amount = decimal(rule.amount);
  var rate = f.school.rate?.toString() ?? '';
  DateTime? start = DateTime.tryParse(rule.start ?? ''),
      end = DateTime.tryParse(rule.end ?? '');
  schoolForm(
    context,
    'Schedule and split',
    (context, refresh) {
      final percent = int.tryParse(rate);
      return [
        const Text(
          'Choose school days. Changes apply from today. Confirmed receipts keep their original split.',
        ),
        Wrap(
          spacing: 6,
          children: [
            for (var i = 0; i < 7; i++)
              FilterChip(
                label: Text(_days[i]),
                selected: mask & (1 << i) != 0,
                onSelected: (_) {
                  mask ^= 1 << i;
                  refresh();
                },
              ),
          ],
        ),
        _amount(amount, (v) => amount = v, label: 'Expected per school day'),
        _date(context, 'Term start', start, (v) {
          start = v;
          refresh();
        }),
        _date(context, 'Term end', end, (v) {
          end = v;
          refresh();
        }),
        TextFormField(
          initialValue: rate,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Savings percentage',
            suffixText: '%',
            hintText: 'Choose 0–100',
          ),
          onChanged: (v) {
            rate = v;
            refresh();
          },
        ),
        if (percent != null && percent >= 0 && percent <= 100)
          Text('${100 - percent}% spending · $percent% savings')
        else
          const Text(
            'Choose a whole percentage. No money moves automatically.',
          ),
      ];
    },
    (r, key) => r.configureSchool(
      key,
      mask: mask,
      amount: parseMoney(amount),
      rate: int.tryParse(rate) ?? -1,
      start: start,
      end: end,
    ),
  );
}

void editException(BuildContext context, Finance f, DateTime date) {
  final prior = f.school.exceptions[schoolDay(date)];
  var reason = prior?.reason ?? 'Other';
  var note = prior?.note ?? '';
  var amount = decimal(prior?.amount ?? f.school.expected(date));
  var skip = prior?.amount == 0;
  var reset = false;
  schoolForm(
    context,
    'Date exception',
    (context, refresh) => [
      Text(MaterialLocalizations.of(context).formatFullDate(date)),
      if (prior != null)
        SwitchListTile(
          title: const Text('Restore regular schedule'),
          value: reset,
          onChanged: (v) {
            reset = v;
            refresh();
          },
        ),
      if (!reset) ...[
        DropdownButtonFormField<String>(
          initialValue: reason,
          decoration: const InputDecoration(labelText: 'Reason'),
          items: [
            for (final item in {
              'Holiday',
              'Suspension',
              'School event',
              'Other',
              reason,
            })
              DropdownMenuItem(value: item, child: Text(item)),
          ],
          onChanged: (value) => reason = value!,
        ),
        SwitchListTile(
          title: const Text('No allowance this day'),
          value: skip,
          onChanged: (v) {
            skip = v;
            refresh();
          },
        ),
        if (!skip) _amount(amount, (v) => amount = v, label: 'Expected amount'),
        _text('Note (optional)', (v) => note = v, initial: note),
      ],
    ],
    (r, key) => r.exception(
      key,
      date,
      amount: reset
          ? null
          : skip
          ? 0
          : parseMoney(amount),
      reason: reason,
      note: note,
    ),
  );
}

int? previewMoney(String input) {
  try {
    return parseMoney(input);
  } on FinanceError {
    return null;
  }
}

void confirmAllowance(BuildContext context, Finance f, DateTime day) {
  var amount = decimal(f.school.expected(day));
  int? account = f.active.where((a) => a.name == 'Cash').firstOrNull?.id, goal;
  final rate = f.school.rate!;
  bool reserve = false;
  schoolForm(
    context,
    'Confirm allowance receipt',
    (context, refresh) {
      final paid = previewMoney(amount);
      final saving = paid == null ? null : savingShare(paid, rate);
      return [
        Text(MaterialLocalizations.of(context).formatFullDate(day)),
        _amount(amount, (v) {
          amount = v;
          refresh();
        }, label: 'Actual receipt'),
        _accounts(f, account, (id) => account = id, receiving: true),

        if (paid != null && saving != null)
          Panel([
            Text('Preview · $rate% savings'),
            Figure('Planned spending', php(paid - saving)),
            Figure('Savings target', php(saving)),
          ]),
        if (rate > 0)
          SwitchListTile(
            title: const Text('Reserve savings now'),
            value: reserve,
            onChanged: (v) {
              reserve = v;
              refresh();
            },
          ),
        if (reserve)
          DropdownButtonFormField<int>(
            initialValue: goal,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Savings goal'),
            items: [
              for (final g in f.school.goals.values)
                if (f.school.inGoal(g.id) < g.target)
                  DropdownMenuItem(
                    value: g.id,
                    child: Text(g.title, overflow: TextOverflow.ellipsis),
                  ),
            ],
            onChanged: (v) => goal = v,
          ),
        if (reserve &&
            !f.school.goals.values.any((g) => f.school.inGoal(g.id) < g.target))
          const Text('Create an unfinished goal in Savings first.'),
        if (paid != null)
          Text(
            'Record ${php(paid)} income${reserve && saving != null ? " and reserve ${php(saving)}" : ""}.',
          ),
      ];
    },
    (r, key) {
      require(account != null, 'Choose an account.');
      require(!reserve || goal != null, 'Choose a savings goal.');
      return r.receiveAllowance(
        key,
        day,
        parseMoney(amount),
        account!,
        previewRate: rate,
        goal: reserve ? goal : null,
      );
    },
    action: 'Confirm receipt',
  );
}

void recordSpending(BuildContext context, Finance f, Allocation a) {
  String title = '', amount = '';
  schoolForm(
    context,
    'Allowance expense',
    (_, _) => [
      Text(
        '${f.accounts[a.receipt.account]!.name} · ${php(a.unallocated)} unallocated',
      ),
      const Text(
        'This records a new expense. Do not enter an expense already in your ledger.',
      ),
      _text('Title', (v) => title = v),
      _amount(amount, (v) => amount = v),
    ],
    (r, key) => r.spendAllowance(key, a.receipt.day, parseMoney(amount), title),
    action: 'Confirm expense',
  );
}

void newGoal(BuildContext context) {
  String icon = '', description = '';
  String title = '', amount = '';
  DateTime? deadline;
  schoolForm(
    context,
    'New savings goal',
    (context, refresh) => [
      _text('Goal name', (v) => title = v),
      _text('Description (optional)', (v) => description = v),
      _text('Icon (emoji)', (v) => icon = v),
      _amount(amount, (v) => amount = v, label: 'Target amount'),
      _date(context, 'Deadline (optional)', deadline, (v) {
        deadline = v;
        refresh();
      }),
    ],
    (r, key) => r.createGoal(
      key,
      title,
      parseMoney(amount),
      description: description,
      icon: icon,
      deadline: deadline,
    ),
    action: 'Create goal',
  );
}

void contribute(BuildContext context, Finance f, Goal goal, {String? receipt}) {
  int? account;
  String amount = '';
  bool fresh = false;
  final choices = f.school.allocations.values.where((a) => a.unallocated > 0);
  final remaining = goal.target - f.school.inGoal(goal.id);
  schoolForm(
    context,
    'Add savings · ${goal.title}',
    (context, refresh) {
      final linked = f.school.allocations[receipt];
      return [
        Figure('Left to target', php(remaining)),
        DropdownButtonFormField<String>(
          initialValue: fresh ? 'new' : receipt ?? '',
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Funding'),
          items: [
            const DropdownMenuItem(
              value: '',
              child: Text('Existing account funds'),
            ),
            const DropdownMenuItem(
              value: 'new',
              child: Text('Newly received funds'),
            ),
            for (final a in choices)
              DropdownMenuItem(
                value: a.receipt.day,
                child: Text(
                  '${a.receipt.day} · ${php(a.unallocated)} allowance',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) {
            fresh = v == 'new';
            receipt = fresh || v == '' ? null : v;
            account = null;
            refresh();
          },
        ),
        if (linked == null)
          KeyedSubtree(
            key: ValueKey(fresh),
            child: _accounts(
              f,
              account,
              (id) => account = id,
              receiving: fresh,
            ),
          )
        else
          Figure(
            f.accounts[linked.receipt.account]!.name,
            php(f.free(linked.receipt.account)),
          ),
        _amount(amount, (v) {
          amount = v;
          refresh();
        }),
        Text(
          fresh
              ? 'Only for money not already in LifeOS. Records income and reserves it immediately. Use Allowance for school receipts.'
              : 'Reserves existing funds. Owned balance stays the same.',
        ),
        if (previewMoney(amount) case final int value)
          Panel([
            Figure('Owned funds', fresh ? '+${php(value)}' : 'Unchanged'),
            Figure('Goal after saving', php(f.school.inGoal(goal.id) + value)),
            Figure(
              'Goal progress',
              '${((f.school.inGoal(goal.id) + value) * 100 / goal.target).toStringAsFixed(1)}%',
            ),
            if (value > remaining) const Text('Above remaining target.'),
          ]),
      ];
    },
    (r, key) {
      final id = f.school.allocations[receipt]?.receipt.account ?? account;
      require(id != null, 'Select an account.');
      return r.contribute(
        key,
        goal.id,
        id!,
        parseMoney(amount),
        allowanceDay: receipt,
        newFunds: fresh,
      );
    },
    action: 'Confirm contribution',
  );
}

void releaseSavings(BuildContext context, Finance f, Movement m) {
  final left = f.school.left(m);
  var amount = decimal(left);
  final goal = f.school.goals[m.goal]!;
  schoolForm(
    context,
    'Release savings',
    (_, _) => [
      Text('${goal.title} · ${f.accounts[m.account]!.name}'),
      Figure('Available to release', php(left)),
      _amount(amount, (v) => amount = v),
      const Text('Released funds become spendable in this account.'),
      if (goal.reached != null)
        const Text(
          'Dropping below target revokes the achievement until the goal is funded again.',
        ),
    ],
    (r, key) => r.release(key, m.id, parseMoney(amount)),
    action: 'Confirm release',
  );
}

void editExpected(BuildContext c, Finance f, DateTime date) {
  var value = decimal(f.school.expected(date));
  schoolForm(
    c,
    'Edit expected amount',
    (_, _) => [
      _amount(value, (v) => value = v, label: 'Expected amount today'),
      const Text('Changes this date only. No income will be recorded.'),
    ],
    (r, key) => r.exception(
      key,
      date,
      amount: parseMoney(value),
      reason: 'Other',
      note: 'Daily amount override',
    ),
  );
}
