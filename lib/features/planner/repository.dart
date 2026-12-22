import 'package:drift/drift.dart';

import '../../core/activity/ledger.dart';
import '../../core/clock.dart';
import '../../core/db/life_database.dart';
import '../home/tasks.dart';

DateTime monday(DateTime date) => shift(date, 1 - date.weekday);
int daysUntil(DateTime date, DateTime now) => DateTime.utc(
  date.year,
  date.month,
  date.day,
).difference(DateTime.utc(now.year, now.month, now.day)).inDays;

class Event {
  final int id;
  final String title, description, day;
  final int? minute;
  final bool pinned;
  final String? category;
  final int? accent;
  Event(QueryRow r)
    : id = r.read('id'),
      title = r.read('title'),
      description = r.read('description'),
      category = r.readNullable('category'),
      day = r.read('day'),
      minute = r.readNullable('minute'),
      accent = r.readNullable('accent'),
      pinned = r.read<int>('pinned') == 1;
}

class Objective {
  final int id, revision;
  final String title, description, week;
  final bool done, repeating, recovered;
  final String? category;
  Objective(QueryRow r)
    : id = r.read('id'),
      revision = r.read('revision'),
      title = r.read('title'),
      description = r.read('description'),
      category = r.readNullable('category'),
      week = r.read('week'),
      done = r.data['completed_utc'] != null,
      repeating = r.read<int>('repeat') == 1,
      recovered = r.read<int>('recovered') == 1;
}

typedef WeekView = ({
  String week,
  List<Objective> current,
  Map<String, Counts> history,
  List<Objective> past,
});

class PlannerRepository {
  final LifeDatabase db;
  final DeviceClock clock;
  PlannerRepository(this.db, this.clock);

  Future<List<Event>> allEvents() => db
      .customSelect(
        'SELECT * FROM events ORDER BY day DESC, minute DESC, id DESC',
      )
      .map(Event.new)
      .get();

  Future<List<Event>> events(String day) => db
      .customSelect(
        'SELECT * FROM events WHERE day=? ORDER BY minute IS NOT NULL,minute,id',
        variables: [Variable(day)],
      )
      .map(Event.new)
      .get();

  Future<List<Event>> pins(DateTime now) => db
      .customSelect(
        """
 SELECT * FROM events WHERE pinned=1 AND
 (day>? OR (day=? AND (minute IS NULL OR minute>=?)))
 ORDER BY day,minute IS NOT NULL,minute,id
 """,
        variables: [
          Variable(dayKey(now)),
          Variable(dayKey(now)),
          Variable(now.hour * 60 + now.minute),
        ],
      )
      .map(Event.new)
      .get();

  Future<void> saveEvent({
    Event? original,
    required String title,
    required String description,
    required DateTime day,
    int? minute,
    required bool pinned,
    int? accent,
    String? category,
  }) {
    final fields = [
      title.trim(),
      description.trim(),
      dayKey(day),
      minute,
      pinned ? 1 : 0,
      accent,
      category,
    ];
    if (original == null) {
      return db.customStatement(
        'INSERT INTO events(title,description,day,minute,pinned,accent,category) VALUES(?,?,?,?,?,?,?)',
        fields,
      );
    }
    return db.customStatement(
      'UPDATE events SET title=?,description=?,day=?,minute=?,pinned=?,accent=?,category=? WHERE id=?',
      [...fields, original.id],
    );
  }

  Future<void> pin(Event event) => db.customStatement(
    'UPDATE events SET pinned=? WHERE id=?',
    [event.pinned ? 0 : 1, event.id],
  );
  Future<void> deleteEvent(Event event) =>
      db.customStatement('DELETE FROM events WHERE id=?', [event.id]);

  // Expand only the last live version of each series. A stopped or deleted
  // occurrence still blocks regeneration from an earlier version.
  Future<void> _roll(String week, int stamp) async {
    await db.customStatement(
      """
 WITH RECURSIVE due(start,series,title,description,category) AS (
 SELECT date(w.week,'+7 days'),coalesce(w.series_id,w.id),w.title,w.description,w.category
 FROM weekly_tasks w WHERE w.repeat=1 AND w.deleted_utc IS NULL AND w.week<?
 AND NOT EXISTS(SELECT 1 FROM weekly_tasks n WHERE n.series_id=coalesce(w.series_id,w.id) AND n.week>w.week)
 UNION ALL SELECT date(start,'+7 days'),series,title,description,category FROM due WHERE start<?
 )
 INSERT INTO weekly_tasks(week,series_id,title,description,category,repeat,created_utc)
 SELECT start,series,title,description,category,1,? FROM due WHERE start<=?
 ON CONFLICT(week,series_id) DO NOTHING
 """,
      [week, week, stamp, week],
    );
    await db.customStatement(
      """
 INSERT INTO weekly_summaries(week,assigned,completed,finalized_utc)
 SELECT week,count(*),count(completed_utc),? FROM weekly_tasks
 WHERE week<? AND deleted_utc IS NULL AND week NOT IN (SELECT week FROM weekly_summaries)
 GROUP BY week ON CONFLICT(week) DO NOTHING
 """,
      [stamp, week],
    );
  }

