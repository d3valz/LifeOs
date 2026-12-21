import 'package:drift/drift.dart';

Future<void> installV4(GeneratedDatabase db) async {
  await db.customStatement('''CREATE TABLE events (
 id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL CHECK(length(trim(title))>0),
 day TEXT NOT NULL, minute INTEGER CHECK(minute BETWEEN 0 AND 1439),
 description TEXT NOT NULL, pinned INTEGER NOT NULL CHECK(pinned IN (0,1))
)''');
  await db.customStatement('''CREATE INDEX events_day ON events(day,minute)''');
  await db.customStatement('''CREATE TABLE weekly_tasks (
 id INTEGER PRIMARY KEY, week TEXT NOT NULL, title TEXT NOT NULL CHECK(length(trim(title))>0),
 description TEXT NOT NULL, repeat INTEGER NOT NULL CHECK(repeat IN (0,1)),
 series_id INTEGER REFERENCES weekly_tasks(id), source_id INTEGER REFERENCES weekly_tasks(id),
 created_utc INTEGER NOT NULL, completed_utc INTEGER, completed_date TEXT, offset_minutes INTEGER,
 revision INTEGER NOT NULL DEFAULT 0, deleted_utc INTEGER,
 UNIQUE(week,series_id), UNIQUE(week,source_id)
)''');
  await db.customStatement('''CREATE TABLE weekly_summaries (
 week TEXT PRIMARY KEY, assigned INTEGER NOT NULL CHECK(assigned>0),
 completed INTEGER NOT NULL CHECK(completed BETWEEN 0 AND assigned), finalized_utc INTEGER NOT NULL
);''');
}

Future<void> installV3(GeneratedDatabase db) =>
    db.customStatement('''CREATE TABLE preferences (
  key TEXT PRIMARY KEY NOT NULL,
  value TEXT NOT NULL CHECK(length(trim(value)) > 0)
);''');

Future<void> installV2(GeneratedDatabase db) async {
  await db.transaction(() async {
    await db.customStatement('''CREATE TABLE tasks (
 id INTEGER PRIMARY KEY, title TEXT NOT NULL CHECK(length(trim(title))>0),
 description TEXT NOT NULL, priority TEXT NOT NULL CHECK(priority IN ('Low','Normal','High')),
 scheduled_date TEXT NOT NULL, minute INTEGER CHECK(minute BETWEEN 0 AND 1439),
 created_utc INTEGER NOT NULL, updated_utc INTEGER NOT NULL, completed_utc INTEGER,
 completed_date TEXT, offset_minutes INTEGER, deleted_utc INTEGER,
 source_id INTEGER REFERENCES tasks(id), recovered_for TEXT, revision INTEGER NOT NULL DEFAULT 0,
 UNIQUE(source_id,recovered_for), UNIQUE(source_id,scheduled_date)
)''');
    await db.customStatement(
      '''CREATE INDEX tasks_day ON tasks(scheduled_date,deleted_utc)''',
    );
    await db.customStatement('''CREATE TABLE daily_summaries (
 day TEXT PRIMARY KEY, assigned INTEGER NOT NULL CHECK(assigned>=0),
 completed INTEGER NOT NULL CHECK(completed BETWEEN 0 AND assigned), finalized_utc INTEGER NOT NULL
)''');
    await db.customStatement('''CREATE TABLE activity_records (
 id INTEGER PRIMARY KEY, source_module TEXT NOT NULL, entity_id TEXT NOT NULL,
 occurrence_key TEXT NOT NULL, category TEXT NOT NULL, title_snapshot TEXT NOT NULL,
 scheduled_date TEXT, completed_utc INTEGER NOT NULL, completion_date TEXT NOT NULL,
 offset_minutes INTEGER NOT NULL, zone_name TEXT NOT NULL,
 status TEXT NOT NULL CHECK(status IN ('active','revoked')), revoked_utc INTEGER,
 UNIQUE(source_module,entity_id,occurrence_key)
)''');
    await db.customStatement(
      '''CREATE INDEX activity_day ON activity_records(completion_date,category,status);''',
    );
  });
}
