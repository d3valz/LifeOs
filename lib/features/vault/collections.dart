import '../../app/components.dart';

import 'dart:convert';
import 'dart:async';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/life_database.dart';
import '../../core/clock.dart';
import '../../core/activity/ledger.dart';
import '../home/tasks.dart';
import '../home/state.dart';
import '../planner/repository.dart';
import '../planner/state.dart';
import 'archive.dart';

const kinds = ['Note', 'Journal', 'Document', 'Idea', 'Bookmark'];
final collectionCountsProvider = FutureProvider.autoDispose((ref) async {
  final rows = await ref
      .watch(databaseProvider)
      .customSelect(
        "SELECT kind, COUNT(*) AS total FROM vault_items WHERE deleted=0 AND kind!='Milestone' GROUP BY kind",
      )
      .get();
  return {
    for (final row in rows) row.read<String>('kind'): row.read<int>('total'),
  };
});

final itemsProvider = FutureProvider.autoDispose(
  (ref) async =>
      (await ref
              .watch(databaseProvider)
              .customSelect(
                "SELECT id,kind,title,body,folder,tags,pinned,day,extra,deleted,receipt FROM vault_items WHERE kind!='Milestone' ORDER BY pinned DESC,day DESC,id DESC",
              )
              .get())
          .map((r) => r.data)
          .toList(),
);
final receiptsProvider = FutureProvider.autoDispose(
  (ref) async =>
      (await ref
              .watch(databaseProvider)
              .customSelect(
                "SELECT id,title FROM finance_entries ORDER BY id DESC",
              )
              .get())
          .map((r) => r.data)
          .toList(),
);
Future<int> saveItem(
  LifeDatabase db,
  RowData data,
  DateTime now,
) => db.transaction(() async {
  final kind = data['kind'] as String;
  final extra = jsonDecode(data['extra']);
  if (!kinds.contains(kind) ||
      data['title'].trim().isEmpty ||
      kind == 'Document' && data['file'] == null) {
    throw ArgumentError();
  }
  if (kind == 'Bookmark') {
    final u = Uri.parse(extra['url']);
    if (!['http', 'https'].contains(u.scheme) || u.host.isEmpty) {
      throw ArgumentError();
    }
  }
  const keys = [
    'kind',
    'title',
    'body',
    'day',
    'folder',
    'tags',
    'pinned',
    'extra',
    'file',
    'mime',
    'receipt',
  ];
  final values = keys.map((k) => data[k]).toList();
  int? id = data['id'];
  final first = id == null;
  if (id == null) {
    await db.customStatement(
      'INSERT INTO vault_items(${keys.join(',')}) VALUES(${keys.map((_) => '?').join(',')})',
      values,
    );
    id = (await db.customSelect('SELECT last_insert_rowid() id').getSingle())
        .read<int>('id');
  } else {
    await db.customStatement(
      "UPDATE vault_items SET ${keys.map((k) => '$k=?').join(',')} WHERE id=? AND kind=? AND deleted=0",
      [...values, id, kind],
    );
    if ((await db.customSelect('SELECT changes() n').getSingle()).read<int>(
          'n',
        ) !=
        1) {
      throw StateError('Missing item');
    }
  }
  final ledger = ActivityLedger(db);
  if (kind == 'Idea' && extra['status'] != 'Realized') {
    await ledger.revoke(kind, '$id', 'once', now);
  }
  final journal =
      kind == 'Journal' &&
      first &&
      (await db
              .customSelect(
                "SELECT 1 FROM preferences WHERE key='journal' AND value='1'",
              )
              .getSingleOrNull() !=
          null);
  if (journal || kind == 'Idea' && extra['status'] == 'Realized') {
    await ledger.record(
      module: kind,
      entity: '$id',
      occurrence: 'once',
      category: journal ? 'Journal' : 'Ideas',
      title: journal ? 'Journal entry' : data['title'],
      scheduled: journal ? dayKey(now) : data['day'],
      confirmed: now,
    );
  }
  return id;
});
Future<void> convertItem(
  LifeDatabase db,
  DeviceClock clock,
  int id,
  String label,
  bool weekly,
) => db.transaction(() async {
  final row = await db
      .customSelect(
        "SELECT id FROM vault_items WHERE id=? AND deleted=0 AND kind IN ('Note','Idea')",
        variables: [Variable(id)],
      )
      .getSingle();
  final table = weekly ? 'weekly_tasks' : 'tasks';
  final before =
      (await db
              .customSelect('SELECT coalesce(max(id),0) n FROM $table')
              .getSingle())
          .read<int>('n');
  if (weekly) {
    await PlannerRepository(db, clock).saveWeekly(
      title: label,
      description: 'From Vault #$id',
      repeating: false,
    );
  } else {
    await TaskRepository(
      db,
      clock,
    ).save(TaskDraft(label, dayKey(clock()), description: 'From Vault #$id'));
  }
  final target = weekly ? 'objective' : 'task';
  final created = await db
      .customSelect(
        "SELECT id FROM $table WHERE id>? AND description=? AND title=? ORDER BY id DESC LIMIT 1",
        variables: [
          Variable(before),
          Variable('From Vault #$id'),
          Variable(label.trim()),
        ],
      )
      .getSingle();
  await db.customStatement(
    'INSERT INTO conversions(item,label,$target) VALUES(?,?,?)',
    [row.data['id'], label.trim(), created.data['id']],
  );
});

