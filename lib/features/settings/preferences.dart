import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/life_database.dart';
import '../../core/clock.dart';
import '../home/state.dart';
import '../home/tasks.dart';
import '../planner/state.dart';
import '../finance/allowance_page.dart';
import '../finance/shared.dart';
import '../finance/models.dart';
import '../vault/archive.dart';

import 'backup.dart';

final flagsProvider = FutureProvider(
  (ref) async =>
      (await ref
              .watch(databaseProvider)
              .customSelect("SELECT key FROM preferences WHERE value='1'")
              .get())
          .map((r) => r.read<String>('key'))
          .toSet(),
);
const toggles = {
  'journal': 'Log first journal save without contents',
  'daily': 'Daily tasks',
  'events': 'Upcoming events',
  'payments': 'Pending payments',
  'allowance': 'Allowance confirmations',
};
Future<List<String>> times(
  LifeDatabase db,
  Finance f,
  DateTime now,
  Set<String> flags,
) async {
  final result = <String>{};
  void add(String day, int minute) {
    final stamp = DateTime.parse(day);
    final d = DateTime(
      stamp.year,
      stamp.month,
      stamp.day,
      minute ~/ 60,
      minute % 60,
    );
    if (d.isAfter(now)) {
      result.add(d.toIso8601String().substring(0, 16).replaceFirst('T', ' '));
    }
  }

  for (final key in ['daily', 'events']) {
    if (!flags.contains(key)) {
      continue;
    }
    final sql = key == 'daily'
        ? 'SELECT scheduled_date day,minute FROM tasks WHERE completed_utc IS NULL AND deleted_utc IS NULL'
        : 'SELECT day,minute FROM events';
    for (final r in await db.customSelect(sql).get()) {
      add(r.read('day'), r.readNullable<int>('minute') ?? 540);
    }
  }
  if (flags.contains('payments')) {
    for (final d in f.dues.values) {
      if (d.day != null && d.remaining > 0) {
        add(d.day!, 540);
      }
    }
  }
  if (flags.contains('allowance')) {
    for (int n = 0; n < 366; n++) {
      final day = shift(now, n);
      if (f.school.expected(day) > 0 &&
          !f.school.allocations.containsKey(dayKey(day))) {
        add(dayKey(day), 960);
      }
    }
  }
  return result.toList()..sort();
}

final syncProvider = FutureProvider<void>((ref) async {
  final db = ref.watch(databaseProvider);
  ref.watch(localTimeProvider);
  ref.watch(allEventsProvider);

  final flags = ref.watch(flagsProvider.future);
  final finance = ref.watch(financeProvider.future);
  final now = ref.watch(clockProvider)();
  final schedule = await times(db, await finance, now, await flags);
  if (ref.mounted) {
    try {
      await storage.invokeMethod('schedule', schedule);
    } on MissingPluginException {
      return;
    }
  }
});
final versionProvider = FutureProvider(
  (ref) => storage.invokeMethod<String>('version'),
);

class Preferences extends ConsumerWidget {
  const Preferences({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flags = ref.watch(flagsProvider).value;
    final f = ref.watch(financeProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (f != null)
          ListTile(
            title: const Text('Balance visibility'),
            subtitle: Text(f.hidden ? 'Hidden' : 'Visible'),
            trailing: VisibilityButton(f),
          ),
        ListTile(
          title: const Text('Allowance schedule and savings split'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => openPage(context, const AllowancePage()),
        ),
        const Text('Activity tracking'),
        for (final t in toggles.entries) ...[
          if (t.key == 'daily')
            const Text(
              'Local reminders · best effort at scheduled time, otherwise 9 AM. Allowance at 4 PM.',
            ),
          SwitchListTile(
            title: Text(t.value),
            value: flags?.contains(t.key) ?? false,
            onChanged: flags == null
                ? null
                : (v) async {
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      if (v &&
                          t.key != 'journal' &&
                          await storage.invokeMethod<bool>('permission') !=
                              true) {
                        if (messenger.mounted) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Notifications unavailable. Check Android permissions.',
                              ),
                            ),
                          );
                        }
                        return;
                      }
                      if (!context.mounted) {
                        return;
                      }
                      await ref.read(databaseProvider).customStatement(
                        'INSERT OR REPLACE INTO preferences(key,value) VALUES(?,?)',
                        [t.key, v ? '1' : '0'],
                      );
                      if (context.mounted) {
                        ref.invalidate(flagsProvider);
                      }
                    } catch (_) {
                      if (messenger.mounted) {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('Could not update preference.'),
                          ),
                        );
                      }
                    }
                  },
          ),
        ],
        if (ref.watch(syncProvider).hasError)
          TextButton(
            onPressed: () => ref.invalidate(syncProvider),
            child: const Text('Retry reminder sync'),
          ),
        const Text('Privacy and security'),
        SwitchListTile(
          title: const Text('Screenshot protection'),
          subtitle: const Text(
            'Ask Android to block screenshots, screen recordings and recent-app previews across LifeOS.',
          ),
          value: flags?.contains('screen_protection') ?? false,
          onChanged: flags == null
              ? null
              : (enabled) async {
                  try {
                    await saveScreenProtection(
                      ref.read(databaseProvider),
                      enabled,
                    );
                    if (context.mounted) {
                      ref.invalidate(flagsProvider);
                    }
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Could not change screenshot protection.',
                          ),
                        ),
                      );
                    }
                  }
                },
        ),
        const Text(
          'App lock and encrypted private collections are unavailable. Local records are not encrypted by LifeOS.',
        ),
        ListTile(
          title: const Text('Backup and restore'),
          onTap: () => openPage(context, const BackupPage()),
        ),
        Text(
          "LifeOS · ${ref.watch(versionProvider).value ?? 'Version unavailable'}",
        ),
      ],
    );
  }
}
