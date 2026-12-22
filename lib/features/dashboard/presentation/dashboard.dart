import 'package:material_ui/material_ui.dart';

enum Dashboard {
  home('/', 'Home', Icons.home_outlined),
  planner('/planner', 'Planner', Icons.calendar_month_outlined),
  tracker('/tracker', 'Tracker', Icons.bar_chart_rounded),
  vault('/vault', 'Vault', Icons.inventory_2_outlined);

  const Dashboard(this.path, this.label, this.icon);
  final String path, label;
  final IconData icon;
}