  Future<WeekView> weeks() {
    final now = clock();
    final week = dayKey(monday(now));
    return db.transaction(() async {
      await _roll(week, now.microsecondsSinceEpoch);
      final rows = await db
          .customSelect(
            """
 SELECT w.*,EXISTS(SELECT 1 FROM weekly_tasks n WHERE n.week=?
 AND (n.source_id=w.id OR n.series_id=coalesce(w.series_id,w.id))) AS recovered
 FROM weekly_tasks w WHERE w.deleted_utc IS NULL AND w.week<=? ORDER BY w.week DESC,w.id
 """,
            variables: [Variable(week), Variable(week)],
          )
          .map(Objective.new)
          .get();
      final snapshots = await db
          .customSelect(
            'SELECT * FROM weekly_summaries WHERE week<? ORDER BY week DESC',
            variables: [Variable(week)],
          )
          .get();
      return (
        week: week,
        current: rows.where((o) => o.week == week).toList(),
        past: rows.where((o) => o.week != week).toList(),
        history: {
          for (final r in snapshots)
            r.read<String>('week'): Counts(
              r.read('completed'),
              r.read('assigned'),
            ),
        },
      );
    });
  }

  Future<void> _write(Future<void> Function(String, int, DateTime) action) {
    final now = clock();
    final week = dayKey(monday(now));
    final stamp = now.microsecondsSinceEpoch;
    return db.transaction(() async {
      await _roll(week, stamp);
      await action(week, stamp, now);
    });
  }

  Future<void> saveWeekly({
    Objective? original,
    required String title,
    required String description,
    required bool repeating,
    String? category,
  }) => _write((week, stamp, _) async {
    final fields = [
      title.trim(),
      description.trim(),
      category,
      repeating ? 1 : 0,
    ];
    if (original == null) {
      await db.customStatement(
        'INSERT INTO weekly_tasks(title,description,category,repeat,week,created_utc) VALUES(?,?,?,?,?,?)',
        [...fields, week, stamp],
      );
    } else {
      await db.customStatement(
        """UPDATE weekly_tasks SET title=?,description=?,category=?,repeat=?,revision=revision+1
 WHERE id=? AND revision=? AND week=? AND deleted_utc IS NULL""",
        [...fields, original.id, original.revision, week],
      );
      await _check();
    }
  });
  Future<void> _check() async {
    if ((await db.customSelect('SELECT changes() AS n').getSingle()).read<int>(
          'n',
        ) !=
        1) {
      throw StateError('Weekly task changed');
    }
  }

  Future<void> deleteWeekly(Objective o) => _write((week, stamp, now) async {
    await db.customStatement(
      'UPDATE weekly_tasks SET deleted_utc=? WHERE id=? AND revision=? AND week=? AND deleted_utc IS NULL',
      [stamp, o.id, o.revision, week],
    );
    await _check();
    await ActivityLedger(db).revokeToday('weekly', o.id, now);
  });

  Future<void> recover(Objective o) => _write((week, stamp, _) async {
    await db.customStatement(
      """
 INSERT INTO weekly_tasks(week,title,description,category,repeat,created_utc,source_id,series_id)
 SELECT ?,title,description,category,0,?,id,coalesce(series_id,id) FROM weekly_tasks
 WHERE id=? AND week<? AND completed_utc IS NULL AND deleted_utc IS NULL
 ON CONFLICT DO NOTHING
 """,
      [week, stamp, o.id, week],
    );
  });

  Future<void> complete(Objective o, bool done) =>
      _write((week, stamp, now) async {
        final changed = await db
            .customSelect(
              """
 UPDATE weekly_tasks SET completed_utc=?,completed_date=?,offset_minutes=?,revision=revision+1
 WHERE id=? AND week=? AND revision=? AND deleted_utc IS NULL AND (completed_utc IS NULL)=?
 RETURNING title
 """,
              variables: [
                Variable<int>(done ? stamp : null),
                Variable<String>(done ? dayKey(now) : null),
                Variable<int>(done ? now.timeZoneOffset.inMinutes : null),
                Variable(o.id),
                Variable(week),
                Variable(o.revision),
                Variable(done ? 1 : 0),
              ],
            )
            .get();
        if (changed.isEmpty) return;
        final ledger = ActivityLedger(db);
        if (done) {
          await ledger.record(
            module: 'weekly',
            entity: o.id.toString(),
            occurrence: week,
            category: 'Weekly goals',
            title: changed.single.read('title'),
            scheduled: week,
            confirmed: now,
          );
        } else {
          await ledger.revokeToday('weekly', o.id, now);
        }
      });
}
