import 'dart:convert';

import 'collections.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:drift/drift.dart' show Variable;

import '../../core/activity/ledger.dart';
import '../../core/db/life_database.dart';
import '../../core/clock.dart';
import '../home/state.dart';
import '../home/tasks.dart';
import '../planner/state.dart';
import '../finance/shared.dart';

const storage = MethodChannel('life_os/storage');
typedef RowData = Map<String, dynamic>;
final archiveProvider = FutureProvider((ref) async {
  ref.watch(localTimeProvider);
  ref.watch(financeProvider);
  ref.watch(weekProvider);
  return activities(ref.watch(databaseProvider));
});
Future<List<RowData>> activities(LifeDatabase db) async =>
    (await db
            .customSelect(
              "SELECT * FROM activity_records WHERE status='active' ORDER BY completed_utc DESC",
            )
            .get())
        .map((r) => r.data)
        .toList();
DateTime original(RowData r) => DateTime.fromMicrosecondsSinceEpoch(
  r['completed_utc'],
  isUtc: true,
).add(Duration(minutes: r['offset_minutes']));
bool achieved(RowData r) =>
    r['achieved_goal_id'] != null || r['source_module'] == 'Milestone';
int streak(Iterable<String> dates) {
  final sorted = dates.toSet().toList()..sort();
  int best = 0, n = 0;
  DateTime? last;
  for (final day in sorted) {
    final d = DateTime.parse('${day}T00:00:00Z');
    n = last != null && d.difference(last).inDays == 1 ? n + 1 : 1;
    last = d;
    if (n > best) {
      best = n;
    }
  }
  return best;
}

Future<void> milestone(
  LifeDatabase db,
  DateTime now,
  String title,
  String body,
  String category,
  RowData? file,
) => db.transaction(() async {
  if (title.trim().isEmpty) {
    throw ArgumentError();
  }
  final day = dayKey(now);
  final id = await db.customInsert(
    'INSERT INTO vault_items(kind,title,body,day,folder,file,mime) VALUES(?,?,?,?,?,?,?)',
    variables: [
      Variable('Milestone'),
      Variable(title.trim()),
      Variable(body),
      Variable(day),
      Variable(category),
      Variable<Uint8List>(file?['file']),
      Variable<String>(file?['mime']),
    ],
  );
  await ActivityLedger(db).record(
    module: 'Milestone',
    entity: '$id',
    occurrence: 'once',
    category: category.isEmpty ? 'Milestones' : category,
    title: title.trim(),
    scheduled: day,
    confirmed: now,
  );
});
Future<void> addMilestone(BuildContext context, WidgetRef ref) async {
  String title = '', body = '', category = '', error = '';
  RowData? file;
  bool busy = false;
  final db = ref.read(databaseProvider);
  final clock = ref.read(clockProvider);
  await showDialog<void>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Confirm milestone'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final label in ['Title', 'Description', 'Category'])
                TextField(
                  decoration: InputDecoration(labelText: label),
                  onChanged: (v) {
                    if (label == 'Title') {
                      title = v;
                    } else if (label == 'Description') {
                      body = v;
                    } else {
                      category = v;
                    }
                  },
                ),
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        try {
                          file = await storage.invokeMapMethod<String, dynamic>(
                            'pick',
                          );
                        } catch (_) {
                          error = 'Import failed. Limit 8 MiB.';
                        }
                        if (c.mounted) {
                          set(() {});
                        }
                      },
                child: Text(file == null ? 'Attach file' : 'Replace file'),
              ),
              Text(error),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    set(() => busy = true);
                    try {
                      await milestone(db, clock(), title, body, category, file);
                      if (c.mounted) {
                        Navigator.pop(c);
                      }
                    } catch (_) {
                      if (c.mounted) {
                        set(() {
                          busy = false;
                          error = 'Use a unique title for today.';
                        });
                      }
                    }
                  },
            child: const Text('Achieved now'),
          ),
        ],
      ),
    ),
  );
  if (context.mounted) {
    ref.invalidate(archiveProvider);
  }
}

