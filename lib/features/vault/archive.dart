import '../../app/components.dart';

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
  ref.watch(taskRevision);
  final ready = ref.watch(rolloverProvider.future);
  ref.watch(financeProvider.select((state) => state.value));
  ref.watch(weekProvider.select((state) => state.value));
  final db = ref.watch(databaseProvider);
  await ready;
  return activities(db);
});
Future<List<RowData>> activities(LifeDatabase db) async =>
    (await db
            .customSelect(
              "SELECT * FROM activity_records WHERE status='active' AND removed_utc IS NULL ORDER BY completed_utc DESC",
            )
            .get())
        .map((r) => r.data)
        .toList();
DateTime original(RowData r) => DateTime.fromMicrosecondsSinceEpoch(
  r['completed_utc'],
  isUtc: true,
).add(Duration(minutes: r['offset_minutes']));
String sourceLabel(RowData r) => switch (r['source_module']) {
  'weekly' || 'tasks' => 'Home',
  'savings' => 'Tracker',
  _ => 'Vault',
};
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
  InkTone.raised,
  Color(0xff365b57),
  Color(0xff518b7d),
  Color(0xff70b4a4),
  Color(0xffa8e3cf),
];
int intensity(int n) => n == 0
    ? 0
    : n >= 7
    ? 4
    : (n + 1) ~/ 2;
String numberOf(int n, String one, String many) => '$n ${n == 1 ? one : many}';
String monthKey(DateTime date) => dayKey(date).substring(0, 7);
List<List<int?>> monthGrid(DateTime date) {
  final start = DateTime.utc(date.year, date.month).weekday - 1;
  final end = DateTime.utc(date.year, date.month + 1, 0).day;
  return List.generate(
    7,
    (r) => List.generate((start + end + 6) ~/ 7, (w) {
      final n = w * 7 + r - start + 1;
      return n < 1 || n > end ? null : n;
    }),
  );
}

