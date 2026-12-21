import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/home/home.dart';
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
                      : DashboardPage(page),
                ),
              ],
            ),
        ],
      ),
      GoRoute(
        path: '/settings',
        builder: (_, _) => Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: const [
                EmptyPanel(
                  icon: Icons.tune,
                  title: 'Preferences',
                  message: 'No settings are available yet.',
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
