part of 'repository.dart';

extension SchoolOperations on FinanceRepository {
  Future<void> configureSchool(
    String key, {
    required int mask,
    required int amount,
    required int rate,
    DateTime? start,
    DateTime? end,
  }) => _write(key, (f, now) async {
    require(mask >= 0 && mask <= 127, 'Invalid schedule.');
    require(amount > 0 && amount <= maxCentavos, 'Enter a positive allowance.');
    require(
      rate >= 0 && rate <= 100,
      'Choose a savings percentage from 0 to 100.',
    );
    require(
      start == null || end == null || !end.isBefore(start),
      'Term ends before it starts.',
    );
    await db.customStatement(
      """
 INSERT INTO allowance_rules(effective_day,weekday_mask,amount,term_start,term_end) VALUES(?,?,?,?,?)
 ON CONFLICT(effective_day) DO UPDATE SET weekday_mask=excluded.weekday_mask,
 amount=excluded.amount,term_start=excluded.term_start,term_end=excluded.term_end
 """,
      [
        schoolDay(now),
        mask,
        amount,
        start == null ? null : schoolDay(start),
        end == null ? null : schoolDay(end),
      ],
    );
    await db.customStatement(
      """INSERT INTO preferences(key,value) VALUES('saving_percent',?)
 ON CONFLICT(key) DO UPDATE SET value=excluded.value""",
      [rate.toString()],
    );
  });

  Future<void> split(String key, int rate) => _write(key, (f, now) async {
    require(rate >= 0 && rate <= 100, 'Choose a percentage.');
    await db.customStatement(
      "INSERT OR REPLACE INTO preferences(key,value) VALUES('saving_percent',?)",
      [rate.toString()],
    );
  });
  Future<void> exception(
    String key,
    DateTime date, {
    int? amount,
    String reason = '',
    String note = '',
  }) => _write(key, (f, now) async {
    final day = schoolDay(date);
    require(
      !f.school.allocations.containsKey(day),
      'Reverse the confirmed receipt before changing its schedule.',
    );
    if (amount == null) {
      await db.customStatement('DELETE FROM allowance_exceptions WHERE day=?', [
        day,
      ]);
      return;
    }
    require(
      amount >= 0 && amount <= maxCentavos && reason.trim().isNotEmpty,
      'Check the amount and exception reason.',
    );
    await db.customStatement(
      """INSERT INTO allowance_exceptions(day,amount,reason,note) VALUES(?,?,?,?)
 ON CONFLICT(day) DO UPDATE SET amount=excluded.amount,reason=excluded.reason,note=excluded.note""",
      [day, amount, reason.trim(), note.trim()],
    );
  });

  Future<void> _link(
    String key,
    String day,
    int expected,
    int amount,
    int? rate,
  ) => db.customStatement(
    """
 INSERT INTO allowance_links(entry_id,day,expected,rate,saving)
 VALUES((SELECT id FROM finance_entries WHERE operation_key=? AND kind!='reversal'),?,?,?,?)
 """,
    [key, day, expected, rate, rate == null ? null : savingShare(amount, rate)],
  );

  Future<void> receiveAllowance(
    String key,
    DateTime date,
    int amount,
    int account, {
    int? previewRate,
    int? goal,
  }) => _write(key, (f, now) async {
    final day = schoolDay(date);
    final rate = f.school.rate;
    if (rate == null) throw const FinanceError('Choose a savings split first.');
    require(
      previewRate == null || rate == previewRate,
      'The split changed. Reopen this receipt.',
    );
    require(
      day.compareTo(schoolDay(now)) <= 0,
      'Future allowance cannot be confirmed.',
    );
    require(
      !f.school.allocations.containsKey(day),
      'Already received for this date.',
    );
    final expected = f.school.expected(date);
    require(expected > 0, 'Set a positive expectation for this day first.');
    await _post(
      key,
      Posting(Kind.income, amount, 'School allowance · $day', credit: account),
      f,
      now,
    );
    await _link(key, day, expected, amount, rate);
    if (goal != null) {
      await _reserve(
        key,
        goal,
        account,
        savingShare(amount, rate),
        day,
        await _read(),
        now,
      );
    }
  });

  Future<void> spendAllowance(
    String key,
    String day,
    int amount,
    String title,
  ) => _write(key, (f, now) async {
    final allocation = f.school.allocations[day];
    if (allocation == null) {
      throw const FinanceError('Choose a confirmed receipt.');
    }
    require(
      amount <= allocation.unallocated,
      'Amount exceeds unallocated allowance.',
    );
    await _post(
      key,
      Posting(Kind.expense, amount, title, debit: allocation.receipt.account),
      f,
      now,
    );
    await _link(key, day, allocation.receipt.expected, amount, null);
  });