class MonthMap extends StatelessWidget {
  const MonthMap(this.date, this.now, this.counts, this.select, {super.key});
  final DateTime date, now;
  final Map<String, int> counts;
  final ValueChanged<DateTime> select;
  @override
  Widget build(BuildContext context) {
    final grid = monthGrid(date);
    return LayoutBuilder(
      builder: (context, b) {
        final size = ((b.maxWidth - 46) / grid.first.length).clamp(0.0, 40.0);
        Widget cell(int? n) {
          if (n == null) {
            return SizedBox.square(dimension: size);
          }
          final d = DateTime(date.year, date.month, n);
          final key = dayKey(d);
          final count = counts[key] ?? 0;
          final future = key.compareTo(dayKey(now)) > 0;
          final selected = n == date.day;
          final level = intensity(count);
          return SizedBox.square(
            dimension: size,
            child: Semantics(
              button: true,
              selected: selected,
              enabled: !future,
              label: '$key, $count activities',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: future ? null : () => select(d),
                child: AnimatedContainer(
                  duration: motion(context, 180),
                  margin: const EdgeInsets.all(2),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    color: future ? InkTone.bg : shades[level],
                    border: Border.all(
                      color: selected
                          ? InkTone.text
                          : d.day == now.day && monthKey(d) == monthKey(now)
                          ? InkTone.teal
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: ExcludeSemantics(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$n',
                        style: TextStyle(
                          color: future
                              ? InkTone.muted
                              : level > 1
                              ? InkTone.bg
                              : InkTone.text,
                          fontWeight: selected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return Column(
          children: [
            for (int r = 0; r < 7; r++)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SizedBox(
                    width: 42,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        const [
                          'Mon',
                          'Tue',
                          'Wed',
                          'Thu',
                          'Fri',
                          'Sat',
                          'Sun',
                        ][r],
                      ),
                    ),
                  ),
                  for (final n in grid[r]) cell(n),
                ],
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              children: [
                for (int i = 0; i < 5; i++)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.square_rounded, color: shades[i], size: 16),
                      const SizedBox(width: 3),
                      Text(const ['0', '1–2', '3–4', '5–6', '7+'][i]),
                    ],
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class ArchivePage extends ConsumerStatefulWidget {
  const ArchivePage({super.key});
  @override
  ConsumerState<ArchivePage> createState() => _ArchiveState();
}

class _ArchiveState extends ConsumerState<ArchivePage> {
  late DateTime selected = ref.read(clockProvider)();
  String filter = 'All';
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void choose(DateTime d, {bool top = false}) {
    setState(() => selected = d);
    if (top && scroll.hasClients) {
      scroll.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(
      localTimeProvider.select((d) => DateTime(d.year, d.month, d.day)),
    );
    ref.listen(localTimeProvider.select(monthKey), (a, b) {
      if (a != b) {
        choose(ref.read(clockProvider)(), top: true);
      }
    });
    final labels = MaterialLocalizations.of(context);
    final theme = Theme.of(context).textTheme;
    final key = monthKey(selected);
    final today = monthKey(now);
    final day = dayKey(selected);
    final collectionCounts = ref.watch(collectionCountsProvider).value;
    void open(String kind) => Navigator.of(
      context,
      rootNavigator: true,
    ).push(MaterialPageRoute(builder: (_) => CollectionsPage(initial: kind)));
    Future<void> pick() async {
      final d = await showDatePicker(
        context: context,
        firstDate: DateTime(1),
        lastDate: now,
        initialDate: selected.isAfter(now) ? now : selected,
      );
      if (d != null && mounted) {
        choose(d);
      }
    }

    Widget panel(List<Widget> parts) => Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: parts,
        ),
      ),
    );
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
              final months = <String, List<RowData>>{};
              final counts = <String, int>{};
              final annual = <RowData>[];
              for (final r in all) {
                if (filter != 'All' &&
                    !(filter == 'Goals'
                        ? achieved(r)
                        : filter == 'Milestones'
                        ? r['source_module'] == 'Milestone'
                        : filter == r['category'])) {
                  continue;
                }
                final date = r['completion_date'] as String;
                (months[date.substring(0, 7)] ??= []).add(r);
                if (date.startsWith(key)) {
                  counts.update(date, (n) => n + 1, ifAbsent: () => 1);
                }
                if (date.startsWith(key.substring(0, 5))) {
                  annual.add(r);
                }
              }
              final rows = months[key] ?? <RowData>[];
              final history =
                  months.keys.where((m) => m.compareTo(today) < 0).toList()
                    ..sort((a, b) => b.compareTo(a));
              final daily =
                  rows.where((r) => r['completion_date'] == day).toList()
                    ..sort((a, b) => original(a).compareTo(original(b)));
              final goals = all.where(achieved).toList();
              Widget entry(RowData r, {bool milestone = false}) {
                final provisional =
                    ['tasks', 'weekly'].contains(r['source_module']) &&
                    r['finalized'] == 0 &&
                    r['completion_date'] == dayKey(now);
                final win = achieved(r);
                final color = win
                    ? InkTone.peach
                    : r['source_module'] == 'savings'
                    ? InkTone.gold
                    : InkTone.teal;
                final time = original(r).toIso8601String().substring(11, 19);
                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => detail(context, ref.read(databaseProvider), r),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          BadgeIcon(
                            win
                                ? Icons.flag_outlined
                                : r['source_module'] == 'savings'
                                ? Icons.savings_outlined
                                : Icons.task_alt,
                            color,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r['title_snapshot'],
                                  style: theme.titleMedium,
                                ),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    Text(
                                      "${r['category']} · ${sourceLabel(r)}",
                                      style: TextStyle(color: color),
                                    ),
                                    Text(
                                      milestone
                                          ? r['completion_date']
                                          : provisional
                                          ? '$time · Provisional'
                                          : time,
                                      style: theme.bodySmall,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove from Vault',
                            icon: const Icon(
                              Icons.remove_circle_outline,
                              color: InkTone.coral,
                            ),
                            onPressed: () async {
                              final yes = await showDialog<bool>(
                                context: context,
                                builder: (c) => AlertDialog(
                                  title: const Text('Remove from Vault?'),
                                  content: Text(
                                    "Remove “${r['title_snapshot']}” from the timeline, statistics and heatmap? This leaves the source record and account balances unchanged.",
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(c, false),
                                      child: const Text('Cancel'),
                                    ),
                                    TextButton(
                                      onPressed: () => Navigator.pop(c, true),
                                      child: const Text('Remove'),
                                    ),
                                  ],
                                ),
                              );
                              if (yes != true || !mounted) {
                                return;
                              }
                              await ActivityLedger(ref.read(databaseProvider))
                                  .remove(
                                    r['id'],
                                    r['completed_utc'],
                                    ref.read(clockProvider)(),
                                  );
                              if (mounted) {
                                ref.invalidate(archiveProvider);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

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
                return "${numberOf(list.length, 'activity', 'activities')} · ${numberOf(days.length, 'active day', 'active days')} · longest streak ${streak(days)} days\nDaily ${total('tasks')} · Weekly ${total('weekly')} · Savings contributions ${total('savings')} · Achievements ${list.where(achieved).length}\nConfirmations by time of day\n00–06h  ${times[0]}     06–12h  ${times[1]}\n12–18h  ${times[2]}     18–24h  ${times[3]}";
              }

              final header = <Widget>[
                const Brand(),
                Text('Life Archive', style: theme.headlineMedium),
                const SizedBox(height: 14),
                Card(
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Previous month',
                        onPressed: key == '0001-01'
                            ? null
                            : () => choose(
                                DateTime(selected.year, selected.month - 1),
                              ),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: TextButton(
                          onPressed: pick,
                          child: Text(
                            labels.formatMonthYear(selected),
                            textAlign: TextAlign.center,
                            style: theme.titleMedium,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Next month',
                        onPressed: key == today
                            ? null
                            : () => choose(
                                DateTime(selected.year, selected.month + 1),
                              ),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (n, title, icon, color) in [
                      (
                        rows.length,
                        rows.length == 1 ? 'activity' : 'activities',
                        Icons.calendar_today_outlined,
                        InkTone.peach,
                      ),
                      (
                        counts.length,
                        counts.length == 1 ? 'active day' : 'active days',
                        Icons.bolt_outlined,
                        InkTone.teal,
                      ),
                      (
                        streak(counts.keys),
                        'day streak',
                        Icons.local_fire_department_outlined,
                        InkTone.gold,
                      ),
                    ])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: panel([
                            Icon(icon, color: color),
                            Text('$n', style: theme.titleLarge),
                            Text(title, style: theme.bodySmall),
                          ]),
                        ),
                      ),
                  ],
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final s in {
                        'All',
                        'Tasks',
                        'Weekly goals',
                        'Savings',
                        'Goals',
                        'Milestones',
                        for (final r in all) r['category'] as String,
                      })
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(s),
                            selected: filter == s,
                            onSelected: (_) => setState(() => filter = s),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                panel([
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Monthly activity',
                          style: theme.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Select date',
                        onPressed: pick,
                        icon: const Icon(Icons.calendar_month_outlined),
                      ),
                    ],
                  ),
                  MonthMap(selected, now, counts, choose),
                ]),
                Text(
                  '${labels.formatMediumDate(selected)} · ${daily.length} ${daily.length == 1 ? 'activity' : 'activities'}',
                  style: theme.titleMedium,
                ),
                const SizedBox(height: 8),
              ];
              final foot = <Widget>[
                Row(
                  children: [
                    Expanded(
                      child: Text('Milestones', style: theme.titleLarge),
                    ),
                    Plus('Add milestone', () => addMilestone(context, ref)),
                  ],
                ),
                if (goals.isEmpty) const Text('No milestones yet.'),
                for (final goal in goals.take(2)) entry(goal, milestone: true),
                if (goals.length > 2)
                  TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => Scaffold(
                          appBar: AppBar(title: const Text('All milestones')),
                          body: SafeArea(
                            child: ListView.builder(
                              itemCount: goals.length,
                              itemBuilder: (_, i) =>
                                  entry(goals[i], milestone: true),
                            ),
                          ),
                        ),
                      ),
                    ),
                    child: Text('All milestones (${goals.length})'),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Personal collections',
                        style: theme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Search all collections',
                      onPressed: () => open('All'),
                      icon: const Icon(Icons.search),
                    ),
                  ],
                ),
                LayoutBuilder(
                  builder: (c, b) {
                    final width =
                        b.maxWidth < MediaQuery.textScalerOf(c).scale(14) * 22
                        ? b.maxWidth
                        : (b.maxWidth - 8) / 2;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final k in [...kinds, 'Private'])
                          SizedBox(
                            width: width,
                            child: CollectionCard(
                              k,
                              k == 'Private' ? null : () => open(k),
                              collectionCounts == null
                                  ? null
                                  : collectionCounts[k] ?? 0,
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                Card(
                  child: ExpansionTile(
                    title: const Text('Monthly archive'),
                    children: [
                      if (history.isEmpty) const Text('No earlier activity.'),
                      for (final m in history)
                        ListTile(
                          title: Text(
                            labels.formatMonthYear(DateTime.parse('$m-01')),
                          ),
                          subtitle: Text(
                            "${numberOf(months[m]!.length, 'activity', 'activities')} · ${numberOf(months[m]!.map((e) => e['completion_date']).toSet().length, 'active day', 'active days')}",
                          ),
                          onTap: () =>
                              choose(DateTime.parse('$m-01'), top: true),
                        ),
                    ],
                  ),
                ),
                Card(
                  child: ExpansionTile(
                    title: Text('Statistics · ${selected.year}'),
                    childrenPadding: const EdgeInsets.all(12),
                    children: [
                      Text(
                        '${labels.formatMonthYear(selected)}\n${stats(rows)}\n\nFull year\n${stats(annual)}',
                      ),
                      for (int m = 1; m <= 12; m++)
                        Text(
                          "${labels.formatMonthYear(DateTime(selected.year, m))} · ${months[monthKey(DateTime(selected.year, m))]?.length ?? 0}",
                        ),
                    ],
                  ),
                ),
              ];
              return ListView.builder(
                controller: scroll,
                padding: const EdgeInsets.all(16),
                itemCount: header.length + daily.length + foot.length,
                itemBuilder: (_, i) => i < header.length
                    ? header[i]
                    : i < header.length + daily.length
                    ? entry(daily[i - header.length])
                    : foot[i - header.length - daily.length],
              );
            },
          ),
    );
  }
}