Future<void> detail(BuildContext c, LifeDatabase db, RowData row) async {
  final table =
      const {
        'weekly': 'weekly_tasks',
        'tasks': 'tasks',
        'savings': 'savings_goals',
      }[row['source_module']] ??
      'vault_items';
  final item =
      (await db
              .customSelect(
                'SELECT * FROM $table WHERE id=?',
                variables: [Variable(row['entity_id'] as String)],
              )
              .getSingleOrNull())
          ?.data;
  if (!c.mounted) {
    return;
  }
  await showDialog<void>(
    context: c,
    builder: (context) => AlertDialog(
      title: Text(row['title_snapshot']),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "${row['completion_date']} · ${row['zone_name']} · UTC offset ${row['offset_minutes']} min",
            ),
            if (row['scheduled_date'] != null)
              Text("Scheduled or linked date ${row['scheduled_date']}"),
            if (item != null && row['source_module'] != 'Journal') ...[
              Text(item['title']),
              Text(item['description'] ?? item['body'] ?? ''),
              if (item['file'] != null) attachment(item),
            ],
          ],
        ),
      ),
    ),
  );
}

Widget attachment(RowData item) {
  final bytes = item['file'] as Uint8List;
  final mime = item['mime'] as String;
  if (mime.startsWith('image/')) {
    return Image.memory(
      bytes,
      cacheWidth: 900,
      errorBuilder: (_, _, _) => const Text('Preview unavailable'),
    );
  }
  if (mime.startsWith('text/')) {
    return SelectableText(
      utf8.decode(bytes.take(12000).toList(), allowMalformed: true),
    );
  }
  if (mime == 'application/pdf') {
    return FutureBuilder<Uint8List?>(
      future: storage.invokeMethod<Uint8List>('pdf', bytes),
      builder: (_, s) => s.hasData
          ? Image.memory(s.data!)
          : Text(s.hasError ? 'Preview unavailable' : 'Rendering first page…'),
    );
  }
  return Text('$mime · ${bytes.length} bytes');
}

const shades = [
  Color(0xff383331),
  Color(0xff884728),
  Color(0xffbf6029),
  Color(0xffed782b),
  Color(0xffffb352),
];
int intensity(int n) => n == 0
    ? 0
    : n >= 7
    ? 4
    : (n + 1) ~/ 2;

class ArchivePage extends ConsumerStatefulWidget {
  const ArchivePage({super.key});
  @override
  ConsumerState<ArchivePage> createState() => _ArchiveState();
}

