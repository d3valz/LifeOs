import 'package:drift/drift.dart';

import '../../core/activity/ledger.dart';
import '../../core/clock.dart';
import '../../core/db/life_database.dart';

String dayKey(DateTime date) => date.toIso8601String().substring(0, 10);
DateTime shift(DateTime date, int days) =>
    DateTime(date.year, date.month, date.day + days);

class Counts {
  final int done, total;
  const Counts(this.done, this.total);
  int get percent => total == 0 ? 0 : (100 * done / total).round();
}

class TaskDraft {
  final String title, description, priority, day;
  final String? category;
  final int? minute;
  const TaskDraft(
    this.title,
    this.day, {
    this.description = '',
    this.priority = 'Normal',
    this.minute,
    this.category,
  });
}

class Task {
  final int id, revision;
  final TaskDraft draft;
  final bool done, recovered;
  Task(QueryRow row)
    : id = row.read('id'),
      revision = row.read('revision'),
      done = row.data['completed_utc'] != null,
      recovered = row.read<int>('recovered') == 1,
      draft = TaskDraft(
        row.read('title'),
        row.read('scheduled_date'),
        description: row.read('description'),
        priority: row.read('priority'),
        minute: row.readNullable('minute'),
        category: row.readNullable('category'),
      );
}

typedef Schedule = ({
  Map<String, Counts> stats,
  List<Task> tasks,
  List<Task> yesterday,
});

class TaskRepository {
  final LifeDatabase db;
  final DeviceClock clock;
  TaskRepository(this.db, this.clock);

  // Finalize all assigned dates missed during downtime before any mutation.
  // A missing summary denotes a day with no assignments.
  Future<void> _archive(DateTime now) => db.customStatement(
    """
 INSERT INTO daily_summaries(day,assigned,completed,finalized_utc)
 SELECT scheduled_date,count(*),count(completed_utc),? FROM tasks
 WHERE deleted_utc IS NULL AND scheduled_date < ?
 AND scheduled_date NOT IN (SELECT day FROM daily_summaries)
 GROUP BY scheduled_date ON CONFLICT(day) DO NOTHING
 """,
    [now.microsecondsSinceEpoch, dayKey(now)],
  );

  Future<List<Task>> _tasks(String date, String today) => db
      .customSelect(
        """
 SELECT t.*, EXISTS(SELECT 1 FROM tasks r WHERE r.source_id=t.id
 AND (r.recovered_for=? OR r.scheduled_date=?)) AS recovered
 FROM tasks t WHERE t.scheduled_date=? AND t.deleted_utc IS NULL
 ORDER BY minute IS NULL,minute,id
 """,
        variables: [Variable(today), Variable(today), Variable(date)],
      )
      .map(Task.new)
      .get();

  Future<Schedule> load(
    DateTime now, {
    String? selected,
    bool weekOnly = false,
  }) => db.transaction(() async {
    await _archive(now);
    final today = dayKey(now);
    final stats = <String, Counts>{};
    final rows = await db
        .customSelect(
          """
 SELECT day,assigned,completed FROM daily_summaries WHERE day < ?
 ${weekOnly ? 'AND day>=?' : ''}
 UNION ALL SELECT scheduled_date,count(*),count(completed_utc) FROM tasks
 WHERE deleted_utc IS NULL AND scheduled_date>=?
 ${weekOnly ? 'AND scheduled_date<?' : ''}
 GROUP BY scheduled_date ORDER BY 1 DESC
 """,
          variables: [
            Variable(today),
            if (weekOnly) Variable(dayKey(shift(now, 1 - now.weekday))),
            Variable(today),
            if (weekOnly) Variable(dayKey(shift(now, 8 - now.weekday))),
          ],
        )
        .get();
    for (final row in rows) {
      stats[row.read<String>('day')] = Counts(
        row.read('completed'),
        row.read('assigned'),
      );
    }
    return (
      stats: stats,
      tasks: await _tasks(selected ?? today, today),
      yesterday: selected == null
          ? await _tasks(dayKey(shift(now, -1)), today)
          : <Task>[],
    );
  });

