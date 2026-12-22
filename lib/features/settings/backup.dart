import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/life_database.dart';
import '../finance/repository.dart';
import '../vault/archive.dart';

const limit = 16 * 1024 * 1024;
Future<List<String>> tables(LifeDatabase db) async =>
    (await db
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name",
            )
            .get())
        .map((r) => r.read<String>('name'))
        .toList();
Future<Uint8List> snapshot(LifeDatabase db) => db.transaction(() async {
  final size =
      (await db
              .customSelect(
                'SELECT coalesce(sum(length(file)),0) n FROM vault_items',
              )
              .getSingle())
          .read<int>('n');
  if (size > limit * 3 ~/ 4) {
    throw const FormatException('size');
  }
  final result = <String, dynamic>{'version': db.schemaVersion};
  for (final name in await tables(db)) {
    result[name] = [
      for (final r in await db.customSelect('SELECT * FROM "$name"').get())
        r.data.map<String, dynamic>(
          (key, v) => MapEntry(key, v is Uint8List ? base64Encode(v) : v),
        ),
    ];
  }
  final bytes = utf8.encode(jsonEncode(result));
  if (bytes.length > limit) {
    throw const FormatException('size');
  }
  return bytes;
});

Future<void> replaceData(
  LifeDatabase db,
  Uint8List bytes,
) => db.transaction(() async {
  if (bytes.length > limit) {
    throw const FormatException();
  }
  final data = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  final names = await tables(db);
  if (data['version'] == 9 && db.schemaVersion >= 10) {
    for (final table in ['tasks', 'weekly_tasks', 'events']) {
      for (final row in data[table] as List) {
        row['category'] = null;
        if (table == 'events') {
          row['accent'] = null;
        }
      }
    }
    data['version'] = 10;
  }
  if (data['version'] == 10) {
    for (final row in data['activity_records'] as List) {
      row['finalized'] = 0;
      row['removed_utc'] = null;
    }
    data['spending_plans'] = [];
    data['plan_payments'] = [];
    data['version'] = 11;
  }
  if (data['version'] != db.schemaVersion || data.length != names.length + 1) {
    throw const FormatException();
  }
  await db.customStatement('PRAGMA defer_foreign_keys=ON');
  for (final name in names) {
    await db.customStatement('DELETE FROM "$name"');
  }
  for (final name in names) {
    final cols = (await db.customSelect('PRAGMA table_info("$name")').get())
        .map((r) => r.read<String>('name'))
        .toList();
    for (final row in data[name] as List) {
      if (row is! Map ||
          row.length != cols.length ||
          !cols.every(row.containsKey)) {
        throw const FormatException();
      }
      final values = [
        for (final col in cols)
          if (col == 'file' && row[col] != null)
            base64Decode(row[col])
          else
            row[col],
      ];
      await db.customStatement(
        'INSERT INTO "$name" VALUES(${cols.map((_) => '?').join(',')})',
        values,
      );
    }
  }
  if ((await db.customSelect('PRAGMA foreign_key_check').get()).isNotEmpty ||
      (await db.customSelect('PRAGMA integrity_check').getSingle())
              .data
              .values
              .single !=
          'ok') {
    throw const FormatException();
  }
  final repo = FinanceRepository(db, DateTime.now);
  final f = await repo.load();
  await repo.validatePlans();
  if (f.accounts.isEmpty) {
    throw const FormatException();
  }
});
Future<void> validate(Uint8List bytes) async {
  final temp = LifeDatabase(NativeDatabase.memory());
  try {
    await replaceData(temp, bytes);
  } finally {
    await temp.close();
  }
}

class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});
  @override
  ConsumerState<BackupPage> createState() => _BackupState();
}

class _BackupState extends ConsumerState<BackupPage> {
  final password = TextEditingController(), repeat = TextEditingController();
  bool busy = false;
  String message = '';
  @override
  void dispose() {
    password.dispose();
    repeat.dispose();
    super.dispose();
  }

  Future<void> process(bool restore) async {
    if (busy) {
      return;
    }
    final secret = password.text;
    if (secret.length < 12 || !restore && secret != repeat.text) {
      setState(
        () => message = 'Use at least 12 characters. Repeat the same passphrase for export.',
      );
      return;
    }
    final db = ref.read(databaseProvider);
    setState(() {
      busy = true;
      message = 'Working…';
    });
    try {
      final input = restore
          ? await storage.invokeMethod<Uint8List>('import')
          : await snapshot(db);
      if (input == null) {
        message = 'Cancelled';
        return;
      }
      final output = (await storage.invokeMethod<Uint8List>(
        restore ? 'open' : 'seal',
        {'bytes': input, 'password': secret},
      ))!;
      if (!restore) {
        final check = await storage.invokeMethod<Uint8List>('open', {
          'bytes': output,
          'password': secret,
        });
        if (check == null || !listEquals(check, input)) {
          throw const FormatException();
        }
        message = await storage.invokeMethod<bool>('export', output) == true
            ? 'Encrypted backup exported.'
            : 'Cancelled';
        return;
      }
      await validate(output);
      if (!mounted) {
        return;
      }
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Replace all LifeOS data?'),
          content: const Text(
            'Backup validated. This replaces all current records, attachments and preferences. Export your current data first. This cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Replace all data'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) {
        message = 'Cancelled';
        return;
      }
      await replaceData(db, output);
      if (mounted) {
        ref.invalidate(databaseProvider);
      }
      message = 'Restored';
    } catch (e) {
      message = e is FormatException && e.message == 'size'
          ? 'Backup exceeds the 16 MiB encoded limit.'
          : 'Operation failed. Check file, version, size and passphrase.';
    } finally {
      if (mounted) {
        password.clear();
        repeat.clear();
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Backup and restore')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Portable encrypted backup · Android 8+ · database versions 9–11 · 16 MiB encoded limit including attachments. Lost passphrases cannot be recovered. Keep a second copy.',
            ),
            for (final c in [password, repeat])
              TextField(
                controller: c,
                enabled: !busy,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: c == password ? 'Passphrase' : 'Repeat for export',
                ),
              ),
            FilledButton(
              onPressed: busy ? null : () => process(false),
              child: const Text('Export encrypted backup'),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => process(true),
              child: const Text('Validate and restore'),
            ),
            Text(message),
          ],
        ),
      ),
    ),
  );
}
