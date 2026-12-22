CREATE TABLE tasks (
 id INTEGER PRIMARY KEY, title TEXT NOT NULL CHECK(length(trim(title))>0),
 description TEXT NOT NULL, priority TEXT NOT NULL CHECK(priority IN ('Low','Normal','High')),
 scheduled_date TEXT NOT NULL, minute INTEGER CHECK(minute BETWEEN 0 AND 1439),
 created_utc INTEGER NOT NULL, updated_utc INTEGER NOT NULL, completed_utc INTEGER,
 completed_date TEXT, offset_minutes INTEGER, deleted_utc INTEGER,
 source_id INTEGER REFERENCES tasks(id), recovered_for TEXT, revision INTEGER NOT NULL DEFAULT 0,
 UNIQUE(source_id,recovered_for), UNIQUE(source_id,scheduled_date)
);
CREATE INDEX tasks_day ON tasks(scheduled_date,deleted_utc);
CREATE TABLE daily_summaries (
 day TEXT PRIMARY KEY, assigned INTEGER NOT NULL CHECK(assigned>=0),
 completed INTEGER NOT NULL CHECK(completed BETWEEN 0 AND assigned), finalized_utc INTEGER NOT NULL
);
CREATE TABLE activity_records (
 id INTEGER PRIMARY KEY, source_module TEXT NOT NULL, entity_id TEXT NOT NULL,
 occurrence_key TEXT NOT NULL, category TEXT NOT NULL, title_snapshot TEXT NOT NULL,
 scheduled_date TEXT, completed_utc INTEGER NOT NULL, completion_date TEXT NOT NULL,
 offset_minutes INTEGER NOT NULL, zone_name TEXT NOT NULL,
 status TEXT NOT NULL CHECK(status IN ('active','revoked')), revoked_utc INTEGER,
 UNIQUE(source_module,entity_id,occurrence_key)
);
CREATE INDEX activity_day ON activity_records(completion_date,category,status);
CREATE TABLE preferences (
  key TEXT PRIMARY KEY NOT NULL,
  value TEXT NOT NULL CHECK(length(trim(value)) > 0)
);
CREATE TABLE events (
 id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL CHECK(length(trim(title))>0),
 day TEXT NOT NULL, minute INTEGER CHECK(minute BETWEEN 0 AND 1439),
 description TEXT NOT NULL, pinned INTEGER NOT NULL CHECK(pinned IN (0,1))
);
CREATE INDEX events_day ON events(day,minute);
CREATE TABLE weekly_tasks (
 id INTEGER PRIMARY KEY, week TEXT NOT NULL, title TEXT NOT NULL CHECK(length(trim(title))>0),
 description TEXT NOT NULL, repeat INTEGER NOT NULL CHECK(repeat IN (0,1)),
 series_id INTEGER REFERENCES weekly_tasks(id), source_id INTEGER REFERENCES weekly_tasks(id),
 created_utc INTEGER NOT NULL, completed_utc INTEGER, completed_date TEXT, offset_minutes INTEGER,
 revision INTEGER NOT NULL DEFAULT 0, deleted_utc INTEGER,
 UNIQUE(week,series_id), UNIQUE(week,source_id)
);
CREATE TABLE weekly_summaries (
 week TEXT PRIMARY KEY, assigned INTEGER NOT NULL CHECK(assigned>0),
 completed INTEGER NOT NULL CHECK(completed BETWEEN 0 AND assigned), finalized_utc INTEGER NOT NULL
);
CREATE TABLE accounts (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE UNIQUE CHECK(length(trim(name))>0),
 icon INTEGER NOT NULL CHECK(icon>=0), sort_order INTEGER NOT NULL,
 archived INTEGER NOT NULL DEFAULT 0 CHECK(archived IN (0,1)), created_utc INTEGER NOT NULL
);
INSERT INTO accounts(name,icon,sort_order,created_utc) VALUES
 ('Online Bank',0,0,unixepoch()*1000000),('Bank',1,1,unixepoch()*1000000),('Cash',2,2,unixepoch()*1000000);
