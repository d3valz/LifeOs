import '../../app/theme.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'shared.dart';
import 'editor.dart';

String route(Finance f, Entry e) => [
  if (e.debit != null) f.accounts[e.debit]!.name,
  if (e.credit != null) f.accounts[e.credit]!.name,
].join(' → ');

class EntryTile extends StatelessWidget {
  const EntryTile(this.f, this.entry, {super.key});
  final Finance f;
  final Entry entry;
  @override
  Widget build(BuildContext context) {
    final e = entry;
    final reversed = f.reversed.contains(e.id);
    final color = e.net == 0 || reversed || f.hidden
        ? null
        : e.net > 0
        ? InkTone.sage
        : InkTone.coral;
    final sign = f.hidden || e.net == 0
        ? ''
        : e.net > 0
        ? '+'
        : '−';
    return ListTile(
      tileColor: InkTone.card,
      leading: Icon(
        e.net == 0
            ? Icons.swap_horiz
            : e.net > 0
            ? Icons.south_west
            : Icons.north_east,
        color: e.net == 0 ? InkTone.blue : color,
      ),
      onTap: () => openPage(context, Details(e.id)),
      title: Text(e.title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${e.kind.label} · ${route(f, e)}${reversed ? ' · Reversed' : ''}',
          ),
          Text(
            '$sign${f.money(e.amount)}',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              decoration: reversed ? TextDecoration.lineThrough : null,
            ),
          ),
        ],
      ),
      trailing: const Icon(Icons.chevron_right),
    );
  }
}

class History extends StatefulWidget {
  const History({super.key, this.account});
  final int? account;
  @override
  State<History> createState() => _HistoryState();
}

class _HistoryState extends State<History> {
  late int? account = widget.account;
  Kind? kind;
  DateTimeRange? range;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Transactions')),
    body: SafeArea(
      child: FinanceView((f) {
        final entries = f.history(
          account: account,
          kind: kind,
          from: range == null ? null : isoDay(range!.start),
          to: range == null ? null : isoDay(range!.end),
        );
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: entries.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButton<int>(
                    value: account,
                    hint: const Text('All accounts'),
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem<int>(child: Text('All accounts')),
                      for (final a in f.accounts.values)
                        DropdownMenuItem(
                          value: a.id,
                          child: Text(a.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() => account = v),
                  ),
                  DropdownButton<Kind>(
                    value: kind,
                    hint: const Text('All types'),
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem<Kind>(child: Text('All types')),
                      for (final k in Kind.values)
                        DropdownMenuItem(value: k, child: Text(k.label)),
                    ],
                    onChanged: (v) => setState(() => kind = v),
                  ),
                  Wrap(
                    children: [
                      TextButton.icon(
                        onPressed: () async {
                          final dates = await showDateRangePicker(
                            context: context,
                            firstDate: DateTime(1),
                            lastDate: DateTime(9999, 12, 31),
                            initialDateRange: range,
                          );
                          if (mounted && dates != null) {
                            setState(() => range = dates);
                          }
                        },
                        icon: const Icon(Icons.date_range),
                        label: Text(
                          range == null
                              ? 'Date range'
                              : '${dateLabel(context, range!.start)} – ${dateLabel(context, range!.end)}',
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          account = null;
                          kind = null;
                          range = null;
                        }),
                        child: const Text('Reset filters'),
                      ),
                      VisibilityButton(f),
                    ],
                  ),
                  if (entries.isEmpty) const Text('No matching transactions.'),
                ],
              );
            }
            final entry = entries[index - 1];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (index == 1 || entry.day != entries[index - 2].day)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      MaterialLocalizations.of(context)
                          .formatFullDate(DateTime.parse(entry.day)),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                EntryTile(f, entry),
              ],
            );
          },
        );
      }),
    ),
  );
}

class Details extends ConsumerWidget {
  const Details(this.id, {super.key});
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: Text('Transaction #$id')),
    body: SafeArea(
      child: FinanceView((f) {
        final e = f.entries.firstWhere((item) => item.id == id);
        final reversed = f.reversed.contains(id);
        final frozen = f.accounts.values.any(
          (a) => a.archived && e.involves(a.id),
        );
        final due = f.dues[e.receivable];
        final local = e.effective.add(Duration(minutes: e.offset));
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Panel([
              Text(e.title, style: Theme.of(context).textTheme.titleLarge),
              Figure(e.kind.label, f.money(e.amount), large: true),
              Text(route(f, e)),
              if (f.school.links[e.id] case final link?)
                Text('School allowance · ${link.day}'),
              if (e.notes.isNotEmpty) Text(e.notes),
              if (e.prior != null) ...[
                Figure('Before', f.money(e.prior!)),
                Figure('Target', f.money(e.target!)),
                Figure('Change', f.money(e.net)),
              ],
              if (due != null)
                Text('Pending entry #${due.id} · ${due.title} · ${due.status}'),
              const Divider(),
              Text('Effective ${stamp(context, local)}'),
              Text('Recorded ${stamp(context, e.recorded.toLocal())}'),
              if (e.reversalOf != null) Text('Reverses #${e.reversalOf}'),
              if (e.replacementOf != null) Text('Corrects #${e.replacementOf}'),
              if (reversed)
                for (final x in f.entries.where(
                  (x) => x.reversalOf == id || x.replacementOf == id,
                ))
                  TextButton(
                    onPressed: () => openPage(context, Details(x.id)),
                    child: Text(
                      '${x.reversalOf != null ? 'Reversed by' : 'Replaced by'} #${x.id}',
                    ),
                  ),
              VisibilityButton(f),
            ]),
            if (!reversed && e.reversalOf == null) ...[
              if (frozen)
                const Text('Restore archived accounts before making changes.')
              else if (!f.hidden) ...[
                if (due?.cancelled != true)
                  FilledButton(
                    onPressed: () => editFinance(
                      context,
                      f,
                      kind: e.kind,
                      due: due,
                      original: e,
                    ),
                    child: const Text('Correct transaction'),
                  ),
                TextButton(
                  onPressed: () async {
                    if (!await confirm(
                          context,
                          'Reverse transaction?',
                          'This offsets the entry and recalculates any linked payment. The original will remain in history.',
                          'Reverse',
                        ) ||
                        !context.mounted) {
                      return;
                    }
                    await perform(
                      context,
                      () => ref
                          .read(financeRepositoryProvider)
                          .correct(operationKey(), id),
                    );
                  },
                  child: const Text('Reverse transaction'),
                ),
              ],
            ],
          ],
        );
      }),
    ),
  );
}
