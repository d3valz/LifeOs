import 'theme.dart';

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
          bottomNavigationBar: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            child: ColoredBox(
              color: InkTone.card,
              child: SafeArea(
                top: false,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AnimatedAlign(
                        alignment: Alignment(
                          -1 + 2 * shell.currentIndex / 3,
                          0,
                        ),
                        duration: motion(context),
                        curve: Curves.easeOutCubic,
                        child: FractionallySizedBox(
                          widthFactor: .25,
                          heightFactor: 1,
                          child: Container(
                            margin: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: scheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    ),
                    NavigationBar(
                      animationDuration: motion(context),
                      selectedIndex: shell.currentIndex,
                      onDestinationSelected: (index) => shell.goBranch(index),
                      destinations: [
                        for (final page in Dashboard.values)
                          NavigationDestination(
                            icon: Icon(page.icon),
                            selectedIcon: Icon(page.icon, color: InkTone.teal),
                            label: page.label,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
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
