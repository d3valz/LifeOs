import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clock.dart';
import 'models.dart';
import 'shared.dart';

/// A sheet owns one operation key for all retries and taps.
Future<void> editFinance(
  BuildContext context,
  Finance data, {
  Kind? kind,
  Account? account,
  Due? due,
  Entry? original,
  bool manageAccount = false,
}) async {
  if (data.hidden) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Show amounts first to review financial changes.'),
      ),
    );
    return;
  }
  if (!manageAccount &&
      kind != null &&
      data.active.length < (kind == Kind.transfer ? 2 : 1)) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          kind == Kind.transfer
              ? 'Transfers need two active accounts.'
              : 'Add or restore an account first.',
        ),
      ),
    );
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _Editor(data, kind, account, due, original, manageAccount),
  );
}

class _Editor extends ConsumerStatefulWidget {
  const _Editor(
    this.data,
    this.kind,
    this.account,
    this.due,
    this.original,
    this.manageAccount,
  );
  final Finance data;
  final Account? account;
  final Due? due;
  final Entry? original;
  final Kind? kind;
  final bool manageAccount;
  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  final key = operationKey();
  final title = TextEditingController(),
      amount = TextEditingController(),
      notes = TextEditingController(),
      payer = TextEditingController();
  int? debit, credit;
  int icon = 3;
  DateTime? date;
  bool busy = false;
  String? error;
  Kind? get kind => widget.kind;
  bool get pending => kind == null && !widget.manageAccount;
  bool get receipt => kind == Kind.receipt;
  bool get adjustment => kind == Kind.adjustment;
  Finance get data => widget.data;
  Due? get due => widget.due;
  Entry? get old => widget.original;
  bool get canSetDate => kind != null && !adjustment && kind != Kind.opening;
  String get heading {
    if (widget.manageAccount) {
      return widget.account == null ? 'Add account' : 'Edit account';
    }
    if (pending) {
      return due == null ? 'Add pending money' : 'Edit pending money';
    }
    if (old != null) return 'Correct ${kind!.label.toLowerCase()}';
    if (receipt) return 'Receive payment';
    return kind!.label;
  }

  @override
  void initState() {
    super.initState();
    final account = widget.account;
    icon = account?.icon ?? 3;
    title.text =
        old?.title ??
        (widget.manageAccount
            ? account?.name ?? ''
            : due?.title ?? (adjustment ? 'Balance adjustment' : ''));
    notes.text = old?.notes ?? (pending ? due?.description ?? '' : '');
    payer.text = due?.payer ?? '';
    debit = old?.debit;
    credit = old?.credit;
    if (adjustment) {
      credit = account?.id ?? old?.credit ?? old?.debit;
      debit = null;
    }
    final initial =
        old?.target ?? old?.amount ?? (pending ? due?.expected : null);
    if (initial != null) amount.text = decimal(initial);
    if (pending && due?.day != null) date = DateTime.parse(due!.day!);
    if (canSetDate) date = old?.effective.toLocal();
  }

  @override
  void dispose() {
    for (final c in [title, amount, notes, payer]) {
      c.dispose();
    }
    super.dispose();
  }

