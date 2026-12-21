import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clock.dart';
import '../../core/db/life_database.dart';
import 'models.dart';
import 'repository.dart';

// A separate signal avoids invalidating a provider that depends on this repository.
final _revision = Provider((ref) => Object());

final financeRepositoryProvider = Provider<FinanceRepository>(
  (ref) => FinanceRepository(
    ref.watch(databaseProvider),
    ref.watch(clockProvider),
    changed: () {
      if (ref.mounted) ref.invalidate(_revision);
    },
  ),
);
final financeProvider = FutureProvider<Finance>((ref) {
  ref.watch(_revision);
  return ref.watch(financeRepositoryProvider).load();
});

const accountIcons = <IconData>[
  Icons.phone_android,
  Icons.account_balance,
  Icons.payments_outlined,
  Icons.account_balance_wallet_outlined,
  Icons.credit_card,
  Icons.savings_outlined,
  Icons.business_center_outlined,
  Icons.school_outlined,
];
const iconNames = [
  'Mobile',
  'Bank',
  'Cash',
  'Wallet',
  'Card',
  'Coin bank',
  'Work',
  'School',
];

class FinanceView extends ConsumerWidget {
  const FinanceView(this.builder, {super.key});
  final Widget Function(Finance) builder;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(financeProvider)
      .when(
        data: builder,
        skipLoadingOnReload: true,
        loading: () => const Center(child: LinearProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(financeProvider),
            child: const Text('Finance unavailable. Retry'),
          ),
        ),
      );
}

class VisibilityButton extends ConsumerWidget {
  const VisibilityButton(this.data, {super.key});
  final Finance data;
  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
    tooltip: data.hidden ? 'Show amounts' : 'Hide amounts',
    icon: Icon(
      data.hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
    ),
    onPressed: () => perform(
      context,
      () => ref.read(financeRepositoryProvider).hide(!data.hidden),
    ),
  );
}

Future<void> perform(
  BuildContext context,
  Future<void> Function() operation,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await operation();
  } catch (error) {
    if (messenger.mounted) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error is FinanceError
                ? error.message
                : 'Could not save changes. Try again.',
          ),
        ),
      );
    }
  }
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

void openPage(BuildContext context, Widget page) {
  Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute<void>(builder: (_) => page));
}

String dateLabel(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatCompactDate(date);
String isoDay(DateTime d) => d.toIso8601String().substring(0, 10);
String stamp(BuildContext context, DateTime d) =>
    '${dateLabel(context, d)} · ${TimeOfDay.fromDateTime(d).format(context)}';

class Figure extends StatelessWidget {
  const Figure(this.label, this.value, {super.key, this.large = false});
  final String label, value;
  final bool large;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Wrap(
      spacing: 12,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: large
              ? Theme.of(context).textTheme.headlineMedium
              : Theme.of(context).textTheme.titleMedium,
        ),
      ],
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.surface,
    margin: const EdgeInsets.only(bottom: 12),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}