class _ArchiveState extends ConsumerState<ArchivePage> {
  late DateTime selected = ref.read(clockProvider)();
  String filter = 'All';
  @override
  Widget build(BuildContext context) {
    final now = ref.watch(localTimeProvider);
    return SafeArea(
      child: ref
          .watch(archiveProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => TextButton(
              onPressed: () => ref.invalidate(archiveProvider),
              child: const Text('Retry archive'),
            ),
            data: (all) {
              final year = selected.year;
              final rows = all
                  .where(
                    (r) =>
                        r['completion_date'].startsWith('$year-') &&
                        (filter == 'All' ||
                            (filter == 'Goals'
                                ? achieved(r)
                                : r['category'] == filter)),
                  )
                  .toList();
              final counts = <String, int>{};
              for (final r in rows) {
                counts.update(
                  r['completion_date'],
                  (v) => v + 1,
                  ifAbsent: () => 1,
                );
              }
              final january = DateTime.utc(year);
              final start = january.subtract(
                Duration(days: january.weekday - 1),
              );
              final weeks =
                  (DateTime.utc(year + 1).difference(start).inDays + 6) ~/ 7;
              final labels = MaterialLocalizations.of(context);
              Widget cell(DateTime date) {
                final day = dayKey(date);
                final count = counts[day] ?? 0;
                if (date.year != year || day.compareTo(dayKey(now)) > 0) {
                  return const SizedBox.square(dimension: 48);
                }
                return Semantics(
                  button: true,
                  label: '$day, $count activities',
                  child: GestureDetector(
                    onTap: () => setState(
                      () => selected = DateTime(year, date.month, date.day),
                    ),
                    child: Container(
                      width: 48,
                      height: 48,
                      margin: EdgeInsets.zero,
                      decoration: BoxDecoration(
                        color: shades[intensity(count)],
                        border: Border.all(
                          color: dayKey(selected) == day
                              ? Colors.white
                              : Colors.black,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                );
              }

              Widget entry(RowData r) => ListTile(
                title: Text(r['title_snapshot']),
                subtitle: Text(
                  "${r['completion_date']} · ${original(r).toIso8601String().substring(11, 19)}\n${r['category']} · ${r['source_module']}${achieved(r) ? ' · Achieved' : ''}",
                ),
                onTap: () => detail(context, ref.read(databaseProvider), r),
              );
              final day = dayKey(selected);
              final month = rows
                  .where(
                    (r) => r['completion_date'].startsWith(day.substring(0, 7)),
                  )
                  .toList();
              final daily =
                  rows.where((r) => r['completion_date'] == day).toList()
                    ..sort((a, b) => original(b).compareTo(original(a)));
              String stats(List<RowData> list) {
                final days = list
                    .map((r) => r['completion_date'] as String)
                    .toSet();
                int total(String module) =>
                    list.where((r) => r['source_module'] == module).length;
                final times = [0, 0, 0, 0];
                for (final r in list) {
                  times[original(r).hour ~/ 6]++;
                }
                return "${list.length} activities · ${days.length} active days · longest streak ${streak(days)} days\nDaily ${total('tasks')} · Weekly ${total('weekly')} · Savings contributions ${total('savings')} · Achievements ${list.where(achieved).length}\nConfirmations by six-hour period from midnight\n00h ${times[0]} · 06h ${times[1]} · 12h ${times[2]} · 18h ${times[3]}";
              }

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'Life Archive',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Previous year',
                        onPressed: year > 1
                            ? () =>
                                  setState(() => selected = DateTime(year - 1))
                            : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Text('$year'),
                      IconButton(
                        tooltip: 'Next year',
                        onPressed: year < now.year
                            ? () =>
                                  setState(() => selected = DateTime(year + 1))
                            : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  FilledButton.tonal(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CollectionsPage(),
                      ),
                    ),
                    child: const Text('Personal collections'),
                  ),
                  Text(stats(rows)),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final s in {
                        'All',
                        'Tasks',
                        'Weekly goals',
                        'Savings',
                        'Goals',
                        for (final r in all) r['category'] as String,
                      })
                        ChoiceChip(
                          label: Text(s),
                          selected: filter == s,
                          onSelected: (_) => setState(() => filter = s),
                        ),
                    ],
                  ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Column(
                          children: [
                            for (final s in [
                              '',
                              'M',
                              'Tu',
                              'W',
                              'Th',
                              'F',
                              'Sa',
                              'Su',
                            ])
                              SizedBox(
                                height: 48,
                                width: 30,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(s),
                                ),
                              ),
                          ],
                        ),
                        for (int w = 0; w < weeks; w++)
                          Column(
                            children: [
                              SizedBox(
                                height: 48,
                                width: 48,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    monthLabel(
                                      start.add(Duration(days: 7 * w)),
                                      year,
                                    ),
                                  ),
                                ),
                              ),
                              for (int d = 0; d < 7; d++)
                                cell(start.add(Duration(days: w * 7 + d))),
                            ],
                          ),
                      ],
                    ),
                  ),
                  Wrap(
                    spacing: 10,
                    children: [
                      for (int i = 0; i < 5; i++)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.square, color: shades[i]),
                            Text(['0', '1–2', '3–4', '5–6', '7+'][i]),
                          ],
                        ),
                    ],
                  ),
                  TextButton(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        firstDate: DateTime(1),
                        lastDate: now,
                        initialDate: selected.isAfter(now) ? now : selected,
                      );
                      if (mounted && d != null) {
                        setState(() => selected = d);
                      }
                    },
                    child: const Text('Browse monthly calendar'),
                  ),
                  Text(
                    '$day · ${daily.length} activities',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  ...daily.map(entry),
                  ExpansionTile(
                    title: Text(labels.formatMonthYear(selected)),
                    children: [
                      Text(stats(month)),
                      for (int i = 1; i <= 12; i++)
                        Text(
                          "${labels.formatMonthYear(DateTime(year, i))} · ${rows.where((r) => DateTime.parse(r['completion_date']).month == i).length}",
                        ),
                    ],
                  ),
                  FilledButton(
                    onPressed: () => addMilestone(context, ref),
                    child: const Text('Add milestone'),
                  ),
                  ExpansionTile(
                    title: const Text('All milestones'),
                    children: all.where(achieved).map(entry).toList(),
                  ),
                ],
              );
            },
          ),
    );
  }
}

String monthLabel(DateTime start, int year) {
  final end = start.add(const Duration(days: 6));
  return end.year == year && end.day <= 7
      ? const [
          'Jan',
          'Feb',
          'Mar',
          'Apr',
          'May',
          'Jun',
          'Jul',
          'Aug',
          'Sep',
          'Oct',
          'Nov',
          'Dec',
        ][end.month - 1]
      : '';
}
