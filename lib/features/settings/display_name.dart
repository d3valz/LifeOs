import 'preferences.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/life_database.dart';

final displayNameProvider = AsyncNotifierProvider<DisplayName, String>(
  DisplayName.new,
);

class DisplayName extends AsyncNotifier<String> {
  @override
  Future<String> build() async {
    final row = await ref
        .watch(databaseProvider)
        .customSelect("SELECT value FROM preferences WHERE key='display_name'")
        .getSingleOrNull();
    return row?.read<String>('value') ?? 'Denver';
  }

  Future<void> save(String value) async {
    final name = value.trim();
    if (name.isEmpty) throw ArgumentError('Name required');
    await ref
        .read(databaseProvider)
        .customStatement(
          """
 INSERT INTO preferences(key,value) VALUES('display_name',?)
 ON CONFLICT(key) DO UPDATE SET value=excluded.value
 """,
          [name],
        );
    if (ref.mounted) state = AsyncData(name);
  }
}

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});
  @override
  ConsumerState<SettingsPage> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<SettingsPage> {
  final field = GlobalKey<FormFieldState<String>>();
  bool saving = false;
  String? error;
  Future<void> save(String value) async {
    if (saving) return;
    if (value.trim().isEmpty) {
      setState(() => error = 'Enter a display name.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await ref.read(displayNameProvider.notifier).save(value);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Could not save. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Preferences', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          ref
              .watch(displayNameProvider)
              .when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => TextButton(
                  onPressed: () => ref.invalidate(displayNameProvider),
                  child: const Text('Could not load name. Retry'),
                ),
                data: (name) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        key: field,
                        initialValue: name,
                        readOnly: saving,
                        decoration: InputDecoration(
                          labelText: 'Display name',
                          errorText: error,
                        ),
                        textCapitalization: TextCapitalization.words,
                        onFieldSubmitted: save,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: saving
                            ? null
                            : () => save(field.currentState!.value ?? ''),
                        child: const Text('Save name'),
                      ),
                    ],
                  );
                },
              ),
          const Preferences(),
        ],
      ),
    ),
  );
}
