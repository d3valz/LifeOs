import '../db/life_database.dart';

/// Called inside the same transaction as the source update. The stable
/// occurrence identity is reused on recheck and retained on source deletion.
class ActivityLedger {
  final LifeDatabase db;
  ActivityLedger(this.db);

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
 offset_minutes=excluded.offset_minutes,zone_name=excluded.zone_name,status='active',revoked_utc=NULL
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
