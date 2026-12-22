import '../db/life_database.dart';

/// Called inside the same transaction as the source update. The stable
/// occurrence identity is reused on recheck and retained on source deletion.
class ActivityLedger {
  final LifeDatabase db;
  ActivityLedger(this.db);

  // Only today's task changes may revoke an unfinalized contribution.
  Future<void> revokeToday(String module, int id, DateTime now) =>
      db.customStatement(
        """
 UPDATE activity_records SET status='revoked',revoked_utc=?
 WHERE source_module=? AND entity_id=? AND completion_date=? AND status='active' AND finalized=0
 """,
        [
          now.microsecondsSinceEpoch,
          module,
          id.toString(),
          now.toIso8601String().substring(0, 10),
        ],
      );
  Future<void> finalize(DateTime now) => db.transaction(() async {
    final day = now.toIso8601String().substring(0, 10);
    // Legacy same-day deletions predate atomic revocation. Never infer past invalidity.
    for (final (module, table) in [
      ('tasks', 'tasks'),
      ('weekly', 'weekly_tasks'),
    ]) {
      await db.customStatement(
        """
 UPDATE activity_records SET status='revoked',revoked_utc=? WHERE status='active' AND finalized=0 AND source_module=? AND completion_date=?
 AND EXISTS(SELECT 1 FROM $table t WHERE t.id=activity_records.entity_id AND (t.deleted_utc IS NOT NULL OR t.completed_utc IS NULL))
 """,
        [now.microsecondsSinceEpoch, module, day],
      );
    }
    await db.customStatement(
      "UPDATE activity_records SET finalized=1 WHERE source_module IN ('weekly','tasks') AND status='active' AND finalized=0 AND completion_date<?",
      [day],
    );
  });
  Future<void> remove(int id, int stamp, DateTime now) => db.customStatement(
    "UPDATE activity_records SET removed_utc=? WHERE id=? AND completed_utc=? AND status='active' AND removed_utc IS NULL",
    [now.microsecondsSinceEpoch, id, stamp],
  );

  Future<void> record({
    required String module,
    required String entity,
    required String occurrence,
    required String category,
    required String title,
    required String scheduled,
    required DateTime confirmed,
  }) => db.customStatement(
    """
 INSERT INTO activity_records(source_module,entity_id,occurrence_key,category,
 title_snapshot,scheduled_date,completed_utc,completion_date,offset_minutes,zone_name,status)
 VALUES(?,?,?,?,?,?,?,?,?,?,'active')
 ON CONFLICT(source_module,entity_id,occurrence_key) DO UPDATE SET
 title_snapshot=excluded.title_snapshot, scheduled_date=excluded.scheduled_date,
 completed_utc=excluded.completed_utc,completion_date=excluded.completion_date,
 offset_minutes=excluded.offset_minutes,zone_name=excluded.zone_name,status='active',revoked_utc=NULL,removed_utc=NULL,finalized=0
 WHERE activity_records.status='revoked'
 """,
    [
      module,
      entity,
      occurrence,
      category,
      title,
      scheduled,
      confirmed.microsecondsSinceEpoch,
      confirmed.toIso8601String().substring(0, 10),
      confirmed.timeZoneOffset.inMinutes,
      confirmed.timeZoneName,
    ],
  );

  Future<void> revoke(
    String module,
    String entity,
    String occurrence,
    DateTime at,
  ) => db.customStatement(
    """UPDATE activity_records SET status='revoked',revoked_utc=?
 WHERE source_module=? AND entity_id=? AND occurrence_key=? AND status='active'""",
    [at.microsecondsSinceEpoch, module, entity, occurrence],
  );
}