  int get limit => due!.expected - due!.paid + (old?.amount ?? 0);
  Future<void> save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final repo = ref.read(financeRepositoryProvider);
      if (widget.manageAccount) {
        final opening = widget.account != null || amount.text.trim().isEmpty
            ? 0
            : parseMoney(amount.text, zero: true);
        await repo.account(
          key,
          title.text,
          icon,
          id: widget.account?.id,
          opening: opening,
        );
      } else {
        final value = parseMoney(amount.text, zero: adjustment);
        if (pending) {
          await repo.pendingMoney(
            key,
            title.text,
            value,
            notes: notes.text,
            payer: payer.text,
            date: date,
            id: due?.id,
          );
        } else {
          if (receipt) {
            require(value <= limit, 'Payment exceeds the remaining balance.');
          }
          if (kind == Kind.expense || kind == Kind.transfer) {
            require(debit != null, 'Select a source account.');
          }
          if (kind != Kind.expense) {
            require(credit != null, 'Select a destination account.');
          }
          final post = Posting(
            kind!,
            value,
            title.text,
            debit: debit,
            credit: credit,
            notes: notes.text,
            effective: date,
            receivable: due?.id,
            expectedPaid: due?.paid,
            expectedBalance: adjustment ? data.balances[credit] : null,
          );
          if (old == null) {
            await repo.post(key, post);
          } else {
            await repo.correct(key, old!.id, replacement: post);
          }
        }
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is FinanceError
              ? e.message
              : 'Could not save. Review the details and retry.';
        });
      }
    }
  }

  Widget accountPicker(bool source) {
    final value = source ? debit : credit;
    return DropdownButtonFormField<int>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: source ? 'From account' : 'Destination account',
      ),
      items: [
        for (final a in data.active)
          DropdownMenuItem(
            value: a.id,
            child: Text(
              '${a.name} · ${data.money(source ? data.free(a.id) : data.balances[a.id]!)}${source ? ' free' : ''}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (id) => setState(() {
        if (source) {
          debit = id;
        } else {
          credit = id;
        }
      }),
    );
  }

  Future<void> chooseDate() async {
    final now = ref.read(clockProvider)();
    final day = await showDatePicker(
      context: context,
      initialDate: date ?? now,
      firstDate: DateTime(1),
      currentDate: now,
      lastDate: pending ? DateTime(9999, 12, 31) : now,
    );
    if (!mounted || day == null) return;
    if (pending) {
      setState(() => date = day);
      return;
    }
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(date ?? now),
    );
    if (!mounted || time == null) return;
    setState(
      () =>
          date = DateTime(day.year, day.month, day.day, time.hour, time.minute),
    );
  }

  List<Widget> preview() {
    if (!receipt && !adjustment) return [];
    int? entered;
    try {
      entered = parseMoney(amount.text, zero: adjustment);
    } on FinanceError {
      entered = null;
    }
    final id = credit;
    final before = data.balances[id] ?? 0;
    if (adjustment) {
      final prior = old?.prior ?? before;
      return [
        Figure('Account', data.accounts[id]!.name),
        Figure('Current balance', php(before)),
        if (old != null) Figure('Original starting balance', php(prior)),
        if (entered != null)
          Figure(
            'Balance after saving',
            php(before - (old?.net ?? 0) + entered - prior),
          ),
      ];
    }
    return [
      Text(due!.title, style: Theme.of(context).textTheme.titleLarge),
      if (due!.payer.isNotEmpty) Text(due!.payer),
      Figure('Outstanding', php(limit)),
      TextButton(
        onPressed: () => setState(() => amount.text = decimal(limit)),
        child: const Text('Full amount'),
      ),
      if (entered != null) ...[
        if (entered > limit)
          const Text('Exceeds outstanding balance')
        else
          Figure('Remaining after payment', php(limit - entered)),
        if (id != null)
          Figure(
            'Destination after payment',
            php(before + entered - (old?.credit == id ? old!.amount : 0)),
          ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final titleStyle = Theme.of(context).textTheme.titleLarge;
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
            Text(heading, style: titleStyle),
            if (old != null)
              Text(
                'The original #${old!.id} stays in history with a reversal and a replacement.',
              ),
            if (!receipt)
              TextField(
                controller: title,
                decoration: InputDecoration(
                  labelText: widget.manageAccount ? 'Account name' : 'Title',
                ),
                textCapitalization: TextCapitalization.sentences,
              ),
            if (widget.manageAccount) ...[
              const SizedBox(height: 12),
              const Text('Account icon'),
              Wrap(
                children: [
                  for (var i = 0; i < accountIcons.length; i++)
                    IconButton(
                      isSelected: icon == i,
                      tooltip: iconNames[i],
                      onPressed: () => setState(() => icon = i),
                      icon: Icon(
                        accountIcons[i],
                        color: icon == i
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                    ),
                ],
              ),
            ],
            if (kind == Kind.expense || kind == Kind.transfer)
              accountPicker(true),
            if (kind == Kind.income || kind == Kind.transfer || receipt)
              accountPicker(false),
            if (!widget.manageAccount || widget.account == null)
              TextField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  prefixText: '₱ ',
                  labelText: widget.manageAccount
                      ? 'Opening balance (optional)'
                      : adjustment
                      ? 'Target balance'
                      : pending
                      ? 'Expected amount'
                      : 'Amount',
                  hintText: '0.00',
                ),
              ),
            ...preview(),
            if (!widget.manageAccount) ...[
              if (pending)
                TextField(
                  controller: payer,
                  decoration: const InputDecoration(
                    labelText: 'Payment source (optional)',
                  ),
                ),
              TextField(
                controller: notes,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: pending
                      ? 'Description (optional)'
                      : 'Notes (optional)',
                ),
              ),
              if (canSetDate || pending)
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: chooseDate,
                      icon: const Icon(Icons.event),
                      label: Text(
                        pending
                            ? date == null
                                  ? 'Expected date (optional)'
                                  : 'Expected ${dateLabel(context, date!)}'
                            : date == null
                            ? 'Effective now'
                            : 'Effective ${stamp(context, date!)}',
                      ),
                    ),
                    if (date != null && (pending || old == null))
                      IconButton(
                        tooltip: 'Clear date',
                        onPressed: () => setState(() => date = null),
                        icon: const Icon(Icons.clear),
                      ),
                  ],
                ),
            ],
            if (error != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: busy ? null : save,
              child: Text(
                old != null
                    ? 'Save correction'
                    : receipt
                    ? 'Confirm payment'
                    : adjustment
                    ? 'Confirm adjustment'
                    : 'Save',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
