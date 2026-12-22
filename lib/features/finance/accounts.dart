import '../../app/components.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'editor.dart';
import 'history.dart';
import 'models.dart';
import 'shared.dart';

class AccountTile extends StatelessWidget {
  const AccountTile(this.f, this.account, {super.key});
  final Finance f;
  final Account account;
  @override
  Widget build(BuildContext context) => ListTile(
    tileColor: InkTone.card,
    leading: BadgeIcon(
      accountIcons[account.icon],
      InkTone.accents[account.id % InkTone.accents.length],
    ),
    title: Text(account.name),
    subtitle: Text(
      account.archived ? 'Archived' : f.money(f.balances[account.id]!),
    ),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => openPage(context, _AccountPage(account.id)),
  );
}

class _AccountPage extends ConsumerWidget {
  const _AccountPage(this.id);
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Account')),
    body: SafeArea(
      child: FinanceView((f) {
        final account = f.accounts[id]!;
        final repo = ref.read(financeRepositoryProvider);
        final index = f.active.indexWhere((a) => a.id == id);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Panel([
              Icon(
                accountIcons[account.icon],
                color: Theme.of(context).colorScheme.primary,
              ),
              Text(account.name, style: Theme.of(context).textTheme.titleLarge),
              Figure('Available', f.money(f.balances[id]!), large: true),
              if (f.school.inAccount(id) > 0) ...[
                Figure('Reserved', f.money(f.school.inAccount(id))),
                Figure('Spendable', f.money(f.free(id))),
              ],
              VisibilityButton(f),
            ]),
            if (!account.archived) ...[
              FilledButton(
                onPressed: () => editFinance(
                  context,
                  f,
                  kind: Kind.adjustment,
                  account: account,
                ),
                child: const Text('Adjust balance'),
              ),
              TextButton(
                onPressed: () => editFinance(
                  context,
                  f,
                  manageAccount: true,
                  account: account,
                ),
                child: const Text('Edit account'),
              ),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  if (index > 0)
                    TextButton.icon(
                      onPressed: () => perform(
                        context,
                        () => repo.move(operationKey(), id, -1),
                      ),
                      icon: const Icon(Icons.arrow_upward),
                      label: const Text('Move up'),
                    ),
                  if (index < f.active.length - 1)
                    TextButton.icon(
                      onPressed: () => perform(
                        context,
                        () => repo.move(operationKey(), id, 1),
                      ),
                      icon: const Icon(Icons.arrow_downward),
                      label: const Text('Move down'),
                    ),
                ],
              ),
            ],
            TextButton(
              onPressed: () => openPage(context, History(account: id)),
              child: const Text('Account history'),
            ),
            if (account.archived)
              TextButton(
                onPressed: () => perform(
                  context,
                  () => repo.archive(operationKey(), id, false),
                ),
                child: const Text('Restore account'),
              )
            else if (f.balances[id] == 0)
              TextButton(
                onPressed: () async {
                  if (await confirm(
                        context,
                        'Archive account?',
                        'This account will keep its history. You can restore it later.',
                        'Archive',
                      ) &&
                      context.mounted) {
                    await perform(
                      context,
                      () => repo.archive(operationKey(), id, true),
                    );
                  }
                },
                child: const Text('Archive account'),
              )
            else if (!f.hidden)
              const Text('Only zero-balance accounts can be archived.'),
          ],
        );
      }),
    ),
  );
}

class PendingTile extends StatelessWidget {
  const PendingTile(this.f, this.due, {super.key});
  final Finance f;
  final Due due;
  @override
  Widget build(BuildContext context) => Panel([
    Text(due.title, style: Theme.of(context).textTheme.titleMedium),
    Text(due.status),
    if (due.description.isNotEmpty) Text(due.description),
    if (due.payer.isNotEmpty) Text('From ${due.payer}'),
    if (due.day != null)
      Text('Expected ${dateLabel(context, DateTime.parse(due.day!))}'),
    Figure('Outstanding', f.money(due.remaining)),
    Wrap(
      spacing: 8,
      children: [
        if (due.remaining > 0)
          FilledButton(
            onPressed: () =>
                editFinance(context, f, kind: Kind.receipt, due: due),
            child: const Text('Receive'),
          ),
        TextButton(
          onPressed: () => openPage(context, _DuePage(due.id)),
          child: const Text('Details'),
        ),
      ],
    ),
  ]);
}

class AllPending extends StatelessWidget {
  const AllPending({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('All pending entries')),
    body: SafeArea(
      child: FinanceView(
        (f) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            VisibilityButton(f),
            for (final item in f.dues.values) PendingTile(f, item),
          ],
        ),
      ),
    ),
  );
}

class _DuePage extends ConsumerWidget {
  const _DuePage(this.id);
  final int id;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Payment details')),
    body: SafeArea(
      child: FinanceView((f) {
        final due = f.dues[id]!;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Panel([
              Text(due.title, style: Theme.of(context).textTheme.titleLarge),
              Text(due.status),
              if (due.payer.isNotEmpty) Text(due.payer),
              if (due.description.isNotEmpty) Text(due.description),
              if (due.day != null)
                Text(
                  'Expected ${dateLabel(context, DateTime.parse(due.day!))}',
                ),
              Figure('Expected', f.money(due.expected)),
              Figure('Received', f.money(due.paid)),
              Figure(
                due.cancelled ? 'Cancelled' : 'Outstanding',
                f.money(due.expected - due.paid),
              ),
              VisibilityButton(f),
            ]),
            if (!due.cancelled && !f.hidden) ...[
              if (due.remaining > 0)
                FilledButton(
                  onPressed: () =>
                      editFinance(context, f, kind: Kind.receipt, due: due),
                  child: const Text('Receive'),
                ),
              TextButton(
                onPressed: () => editFinance(context, f, due: due),
                child: const Text('Edit pending money'),
              ),
              if (due.remaining > 0)
                TextButton(
                  onPressed: () async {
                    if (await confirm(
                          context,
                          'Cancel remaining amount?',
                          'Money already received stays in the account. The remainder will leave your projected total.',
                          'Cancel remainder',
                        ) &&
                        context.mounted) {
                      await perform(
                        context,
                        () => ref
                            .read(financeRepositoryProvider)
                            .cancel(operationKey(), id),
                      );
                    }
                  },
                  child: const Text('Cancel remainder'),
                ),
            ],
            Text(
              'Linked transactions',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final entry in f.entries.reversed.where(
              (e) => e.receivable == id,
            ))
              EntryTile(f, entry),
          ],
        );
      }),
    ),
  );
}