CREATE TABLE receivables (
 id INTEGER PRIMARY KEY, title TEXT NOT NULL CHECK(length(trim(title))>0),
 expected INTEGER NOT NULL CHECK(typeof(expected)='integer' AND expected>0),
 description TEXT NOT NULL, payer TEXT NOT NULL, expected_day TEXT,
 created_utc INTEGER NOT NULL, updated_utc INTEGER NOT NULL, cancelled_utc INTEGER
);
CREATE TABLE finance_operations (
 operation_key TEXT PRIMARY KEY NOT NULL CHECK(length(operation_key)>0), recorded_utc INTEGER NOT NULL
);
CREATE TABLE finance_entries (
 id INTEGER PRIMARY KEY, kind TEXT NOT NULL CHECK(kind IN ('opening','income','expense','transfer','adjustment','receipt','reversal')),
 amount INTEGER NOT NULL CHECK(typeof(amount)='integer' AND amount>0),
 debit INTEGER REFERENCES accounts(id), credit INTEGER REFERENCES accounts(id),
 title TEXT NOT NULL CHECK(length(trim(title))>0), notes TEXT NOT NULL,
 effective_utc INTEGER NOT NULL, local_day TEXT NOT NULL, offset_minutes INTEGER NOT NULL,
 recorded_utc INTEGER NOT NULL, receivable INTEGER REFERENCES receivables(id),
 prior INTEGER, target INTEGER, reversal_of INTEGER UNIQUE REFERENCES finance_entries(id),
 replacement_of INTEGER UNIQUE REFERENCES finance_entries(id),
 operation_key TEXT NOT NULL REFERENCES finance_operations(operation_key),
 CHECK(debit IS NOT credit),
 CHECK((kind='transfer' AND debit IS NOT NULL AND credit IS NOT NULL)
    OR (kind IN ('opening','income','receipt') AND debit IS NULL AND credit IS NOT NULL)
    OR (kind='expense' AND debit IS NOT NULL AND credit IS NULL)
    OR (kind='adjustment' AND (debit IS NULL OR credit IS NULL)) OR kind='reversal'),
 CHECK((kind='reversal')=(reversal_of IS NOT NULL)),
 CHECK(kind='reversal' OR (kind='receipt')=(receivable IS NOT NULL)),
 CHECK(kind!='adjustment' OR (typeof(prior)='integer' AND typeof(target)='integer'
   AND prior>=0 AND target>=0 AND target-prior=CASE WHEN credit IS NULL THEN -amount ELSE amount END))
);
CREATE INDEX finance_day ON finance_entries(local_day,effective_utc);
CREATE INDEX finance_debit ON finance_entries(debit);
CREATE INDEX finance_credit ON finance_entries(credit);
CREATE INDEX finance_receivable ON finance_entries(receivable);
CREATE UNIQUE INDEX finance_operation_entry ON finance_entries(operation_key,(kind='reversal'));
CREATE UNIQUE INDEX one_opening ON finance_entries(credit) WHERE kind='opening' AND replacement_of IS NULL;
CREATE TABLE allowance_rules (
 effective_day TEXT PRIMARY KEY NOT NULL, weekday_mask INTEGER NOT NULL CHECK(weekday_mask BETWEEN 0 AND 127),
 amount INTEGER NOT NULL CHECK(typeof(amount)='integer' AND amount>0), term_start TEXT, term_end TEXT
);
INSERT INTO allowance_rules(effective_day,weekday_mask,amount) VALUES('0001-01-01',23,30000);
CREATE TABLE allowance_exceptions (
 day TEXT PRIMARY KEY NOT NULL, amount INTEGER NOT NULL CHECK(typeof(amount)='integer' AND amount>=0),
 reason TEXT NOT NULL, note TEXT NOT NULL
);
CREATE TABLE allowance_links (
 entry_id INTEGER PRIMARY KEY REFERENCES finance_entries(id), day TEXT NOT NULL,
 expected INTEGER NOT NULL CHECK(expected>0), rate INTEGER CHECK(rate BETWEEN 0 AND 100),
 active INTEGER NOT NULL DEFAULT 1 CHECK(active IN (0,1)), saving INTEGER CHECK(saving>=0), CHECK((rate IS NULL)=(saving IS NULL))
);
CREATE INDEX allowance_day ON allowance_links(day);
CREATE UNIQUE INDEX unique_receipt ON allowance_links(day) WHERE rate IS NOT NULL AND active=1;
CREATE TABLE savings_goals (
 id INTEGER PRIMARY KEY, title TEXT NOT NULL CHECK(length(trim(title))>0),
 target INTEGER NOT NULL CHECK(typeof(target)='integer' AND target>0), deadline TEXT,
 created_utc INTEGER NOT NULL
);
CREATE TABLE reserve_movements (
 id INTEGER PRIMARY KEY, goal_id INTEGER NOT NULL REFERENCES savings_goals(id),
 account_id INTEGER NOT NULL REFERENCES accounts(id), amount INTEGER NOT NULL CHECK(typeof(amount)='integer' AND amount!=0),
 allowance_day TEXT, original_id INTEGER REFERENCES reserve_movements(id),
 undo INTEGER NOT NULL DEFAULT 0 CHECK(undo IN (0,1)), confirmed_utc INTEGER NOT NULL, local_day TEXT NOT NULL,
 offset_minutes INTEGER NOT NULL, operation_key TEXT NOT NULL UNIQUE REFERENCES finance_operations(operation_key),
 CHECK((amount>0 AND original_id IS NULL AND undo=0) OR (amount<0 AND original_id IS NOT NULL))
);
CREATE INDEX reserve_account ON reserve_movements(account_id,goal_id);
ALTER TABLE activity_records ADD COLUMN achieved_goal_id INTEGER REFERENCES savings_goals(id);
CREATE UNIQUE INDEX active_goal_activity ON activity_records(achieved_goal_id) WHERE achieved_goal_id IS NOT NULL;
CREATE TABLE savings_milestones (
 activity_id INTEGER PRIMARY KEY REFERENCES activity_records(id), goal_id INTEGER NOT NULL REFERENCES savings_goals(id),
 reached_utc INTEGER NOT NULL, revoked_utc INTEGER
);
CREATE UNIQUE INDEX active_milestone ON savings_milestones(goal_id) WHERE revoked_utc IS NULL;
ALTER TABLE savings_goals ADD COLUMN description TEXT NOT NULL DEFAULT '';
ALTER TABLE savings_goals ADD COLUMN icon TEXT NOT NULL DEFAULT '';
CREATE TABLE vault_items(
id INTEGER PRIMARY KEY, kind TEXT NOT NULL,title TEXT NOT NULL, body TEXT NOT NULL, day TEXT NOT NULL,
folder TEXT NOT NULL DEFAULT '', tags TEXT NOT NULL DEFAULT '', pinned INTEGER NOT NULL DEFAULT 0,
extra TEXT NOT NULL DEFAULT '{}', file BLOB, mime TEXT, deleted INTEGER NOT NULL DEFAULT 0);
CREATE UNIQUE INDEX unique_milestone ON vault_items(day,lower(trim(title))) WHERE kind='Milestone';
ALTER TABLE vault_items ADD COLUMN receipt INTEGER REFERENCES finance_entries(id);
CREATE TABLE conversions(item INTEGER NOT NULL REFERENCES vault_items(id),label TEXT NOT NULL,task INTEGER REFERENCES tasks(id),objective INTEGER REFERENCES weekly_tasks(id),CHECK((task IS NULL)!=(objective IS NULL)),UNIQUE(item,label,task),UNIQUE(item,label,objective));
CREATE UNIQUE INDEX conversion_once ON conversions(item,label,(task IS NULL));
ALTER TABLE tasks ADD COLUMN category TEXT CHECK(category IN ('Personal','Academic','House-work'));
ALTER TABLE weekly_tasks ADD COLUMN category TEXT CHECK(category IN ('Personal','Academic','House-work'));
ALTER TABLE events ADD COLUMN category TEXT CHECK(category IN ('Personal','Academic','House-work'));
ALTER TABLE events ADD COLUMN accent INTEGER CHECK(accent BETWEEN 0 AND 5);
ALTER TABLE activity_records ADD COLUMN finalized INTEGER NOT NULL DEFAULT 0 CHECK(finalized IN(0,1));
ALTER TABLE activity_records ADD COLUMN removed_utc INTEGER;
CREATE TABLE spending_plans(
 id INTEGER PRIMARY KEY AUTOINCREMENT,title TEXT NOT NULL CHECK(length(trim(title))>0),
 price INTEGER NOT NULL CHECK(typeof(price)='integer' AND price BETWEEN 1 AND 9000000000000000),
 description TEXT NOT NULL,due TEXT,preferred INTEGER REFERENCES accounts(id),
 status TEXT NOT NULL CHECK(status IN ('Planned','Ordered','Cancelled','Paid')),
 selected INTEGER NOT NULL DEFAULT 1 CHECK(selected IN (0,1)),revision INTEGER NOT NULL DEFAULT 0,
 deleted INTEGER NOT NULL DEFAULT 0 CHECK(deleted IN (0,1)));
CREATE TABLE plan_payments(
 entry INTEGER PRIMARY KEY REFERENCES finance_entries(id),plan INTEGER NOT NULL REFERENCES spending_plans(id),
 prior TEXT NOT NULL CHECK(prior IN ('Planned','Ordered')),active INTEGER NOT NULL DEFAULT 1 CHECK(active IN(0,1)));
CREATE UNIQUE INDEX one_payment ON plan_payments(plan) WHERE active=1;
PRAGMA user_version = 11;