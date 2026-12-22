import 'features/home/state.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/router.dart';
import 'features/settings/preferences.dart';
import 'app/theme.dart';
import 'core/db/life_database.dart';

void main() => runApp(const ProviderScope(child: LifeApp()));

class LifeApp extends ConsumerWidget {
  const LifeApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keep background work active without rebuilding the router on each update.
    ref.listen(rolloverProvider, (_, _) {});
    ref.listen(syncProvider, (_, _) {});
    return MaterialApp.router(
      title: 'LifeOS',
      debugShowCheckedModeBanner: false,
      theme: lifeTheme,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => ref
          .watch(storageReadyProvider)
          .when(
            data: (_) => child!,
            loading: () => const Scaffold(
              body: Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Opening local storage',
                ),
              ),
            ),
            error: (_, _) => Scaffold(
              body: SafeArea(
                child: Center(
                  child: FilledButton(
                    onPressed: () => ref.invalidate(databaseProvider),
                    child: const Text('Local storage unavailable. Retry'),
                  ),
                ),
              ),
            ),
          ),
    );
  }
}
