import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/finance/tracker.dart';
import '../features/planner/planner.dart';
import '../features/settings/display_name.dart';

import '../features/home/home.dart';
import '../features/vault/archive.dart';
import '../features/dashboard/presentation/dashboard.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => Scaffold(
          body: shell,
          bottomNavigationBar: NavigationBar(
            selectedIndex: shell.currentIndex,
            onDestinationSelected: (index) => shell.goBranch(index),
            destinations: [
              for (final page in Dashboard.values)
                NavigationDestination(icon: Icon(page.icon), label: page.label),
            ],
          ),
        ),
        branches: [
          for (final page in Dashboard.values)
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: page.path,
                  builder: (_, _) => page == Dashboard.home
                      ? const HomePage()
                      : page == Dashboard.planner
                      ? const PlannerPage()
                      : page == Dashboard.tracker
                      ? const FinancePage()
                      : const ArchivePage(),
                ),
              ],
            ),
        ],
      ),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsPage()),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
