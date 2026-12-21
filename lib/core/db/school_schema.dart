import 'package:drift/drift.dart';

Future<void> installV6(GeneratedDatabase db) async {
  await db.customStatement('''CREATE TABLE allowance_rules (
 effective_day TEXT PRIMARY KEY NOT NULL, weekday_mask INTEGER NOT NULL CHECK(weekday_mask BETWEEN 0 AND 127),
 amount INTEGER NOT NULL CHECK(typeof(amount)='integer' AND amount>0), term_start TEXT, term_end TEXT
)''');
  await db.customStatement(
    '''INSERT INTO allowance_rules(effective_day,weekday_mask,amount) VALUES('0001-01-01',23,30000)''',
  );
  await db.customStatement('''CREATE TABLE allowance_exceptions (
 day TEXT PRIMARY KEY NOT NULL, amount INTEGER NOT NULL CHECK(typeof(amount)='integer' AND amount>=0),
 reason TEXT NOT NULL, note TEXT NOT NULL
)''');
  await db.customStatement('''CREATE TABLE allowance_links (
 entry_id INTEGER PRIMARY KEY REFERENCES finance_entries(id), day TEXT NOT NULL,
 expected INTEGER NOT NULL CHECK(expected>0), rate INTEGER CHECK(rate BETWEEN 0 AND 100),
 active INTEGER NOT NULL DEFAULT 1 CHECK(active IN (0,1)), saving INTEGER CHECK(saving>=0), CHECK((rate IS NULL)=(saving IS NULL))
)''');
  await db.customStatement(
    '''CREATE INDEX allowance_day ON allowance_links(day)''',
  );
  await db.customStatement(
    '''CREATE UNIQUE INDEX unique_receipt ON allowance_links(day) WHERE rate IS NOT NULL AND active=1''',
  );
  await db.customStatement('''CREATE TABLE savings_goals (
 id INTEGER PRIMARY KEY, title TEXT NOT NULL CHECK(length(trim(title))>0),
 target INTEGER NOT NULL CHECK(typeof(target)='integer' AND target>0), deadline TEXT,
 created_utc INTEGER NOT NULL
)''');
  await db.customStatement('''CREATE TABLE reserve_movements (
 id INTEGER PRIMARY KEY, goal_id INTEGER NOT NULL REFERENCES savings_goals(id),
 account_id INTEGER NOT NULL REFERENCES accounts(id), amount INTEGER NOT NULL CHECK(typeof(amount)='integer' AND amount!=0),
 allowance_day TEXT, original_id INTEGER REFERENCES reserve_movements(id),
 undo INTEGER NOT NULL DEFAULT 0 CHECK(undo IN (0,1)), confirmed_utc INTEGER NOT NULL, local_day TEXT NOT NULL,
 offset_minutes INTEGER NOT NULL, operation_key TEXT NOT NULL UNIQUE REFERENCES finance_operations(operation_key),
 CHECK((amount>0 AND original_id IS NULL AND undo=0) OR (amount<0 AND original_id IS NOT NULL))
)''');
  await db.customStatement(
    '''CREATE INDEX reserve_account ON reserve_movements(account_id,goal_id)''',
  );
  await db.customStatement(
    '''ALTER TABLE activity_records ADD COLUMN achieved_goal_id INTEGER REFERENCES savings_goals(id)''',
  );
  await db.customStatement(
    '''CREATE UNIQUE INDEX active_goal_activity ON activity_records(achieved_goal_id) WHERE achieved_goal_id IS NOT NULL''',
  );
  await db.customStatement('''CREATE TABLE savings_milestones (
 activity_id INTEGER PRIMARY KEY REFERENCES activity_records(id), goal_id INTEGER NOT NULL REFERENCES savings_goals(id),
 reached_utc INTEGER NOT NULL, revoked_utc INTEGER
)''');
  await db.customStatement(
    '''CREATE UNIQUE INDEX active_milestone ON savings_milestones(goal_id) WHERE revoked_utc IS NULL;''',
  );
}