  Future<void> save(TaskDraft draft, {Task? original}) {
    final now = clock();
    final stamp = now.microsecondsSinceEpoch;
    final today = dayKey(now);
    if (draft.title.trim().isEmpty ||
        dayKey(DateTime.parse(draft.day)) != draft.day) {
      throw ArgumentError('Invalid task or archived date');
    }
    return db.transaction(() async {
      await _archive(now);
      // An explicit retroactive assignment must not rewrite an empty day's plan.
      if (draft.day.compareTo(today) < 0) {
        await db.customStatement(
          'INSERT OR IGNORE INTO daily_summaries VALUES(?,0,0,?)',
          [draft.day, stamp],
        );
      }
      final fields = [
        draft.title.trim(),
        draft.description.trim(),
        draft.priority,
        draft.day,
        draft.minute,
        draft.category,
        stamp,
      ];
      if (original == null) {
        await db.customStatement(
          """INSERT INTO tasks(title,description,priority,scheduled_date,minute,category,updated_utc,created_utc)
 VALUES(?,?,?,?,?,?,?,?)""",
          [...fields, stamp],
        );
      } else {
        await db.customStatement(
          """UPDATE tasks SET title=?,description=?,priority=?,scheduled_date=?,minute=?,category=?,updated_utc=?,revision=revision+1
 WHERE id=? AND revision=? AND deleted_utc IS NULL""",
          [...fields, original.id, original.revision],
        );
        await _requireChange();
      }
    });
  }

  Future<void> _requireChange() async {
    if ((await db.customSelect('SELECT changes() AS affected').getSingle())
            .read<int>('affected') !=
        1) {
      throw StateError('Task changed');
    }
  }

  Future<void> delete(Task task) {
    final now = clock();
    return db.transaction(() async {
      await _archive(now);
      await db.customStatement(
        """UPDATE tasks SET deleted_utc=?,updated_utc=?,revision=revision+1
 WHERE id=? AND revision=? AND deleted_utc IS NULL""",
        [
          now.microsecondsSinceEpoch,
          now.microsecondsSinceEpoch,
          task.id,
          task.revision,
        ],
      );
      await _requireChange();
      await ActivityLedger(db).revokeToday('tasks', task.id, now);
    });
  }

  Future<void> recover(Task source) {
    final now = clock();
    final today = dayKey(now);
    return db.transaction(() async {
      await _archive(now);
      await db.customStatement(
        """INSERT INTO tasks(title,description,priority,minute,category,scheduled_date,created_utc,updated_utc,source_id,recovered_for)
 SELECT title,description,priority,minute,category,?,?,?,id,? FROM tasks
 WHERE id=? AND scheduled_date<? AND completed_utc IS NULL AND deleted_utc IS NULL
 ON CONFLICT DO NOTHING""",
        [
          today,
          now.microsecondsSinceEpoch,
          now.microsecondsSinceEpoch,
          today,
          source.id,
          today,
        ],
      );
    });
  }

  Future<void> setDone(Task task, bool done) {
    // Capture before waiting on SQLite, even when a transaction is queued.
    final now = clock();
    final stamp = now.microsecondsSinceEpoch;
    return db.transaction(() async {
      await _archive(now);
      final rows = await db
          .customSelect(
            """UPDATE tasks SET completed_utc=?,completed_date=?,offset_minutes=?,
 updated_utc=?,revision=revision+1 WHERE id=? AND revision=? AND deleted_utc IS NULL
 AND (completed_utc IS NULL)=? RETURNING title,scheduled_date""",
            variables: [
              Variable<int>(done ? stamp : null),
              Variable<String>(done ? dayKey(now) : null),
              Variable<int>(done ? now.timeZoneOffset.inMinutes : null),
              Variable(stamp),
              Variable(task.id),
              Variable(task.revision),
              Variable(done ? 1 : 0),
            ],
          )
          .get();
      if (rows.isEmpty) return;
      final ledger = ActivityLedger(db);
      if (done) {
        await ledger.record(
          module: 'tasks',
          entity: task.id.toString(),
          occurrence: 'completion',
          category: 'Tasks',
          title: rows.single.read('title'),
          scheduled: rows.single.read('scheduled_date'),
          confirmed: now,
        );
      } else {
        await ledger.revokeToday('tasks', task.id, now);
      }
    });
  }
}