  Future<void> createGoal(
    String key,
    String title,
    int target, {
    DateTime? deadline,
    String description = '',
    String icon = '',
  }) => _write(key, (f, now) async {
    require(
      title.trim().isNotEmpty && target > 0 && target <= maxCentavos,
      'Enter a title and a positive target.',
    );
    await db.customStatement(
      'INSERT INTO savings_goals(title,target,deadline,created_utc,description,icon) VALUES(?,?,?,?,?,?)',
      [
        title.trim(),
        target,
        deadline == null ? null : schoolDay(deadline),
        now.microsecondsSinceEpoch,
        description.trim(),
        icon.trim(),
      ],
    );
  });

  Future<void> contribute(
    String key,
    int goal,
    int account,
    int amount, {
    String? allowanceDay,
    bool newFunds = false,
  }) => _write(key, (f, now) async {
    if (newFunds) {
      require(allowanceDay == null, 'A recorded allowance is already income.');
      await _post(
        key,
        Posting(Kind.income, amount, 'New funds for savings', credit: account),
        f,
        now,
      );
    }
    await _reserve(
      key,
      goal,
      account,
      amount,
      allowanceDay,
      newFunds ? await _read() : f,
      now,
    );
  });
  Future<void> _reserve(
    String key,
    int goal,
    int account,
    int amount,
    String? allowanceDay,
    Finance f,
    DateTime now,
  ) async {
    _active(f, account);
    final g = f.school.goals[goal];
    if (g == null) throw const FinanceError('Choose a goal.');
    final remaining = g.target - f.school.inGoal(goal);
    require(
      amount > 0 && amount <= remaining,
      'Enter a positive amount within the remaining goal target.',
    );
    require(amount <= f.free(account), 'Not enough unreserved funds.');
    if (allowanceDay != null) {
      final a = f.school.allocations[allowanceDay];
      require(
        a != null && a.receipt.account == account && amount <= a.unallocated,
        'Check the receipt account and unallocated amount.',
      );
    }
    await _movement(key, goal, account, amount, now, allowanceDay);
    final ledger = ActivityLedger(db);
    await ledger.record(
      module: 'savings',
      entity: goal.toString(),
      occurrence: key,
      category: 'Savings',
      title: g.title,
      scheduled: g.deadline ?? schoolDay(now),
      confirmed: now,
    );
    if (amount == remaining) {
      // One activity, with an additional milestone facet for the same tap.
      await db.customStatement(
        """UPDATE activity_records SET achieved_goal_id=?
 WHERE source_module='savings' AND entity_id=? AND occurrence_key=?""",
        [goal, goal.toString(), key],
      );
      await db.customStatement(
        """INSERT INTO savings_milestones(activity_id,goal_id,reached_utc)
 SELECT id,?,? FROM activity_records WHERE achieved_goal_id=?""",
        [goal, now.microsecondsSinceEpoch, goal],
      );
    }
  }

  Future<void> release(
    String key,
    int deposit,
    int amount, {
    bool undo = false,
  }) => _write(key, (f, now) async {
    final source = f.school.movements[deposit];
    if (source == null || source.amount <= 0) {
      throw const FinanceError('Choose a contribution.');
    }
    require(
      amount > 0 && amount <= f.school.left(source),
      'Release exceeds the remaining contribution.',
    );
    require(
      !undo || amount == source.amount,
      'Only untouched contributions can be undone.',
    );
    final goal = source.goal;
    await _movement(
      key,
      goal,
      source.account,
      -amount,
      now,
      source.allowance,
      source.id,
      undo,
    );
    if (f.school.goals[goal]!.reached != null &&
        f.school.inGoal(goal) - amount < f.school.goals[goal]!.target) {
      await db.customStatement(
        'UPDATE savings_milestones SET revoked_utc=? WHERE goal_id=? AND revoked_utc IS NULL',
        [now.microsecondsSinceEpoch, goal],
      );
      await db.customStatement(
        'UPDATE activity_records SET achieved_goal_id=NULL WHERE achieved_goal_id=?',
        [goal],
      );
    }
    if (undo) {
      final row = await db
          .customSelect(
            'SELECT operation_key FROM reserve_movements WHERE id=?',
            variables: [Variable(deposit)],
          )
          .getSingle();
      await ActivityLedger(db)
          .revoke('savings', goal.toString(), row.read('operation_key'), now);
    }
  });

  Future<void> _movement(
    String key,
    int goal,
    int account,
    int amount,
    DateTime now,
    String? allowance, [
    int? original,
    bool undo = false,
  ]) => db.customStatement(
    """INSERT INTO reserve_movements(goal_id,account_id,amount,allowance_day,original_id,undo,
 confirmed_utc,local_day,offset_minutes,operation_key) VALUES(?,?,?,?,?,?,?,?,?,?)""",
    [
      goal,
      account,
      amount,
      allowance,
      original,
      undo ? 1 : 0,
      now.microsecondsSinceEpoch,
      schoolDay(now),
      now.timeZoneOffset.inMinutes,
      key,
    ],
  );
}