class CollectionsPage extends ConsumerStatefulWidget {
  final String initial;
  const CollectionsPage({super.key, this.initial = 'All'});
  @override
  ConsumerState<CollectionsPage> createState() => _CollectionsState();
}

class _CollectionsState extends ConsumerState<CollectionsPage> {
  late String kind = widget.initial;
  String query = '';
  String? day;
  Future<void> edit(String k, [RowData? row]) async {
    final item = row == null
        ? null
        : (await ref
                  .read(databaseProvider)
                  .customSelect(
                    'SELECT * FROM vault_items WHERE id=?',
                    variables: [Variable(row['id'] as int)],
                  )
                  .getSingle())
              .data;
    if (mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ItemEditor(k, item, day)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(itemsProvider);
    final matching =
        items.value
            ?.where((row) {
              final inGroup = kind == 'Trash'
                  ? row['deleted'] == 1
                  : row['deleted'] == 0 &&
                        (kind == 'All' || row['kind'] == kind);
              return inGroup &&
                  (day == null || day == row['day']) &&
                  (query.isEmpty ||
                      row.values.join(' ').toLowerCase().contains(query));
            })
            .toList(growable: false) ??
        const <RowData>[];
    final header = <Widget>[
      const Text('Local collections are not encrypted. Do not store secrets.'),
      TextField(
        decoration: const InputDecoration(
          prefixIcon: Icon(Icons.search),
          labelText: 'Search collections',
        ),
        onChanged: (s) => setState(() => query = s.toLowerCase()),
      ),
      Wrap(
        spacing: 6,
        children: [
          for (final k in ['All', ...kinds, 'Trash'])
            ChoiceChip(
              label: Text(k),
              selected: kind == k,
              onSelected: (_) => setState(() {
                kind = k;
                day = null;
              }),
            ),
        ],
      ),
      if (kind == 'Journal')
        Wrap(
          children: [
            TextButton(
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: ref.read(clockProvider)(),
                  firstDate: DateTime(1),
                  lastDate: DateTime(9999),
                );
                if (d != null && mounted) {
                  setState(() => day = dayKey(d));
                }
              },
              child: Text(day ?? 'Browse calendar'),
            ),
            if (day != null)
              TextButton(
                onPressed: () => setState(() => day = null),
                child: const Text('All dates'),
              ),
          ],
        ),
      if (kinds.contains(kind))
        FilledButton(onPressed: () => edit(kind), child: Text('New $kind')),
      if (items.hasError)
        TextButton(
          onPressed: () => ref.invalidate(itemsProvider),
          child: const Text('Retry'),
        ),
      if (items.hasValue && matching.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: Text('No items here yet.')),
        ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Collections')),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: header.length + matching.length,
          itemBuilder: (context, index) {
            if (index < header.length) return header[index];
            final row = matching[index - header.length];
            final style = collectionStyle(row['kind']);
            return ListTile(
              tileColor: Color.alphaBlend(
                style.$2.withValues(alpha: .08),
                InkTone.card,
              ),
              leading: BadgeIcon(style.$1, style.$2),
              title: Text("${row['pinned'] == 1 ? '★ ' : ''}${row['title']}"),
              subtitle: Text(
                "${row['kind']} · ${row['day']} · ${row['folder']} ${row['tags']}",
              ),
              onTap: kind == 'Trash' ? null : () => edit(row['kind'], row),
              trailing: IconButton(
                tooltip: kind == 'Trash' ? 'Restore' : 'Move to trash',
                icon: Icon(
                  kind == 'Trash' ? Icons.restore : Icons.delete_outline,
                ),
                onPressed: () async {
                  await ref.read(databaseProvider).customStatement(
                    'UPDATE vault_items SET deleted=1-deleted WHERE id=?',
                    [row['id']],
                  );
                  if (mounted) {
                    ref.invalidate(itemsProvider);
                    ref.invalidate(collectionCountsProvider);
                  }
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class ItemEditor extends ConsumerStatefulWidget {
  final String kind;
  final RowData? item;
  final String? day;
  const ItemEditor(this.kind, this.item, this.day, {super.key});
  @override
  ConsumerState<ItemEditor> createState() => _ItemState();
}

class _ItemState extends ConsumerState<ItemEditor> {
  late final k = widget.kind;
  late final data = <String, dynamic>{
    'kind': k,
    'title': '',
    'body': '',
    'day': widget.day ?? dayKey(ref.read(clockProvider)()),
    'folder': '',
    'tags': '',
    'extra': '{}',
    'pinned': 0,
    ...?widget.item,
  };
  late final RowData extra = jsonDecode(data['extra']);
  Timer? timer;
  bool busy = false;
  String status = '';
  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void changed() {
    if (k == 'Note') {
      timer?.cancel();
      timer = Timer(const Duration(seconds: 1), () => save(false));
    }
  }

  Future<void> save(bool close) async {
    if (busy) {
      return;
    }
    timer?.cancel();
    setState(() => busy = true);
    try {
      data['extra'] = jsonEncode(extra);
      if (k == 'Journal' && data['title'].trim().isEmpty) {
        data['title'] = data['day'];
      }
      data['id'] = await saveItem(
        ref.read(databaseProvider),
        data,
        ref.read(clockProvider)(),
      );
      if (!mounted) {
        return;
      }
      ref.invalidate(itemsProvider);
      ref.invalidate(collectionCountsProvider);
      ref.invalidate(archiveProvider);
      status = 'Saved';
      if (close) {
        Navigator.pop(context);
      }
    } catch (_) {
      status = 'Check title, document or URL and try again.';
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Widget field(
    String key,
    String label, {
    bool more = false,
    bool multiline = false,
  }) {
    final map = more ? extra : data;
    return TextFormField(
      initialValue: map[key] ?? '',
      decoration: InputDecoration(labelText: label),
      maxLines: multiline ? null : 1,
      onChanged: (v) {
        map[key] = v;
        changed();
      },
    );
  }

  Future<void> convert(String label, bool weekly) async {
    if (busy) {
      return;
    }
    await save(false);
    if (!mounted || status != 'Saved') {
      return;
    }
    try {
      await convertItem(
        ref.read(databaseProvider),
        ref.read(clockProvider),
        data['id'],
        label,
        weekly,
      );
      if (!mounted) {
        return;
      }
      ref.invalidate(taskRevision);
      ref.invalidate(scheduleProvider);
      ref.invalidate(weekProvider);
      status = 'Added to Home';
    } catch (_) {
      status = 'Already linked or unable to create.';
    }
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final checks = extra.putIfAbsent('checks', () => []) as List;
    return Scaffold(
      appBar: AppBar(
        title: Text(k),
        actions: [
          BadgeIcon(collectionStyle(k).$1, collectionStyle(k).$2),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            field(
              'title',
              k == 'Document'
                  ? 'File name'
                  : k == 'Journal'
                  ? 'Title (optional)'
                  : 'Title',
            ),
            if (k == 'Journal') ...[
              TextButton(
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    firstDate: DateTime(1),
                    lastDate: DateTime(9999),
                    initialDate: DateTime.parse(data['day']),
                  );
                  if (d != null && mounted) {
                    setState(() => data['day'] = dayKey(d));
                  }
                },
                child: Text(data['day']),
              ),
              field('mood', 'Mood (optional)', more: true),
              const ExpansionTile(
                title: Text('Optional reflection prompt'),
                children: [
                  Text('What would you like to remember about today?'),
                ],
              ),
            ],
            field(
              'body',
              k == 'Journal' ? 'Reflection' : 'Description or text',
              multiline: true,
            ),
            field('folder', 'Folder or category'),
            field('tags', 'Tags'),
            SwitchListTile(
              value: data['pinned'] == 1,
              onChanged: (v) {
                setState(() => data['pinned'] = v ? 1 : 0);
                changed();
              },
              title: Text(k == 'Bookmark' ? 'Favorite and pin' : 'Pin'),
            ),
            if (k == 'Bookmark') ...[
              field('url', 'URL', more: true),
              TextButton(
                onPressed: () async {
                  try {
                    await storage.invokeMethod('url', extra['url']);
                  } catch (_) {
                    if (mounted) {
                      setState(() => status = 'Cannot open this URL');
                    }
                  }
                },
                child: const Text('Open externally'),
              ),
            ],
            if (k == 'Idea')
              DropdownButtonFormField<String>(
                initialValue: extra['status'] ?? 'Captured',
                items: [
                  for (final s in ['Captured', 'Exploring', 'Realized'])
                    DropdownMenuItem(value: s, child: Text(s)),
                ],
                onChanged: (v) => extra['status'] = v,
              ),
            if (k == 'Note') ...[
              for (final e in checks)
                Row(
                  key: ObjectKey(e),
                  children: [
                    Checkbox(
                      value: e['done'],
                      onChanged: (v) {
                        setState(() => e['done'] = v);
                        changed();
                      },
                    ),
                    Expanded(
                      child: TextFormField(
                        initialValue: e['text'],
                        onChanged: (v) {
                          e['text'] = v;
                          changed();
                        },
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove item',
                      onPressed: () {
                        setState(() => checks.remove(e));
                        changed();
                      },
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                  ],
                ),
              TextButton(
                onPressed: () =>
                    setState(() => checks.add({'text': '', 'done': false})),
                child: const Text('Add checklist item'),
              ),
            ],
            if (k == 'Document') ...[
              Text("Linked transaction #${data['receipt'] ?? 'none'}"),
              TextButton(
                onPressed: () => setState(() => data['receipt'] = null),
                child: const Text('Unlink'),
              ),
              ExpansionTile(
                title: const Text('Link receipt'),
                children: [
                  for (final r
                      in ref.watch(receiptsProvider).value ?? <RowData>[])
                    ListTile(
                      title: Text("#${r['id']} ${r['title']}"),
                      onTap: () => setState(() => data['receipt'] = r['id']),
                    ),
                ],
              ),
            ],
            if (k != 'Bookmark') ...[
              if (data['file'] != null) attachment(data),
              TextButton(
                onPressed: () async {
                  try {
                    final file = await storage.invokeMapMethod<String, dynamic>(
                      'pick',
                    );
                    if (mounted && file != null) {
                      setState(() => data.addAll(file));
                      changed();
                    }
                  } catch (_) {
                    if (mounted) {
                      setState(
                        () => status =
                            'Import failed. Choose a file up to 8 MiB.',
                      );
                    }
                  }
                },
                child: const Text('Import image, PDF or text'),
              ),
            ],
            Text(status),
            FilledButton(
              onPressed: busy ? null : () => save(true),
              child: const Text('Save'),
            ),
            if (k == 'Note' || k == 'Idea')
              ExpansionTile(
                title: const Text('Create linked task'),
                onExpansionChanged: (_) => setState(() {}),
                children: [
                  for (final label in {
                    data['title'],
                    for (final e in checks) e['text'],
                  })
                    if (label.trim().isNotEmpty)
                      Column(
                        children: [
                          Text(label),
                          Wrap(
                            children: [
                              TextButton(
                                onPressed: () => convert(label, false),
                                child: const Text('Daily task'),
                              ),
                              TextButton(
                                onPressed: () => convert(label, true),
                                child: const Text('Weekly objective'),
                              ),
                            ],
                          ),
                        ],
                      ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

(IconData, Color) collectionStyle(String k) => switch (k) {
  'Note' => (Icons.description_outlined, InkTone.teal),
  'Journal' => (Icons.menu_book_outlined, InkTone.lavender),
  'Document' => (Icons.folder_outlined, InkTone.blue),
  'Idea' => (Icons.lightbulb_outline, InkTone.gold),
  'Bookmark' => (Icons.bookmark_border, InkTone.peach),
  _ => (Icons.lock_outline, InkTone.sage),
};

class CollectionCard extends StatelessWidget {
  const CollectionCard(this.kind, this.open, this.count, {super.key});
  final String kind;
  final VoidCallback? open;
  final int? count;
  @override
  Widget build(BuildContext context) {
    final (icon, color) = collectionStyle(kind);
    return Material(
      clipBehavior: Clip.antiAlias,
      shape: shape.copyWith(
        side: BorderSide(color: color.withValues(alpha: .35)),
      ),
      color: Color.alphaBlend(color.withValues(alpha: .12), InkTone.card),
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      {
                            'Note': 'Notes',
                            'Document': 'Documents',
                            'Idea': 'Ideas',
                            'Bookmark': 'Bookmarks',
                          }[kind] ??
                          kind,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      open == null
                          ? 'Unavailable'
                          : count == null
                          ? '—'
                          : '$count items',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
