import 'package:drift/drift.dart';

Future<void> installV5(GeneratedDatabase db) async {
  await db.customStatement('''CREATE TABLE accounts (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE UNIQUE CHECK(length(trim(name))>0),
 icon INTEGER NOT NULL CHECK(icon>=0), sort_order INTEGER NOT NULL,
 archived INTEGER NOT NULL DEFAULT 0 CHECK(archived IN (0,1)), created_utc INTEGER NOT NULL
)''');
  await db.customStatement(
    '''INSERT INTO accounts(name,icon,sort_order,created_utc) VALUES
 ('Online Bank',0,0,unixepoch()*1000000),('Bank',1,1,unixepoch()*1000000),('Cash',2,2,unixepoch()*1000000)''',
  );
  await db.customStatement('''CREATE TABLE receivables (
 id INTEGER PRIMARY KEY, title TEXT NOT NULL CHECK(length(trim(title))>0),
 expected INTEGER NOT NULL CHECK(typeof(expected)='integer' AND expected>0),
 description TEXT NOT NULL, payer TEXT NOT NULL, expected_day TEXT,
 created_utc INTEGER NOT NULL, updated_utc INTEGER NOT NULL, cancelled_utc INTEGER
)''');
  await db.customStatement('''CREATE TABLE finance_operations (
 operation_key TEXT PRIMARY KEY NOT NULL CHECK(length(operation_key)>0), recorded_utc INTEGER NOT NULL
)''');
  await db.customStatement('''CREATE TABLE finance_entries (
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
)''');
  await db.customStatement(
    '''CREATE INDEX finance_day ON finance_entries(local_day,effective_utc)''',
  );
  await db.customStatement(
    '''CREATE INDEX finance_debit ON finance_entries(debit)''',
  );
  await db.customStatement(
    '''CREATE INDEX finance_credit ON finance_entries(credit)''',
  );
  await db.customStatement(
    '''CREATE INDEX finance_receivable ON finance_entries(receivable)''',
  );
  await db.customStatement(
    '''CREATE UNIQUE INDEX finance_operation_entry ON finance_entries(operation_key,(kind='reversal'))''',
  );
  await db.customStatement(
    '''CREATE UNIQUE INDEX one_opening ON finance_entries(credit) WHERE kind='opening' AND replacement_of IS NULL;''',
  );
}
