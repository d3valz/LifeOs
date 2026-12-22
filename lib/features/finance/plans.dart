part of 'repository.dart';

class Plan {
  final int id, price, revision;
  final String title, description, status;
  final String? due;
  final int? preferred, entry;
  final bool selected;
  bool get outstanding => status == 'Planned' || status == 'Ordered';
  Plan(QueryRow r)
    : id = r.read('id'),
      revision = r.read('revision'),
      price = r.read('price'),
      title = r.read('title'),
      description = r.read('description'),
      status = r.read('status'),
      due = r.readNullable('due'),
      preferred = r.readNullable('preferred'),
      entry = r.readNullable('entry'),
      selected = r.read<int>('selected') == 1;
}

class Forecast {
  final int total, selected, owned, spendable;
  Forecast(Iterable<Plan> plans, Finance f)
    : total = plans
          .where((p) => p.outstanding)
          .fold<int>(0, (n, p) => n + p.price),
      selected = plans
          .where((p) => p.outstanding && p.selected)
          .fold<int>(0, (n, p) => n + p.price),
      owned = f.available,
      spendable = f.spendable;
  int get projectedOwned => owned - selected;
  int get projectedFree => spendable - selected;
  double? get fraction => spendable == 0 ? null : selected / spendable;
}

extension PlanOperations on FinanceRepository {
  Future<List<Plan>> plans() => db
      .customSelect(
        """SELECT p.*,l.entry FROM spending_plans p LEFT JOIN plan_payments l ON l.plan=p.id AND l.active=1 WHERE p.deleted=0 ORDER BY p.due IS NULL,p.due,p.id DESC""",
      )
      .map(Plan.new)
      .get();
  Future<void> savePlan(
    String key,
    String title,
    int price, {
    Plan? original,
    String description = '',
    DateTime? due,
    int? preferred,
    String status = 'Planned',
  }) => _write(key, (f, now) async {
    require(
      title.trim().isNotEmpty && price > 0 && price <= maxCentavos,
      'Enter a title and a positive price.',
    );
    require(
      ['Planned', 'Ordered', 'Cancelled'].contains(status),
      'Use Confirm payment to pay.',
    );
    if (preferred != null) {
      _active(f, preferred);
    }
    final values = [
      title.trim(),
      price,
      description.trim(),
      due == null ? null : schoolDay(due),
      preferred,
      status,
    ];
    if (original == null) {
      await db.customStatement(
        'INSERT INTO spending_plans(title,price,description,due,preferred,status) VALUES(?,?,?,?,?,?)',
        values,
      );
    } else {
      await _update(
        original,
        'title=?,price=?,description=?,due=?,preferred=?,status=?',
        values,
      );
    }
    if (status != 'Cancelled') {
      await validatePlans();
    }
  });
  Future<void> validatePlans() async {
    final all = await plans();
    var total = 0;
    for (final p in all) {
      require(
        (p.status == 'Paid') == (p.entry != null),
        'Inconsistent planned payment.',
      );
      if (!p.outstanding) {
        continue;
      }
      require(
        p.price <= maxCentavos - total,
        'Total planned cost is too large.',
      );
      total += p.price;
    }
  }

  Future<void> _update(Plan p, String fields, List<Object?> values) async {
    await db.customStatement(
      "UPDATE spending_plans SET $fields,revision=revision+1 WHERE id=? AND revision=? AND deleted=0 AND status!='Paid'",
      [...values, p.id, p.revision],
    );
    require(
      (await db.customSelect('SELECT changes() n').getSingle()).read<int>(
            'n',
          ) ==
          1,
      'Item changed or already paid. Reopen it.',
    );
  }

  Future<void> selectPlan(String key, Plan p, bool value) =>
      _write(key, (f, now) => _update(p, 'selected=?', [value ? 1 : 0]));
  Future<void> deletePlan(String key, Plan p) =>
      _write(key, (f, now) => _update(p, 'deleted=1', []));
  Future<void> payPlan(
    String key,
    Plan p,
    int amount,
    int account, {
    String note = '',
  }) => _write(key, (f, now) async {
    require(p.outstanding, 'Choose an outstanding item.');
    _active(f, account);
    require(
      amount <= f.free(account),
      'Insufficient unreserved funds in this account.',
    );
    await _update(p, "status='Paid'", []);
    await _post(
      key,
      Posting(Kind.expense, amount, p.title, debit: account, notes: note),
      f,
      now,
    );
    await _linkPlan(key, p.id, p.status);
  });
  Future<void> _linkPlan(String key, int plan, String prior) =>
      db.customStatement(
        """INSERT INTO plan_payments(entry,plan,prior) VALUES((SELECT id FROM finance_entries WHERE operation_key=? AND kind='expense'),?,?)""",
        [key, plan, prior],
      );
  Future<void> _reconcilePlan(int id, String? replacement) async {
    final link = await db
        .customSelect(
          'SELECT * FROM plan_payments WHERE entry=? AND active=1',
          variables: [Variable(id)],
        )
        .getSingleOrNull();
    if (link == null) {
      return;
    }
    final plan = link.read<int>('plan'), prior = link.read<String>('prior');
    await db.customStatement(
      'UPDATE plan_payments SET active=0 WHERE entry=?',
      [id],
    );
    if (replacement == null) {
      await db.customStatement(
        'UPDATE spending_plans SET status=?,revision=revision+1 WHERE id=?',
        [prior, plan],
      );
      await validatePlans();
    } else {
      await _linkPlan(replacement, plan, prior);
    }
  }
}
