import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/components.dart';
import 'models.dart';
import 'shared.dart';
import 'school_forms.dart';
import 'history.dart';
import 'repository.dart';

final plansProvider = FutureProvider.autoDispose((ref) {
  ref.watch(financeProvider.select((state) => state.value));
  return ref.watch(financeRepositoryProvider).plans();
});

class PlannedPage extends ConsumerWidget {
  const PlannedPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Planned spending')),
    body: SafeArea(
      child: FinanceView(
        (f) => Consumer(
          builder: (context, ref, _) {
            final repo = ref.read(financeRepositoryProvider);
            return ref
                .watch(plansProvider)
                .when(
                  skipLoadingOnReload: true,
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => TextButton(
                    onPressed: () => ref.invalidate(plansProvider),
                    child: const Text('Retry'),
                  ),
                  data: (plans) {
                    final projection = Forecast(plans, f);
                    final fraction = projection.fraction;
                    final open = plans.where((p) => p.outstanding).toList(),
                        past = plans.where((p) => !p.outstanding).toList();
                    final paidIds = past
                        .map((p) => p.entry)
                        .whereType<int>()
                        .toSet();
                    final payments = <int, Entry>{
                      if (paidIds.isNotEmpty)
                        for (final e in f.entries)
                          if (paidIds.contains(e.id)) e.id: e,
                    };
                    Widget tile(Plan p) {
                      final entry = payments[p.entry];
                      return Card(
                        child: ListTile(
                          leading: p.outstanding
                              ? Checkbox(
                                  value: p.selected,
                                  onChanged: f.hidden
                                      ? null
                                      : (v) => perform(
                                          context,
                                          () => repo.selectPlan(
                                            operationKey(),
                                            p,
                                            v!,
                                          ),
                                        ),
                                )
                              : Icon(
                                  entry == null
                                      ? Icons.cancel_outlined
                                      : Icons.check_circle_outline,
                                  color: entry == null
                                      ? InkTone.muted
                                      : InkTone.sage,
                                ),
                          title: Text(p.title),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${p.status} · ${f.money(entry?.amount ?? p.price)}',
                                style: TextStyle(
                                  color: p.outstanding
                                      ? InkTone.gold
                                      : InkTone.muted,
                                ),
                              ),
                              if (p.due != null) Text(p.due!),
                              if (p.description.isNotEmpty) Text(p.description),
                              if (entry != null)
                                Text('Expected ${f.money(p.price)}'),
                              if (p.preferred != null && entry == null)
                                Text(f.accounts[p.preferred]!.name),
                            ],
                          ),
                          onTap: f.hidden
                              ? null
                              : entry != null
                              ? () => openPage(context, Details(entry.id))
                              : () => editPlan(context, f, p),
                          trailing: entry != null
                              ? const Icon(Icons.chevron_right)
                              : PopupMenuButton<String>(
                                  enabled: !f.hidden,
                                  onSelected: (v) async {
                                    if (v == 'Pay') {
                                      payPlan(context, f, p);
                                    } else if (v == 'Edit') {
                                      editPlan(context, f, p);
                                    } else if (await confirmRemoval(
                                          context,
                                          p.title,
                                        ) &&
                                        context.mounted) {
                                      await perform(
                                        context,
                                        () =>
                                            repo.deletePlan(operationKey(), p),
                                      );
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    for (final v in [
                                      if (p.outstanding) 'Pay',
                                      'Edit',
                                      'Delete',
                                    ])
                                      PopupMenuItem(
                                        value: v,
                                        child: Text(
                                          v == 'Pay' ? 'Mark paid' : v,
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                      );
                    }

                    final head = <Widget>[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'To buy / pay',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          VisibilityButton(f),
                          if (!f.hidden)
                            Plus(
                              'Add planned expense',
                              () => editPlan(context, f),
                            ),
                        ],
                      ),
                      Panel([
                        Figure('Owned', f.money(f.available)),
                        Figure('Reserved savings', f.money(f.reserved)),
                        Figure('Spendable', f.money(f.spendable)),
                      ]),
                      Panel([
                        const Text(
                          'Projected spendable after selected purchases',
                        ),
                        Text(
                          f.money(projection.projectedFree),
                          style: heading.copyWith(
                            fontSize: 26,
                            color: InkTone.gold,
                          ),
                        ),
                        const Divider(),
                        Figure('All outstanding', f.money(projection.total)),
                        Figure(
                          'Selected planned cost',
                          f.money(projection.selected),
                        ),
                        Figure(
                          'Projected owned',
                          f.money(projection.projectedOwned),
                        ),
                        if (!f.hidden) ...[
                          if (fraction == null)
                            const Text('No spendable balance')
                          else ...[
                            Text(
                              '${(fraction * 100).toStringAsFixed(2)}% allocated',
                            ),
                            LinearProgressIndicator(
                              value: fraction.clamp(0, 1),
                              color: InkTone.gold,
                              minHeight: 8,
                            ),
                          ],
                          if (projection.projectedFree < 0)
                            const Text(
                              'Insufficient spendable funds',
                              style: TextStyle(color: InkTone.coral),
                            ),
                        ],
                      ]),
                      Text(
                        '${open.where((p) => p.selected).length} of ${open.length} selected',
                      ),
                      if (open.isEmpty) const Text('No outstanding purchases.'),
                    ];
                    return ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: head.length + plans.length + 1,
                      itemBuilder: (_, i) {
                        if (i < head.length) {
                          return head[i];
                        }
                        final index = i - head.length;
                        if (index < open.length) {
                          return tile(open[index]);
                        }
                        if (index == open.length) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'Payment history and cancellations',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          );
                        }
                        return tile(past[index - open.length - 1]);
                      },
                    );
                  },
                );
          },
        ),
      ),
    ),
  );
}
