import 'planned_page.dart';
import '../../app/components.dart';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'accounts.dart';
import 'allowance_page.dart';
import 'savings_page.dart';
import 'chart.dart';
import 'editor.dart';
import 'history.dart';
import 'models.dart';
import 'shared.dart';

class HomeFinance extends StatelessWidget {
  const HomeFinance({super.key});
  @override
  Widget build(BuildContext context) => FinanceView(
    (f) => Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Panel([
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => context.go('/tracker'),
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: const Text('Finances'),
                ),
              ),
            ),
            VisibilityButton(f),
          ],
        ),
        BalancePair(
          'Available',
          f.money(f.available),
          'Pending',
          f.money(f.pending),
          InkTone.teal,
          InkTone.gold,
        ),
        if (f.reserved > 0) Figure('Spendable', f.money(f.spendable)),

        Text(
          '${f.active.length} accounts · ${f.outstanding.length} outstanding',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ]),
    ),
  );
}

const _colors = InkTone.accents;

class FinancePage extends StatelessWidget {
  const FinancePage({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: FinanceView((f) {
        final active = f.active;
        final archived = f.accounts.values.where((a) => a.archived);
        final outstanding = f.outstanding;
        Widget action(String label, IconData icon, Kind? kind) {
          final color = switch (kind) {
            Kind.income => InkTone.sage,
            Kind.expense => InkTone.coral,
            Kind.transfer => InkTone.blue,
            _ => InkTone.gold,
          };
          return Material(
            color: Color.alphaBlend(color.withValues(alpha: .09), InkTone.card),
            shape: shape.copyWith(
              side: BorderSide(color: color.withValues(alpha: .45)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => editFinance(context, f, kind: kind),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    BadgeIcon(icon, color),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(label, style: theme.textTheme.titleMedium),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Brand(),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Finances',
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                VisibilityButton(f),
              ],
            ),
            const SizedBox(height: 12),
            Panel([
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Available balance',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: InkTone.muted,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 32,
                    color: InkTone.teal,
                  ),
                ],
              ),
              Text(
                f.money(f.available),
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: InkTone.teal,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (!f.hidden && f.available > 0) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Row(
                    children: [
                      for (final a in active)
                        if (f.balances[a.id]! > 0)
                          Expanded(
                            flex: f.balances[a.id]!,
                            child: Container(
                              height: 10,
                              color: _colors[(a.id - 1) % _colors.length],
                            ),
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                for (final a in active)
                  if (f.balances[a.id]! > 0)
                    Row(
                      children: [
                        Icon(
                          Icons.circle,
                          size: 10,
                          color: _colors[(a.id - 1) % _colors.length],
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(a.name)),
                        Text(
                          '${(100 * f.balances[a.id]! / f.available).toStringAsFixed(1)}%',
                        ),
                      ],
                    ),
              ],
              const Divider(),
              if (f.reserved > 0) ...[
                Figure('Reserved savings', f.money(f.reserved)),
                Figure('Spendable', f.money(f.spendable)),
              ],
              BalancePair(
                'Pending money',
                f.money(f.pending),
                'Projected balance',
                f.money(f.projected),
                InkTone.gold,
                InkTone.blue,
              ),
              TextButton.icon(
                onPressed: () => openPage(context, const BalanceChart()),
                icon: const Icon(Icons.show_chart),
                label: const Text('Balance history'),
              ),
            ]),
            LayoutBuilder(
              builder: (c, b) {
                final width =
                    b.maxWidth >=
                        MediaQuery.textScalerOf(c).scale(16) * 10 + 144
                    ? (b.maxWidth - 10) / 2
                    : b.maxWidth;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final a in [
                      action('Income', Icons.south_west, Kind.income),
                      action('Expense', Icons.north_east, Kind.expense),
                      action('Transfer', Icons.swap_horiz, Kind.transfer),
                      action('Pending', Icons.schedule, null),
                    ])
                      SizedBox(width: width, child: a),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const BadgeIcon(
                      Icons.school_outlined,
                      InkTone.peach,
                    ),
                    title: const Text('Allowance'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openPage(context, const AllowancePage()),
                  ),
                  ListTile(
                    leading: const BadgeIcon(
                      Icons.savings_outlined,
                      InkTone.sage,
                    ),
                    title: const Text('Savings'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openPage(context, const SavingsPage()),
                  ),
                ],
              ),
            ),
            Card(
              child: ListTile(
                leading: const BadgeIcon(
                  Icons.shopping_bag_outlined,
                  InkTone.gold,
                ),
                title: const Text('Planned spending'),
                subtitle: const Text('To buy / pay'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openPage(context, const PlannedPage()),
              ),
            ),
            const AllowancePrompt(),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text('My accounts', style: theme.textTheme.titleLarge),
                ),
                IconButton.filled(
                  tooltip: 'Add account',
                  onPressed: () => editFinance(context, f, manageAccount: true),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (active.isEmpty)
              const Text('Add or restore an account to record transactions.'),
            for (final a in active) AccountTile(f, a),
            if (archived.isNotEmpty)
              ExpansionTile(
                title: const Text('Archived accounts'),
                children: [for (final a in archived) AccountTile(f, a)],
              ),
            const Divider(),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pending money',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                if (f.dues.isNotEmpty)
                  TextButton(
                    onPressed: () => openPage(context, const AllPending()),
                    child: const Text('All entries'),
                  ),
              ],
            ),
            if (outstanding.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Icon(Icons.schedule, color: InkTone.gold, size: 36),
                      SizedBox(height: 8),
                      Text('No outstanding payments.'),
                    ],
                  ),
                ),
              ),
            for (final item in outstanding) PendingTile(f, item),
            const Divider(),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Recent activity',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: () => openPage(context, const History()),
                  child: const Text('View all'),
                ),
              ],
            ),
            if (f.recent.isEmpty) const Text('No transactions recorded.'),
            for (final entry in f.recent) EntryTile(f, entry),
          ],
        );
      }),
    );
  }
}
