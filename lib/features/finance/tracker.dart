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
        Figure('Available', f.money(f.available)),
        if (f.reserved > 0) Figure('Spendable', f.money(f.spendable)),
        Figure('Pending', f.money(f.pending)),
        Text(
          '${f.active.length} accounts · ${f.outstanding.length} outstanding',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ]),
    ),
  );
}

const _colors = [
  Color(0xfff58b43),
  Color(0xffa9cba3),
  Color(0xffeac487),
  Color(0xff9eb8d7),
  Color(0xffc8a6cd),
];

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
        final recent = f.entries.reversed.toList()
          ..sort((a, b) => b.id.compareTo(a.id));
        Widget action(String label, IconData icon, Kind? kind) =>
            OutlinedButton.icon(
              onPressed: () => editFinance(context, f, kind: kind),
              icon: Icon(icon),
              label: Text(label),
            );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Finances', style: theme.textTheme.headlineLarge),
                ),
                VisibilityButton(f),
              ],
            ),
            const SizedBox(height: 12),
            Panel([
              Text('Available balance', style: theme.textTheme.titleMedium),
              Text(
                f.money(f.available),
                style: theme.textTheme.headlineLarge?.copyWith(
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
              Figure('Pending money', f.money(f.pending)),
              Figure('Projected balance', f.money(f.projected)),
              TextButton.icon(
                onPressed: () => openPage(context, const BalanceChart()),
                icon: const Icon(Icons.show_chart),
                label: const Text('Balance history'),
              ),
            ]),
            Wrap(
              spacing: 8,
              children: [
                action('Income', Icons.south_west, Kind.income),
                action('Expense', Icons.north_east, Kind.expense),
                action('Transfer', Icons.swap_horiz, Kind.transfer),
                action('Pending', Icons.schedule, null),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: () => openPage(context, const AllowancePage()),
                  icon: const Icon(Icons.school_outlined),
                  label: const Text('Allowance'),
                ),
                TextButton.icon(
                  onPressed: () => openPage(context, const SavingsPage()),
                  icon: const Icon(Icons.savings_outlined),
                  label: const Text('Savings'),
                ),
              ],
            ),
            const SizedBox(height: 16),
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
            if (outstanding.isEmpty) const Text('No outstanding payments.'),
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
            if (recent.isEmpty) const Text('No transactions recorded.'),
            for (final entry in recent.take(5)) EntryTile(f, entry),
          ],
        );
      }),
    );
  }
}
