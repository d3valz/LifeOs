import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

enum Dashboard {
  home(
    '/',
    'Home',
    Icons.home_outlined,
    'Today',
    'No tasks assigned for today.',
  ),
  planner(
    '/planner',
    'Planner',
    Icons.calendar_month_outlined,
    'Agenda',
    'No tasks or events scheduled.',
  ),
  tracker(
    '/tracker',
    'Tracker',
    Icons.account_balance_wallet_outlined,
    'Finances',
    'No accounts or transactions yet.',
  ),
  vault(
    '/vault',
    'Vault',
    Icons.inventory_2_outlined,
    'Life Archive',
    'No completed activities yet.',
  );

  const Dashboard(this.path, this.label, this.icon, this.heading, this.message);
  final String path, label, heading, message;
  final IconData icon;
}

class DashboardPage extends StatelessWidget {
  const DashboardPage(this.dashboard, {super.key});
  final Dashboard dashboard;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    dashboard.label,
                    style: theme.textTheme.headlineLarge,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Settings',
                onPressed: () => context.push('/settings'),
                icon: const Icon(Icons.settings_outlined),
              ),
            ],
          ),
          const SizedBox(height: 16),
          EmptyPanel(
            icon: dashboard.icon,
            title: dashboard.heading,
            message: dashboard.message,
          ),
        ],
      ),
    );
  }
}

class EmptyPanel extends StatelessWidget {
  const EmptyPanel({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });
  final IconData icon;
  final String title, message;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: colors.primary, size: 32),
          const SizedBox(height: 16),
          Text(title, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            message,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
