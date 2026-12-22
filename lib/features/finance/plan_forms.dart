part of 'school_forms.dart';

void editPlan(BuildContext context, Finance f, [Plan? p]) {
  var title = p?.title ?? '',
      amount = p == null ? '' : decimal(p.price),
      description = p?.description ?? '',
      status = p?.status ?? 'Planned';
  DateTime? due = DateTime.tryParse(p?.due ?? '');
  int? preferred = f.active.any((a) => a.id == p?.preferred)
      ? p?.preferred
      : null;
  schoolForm(
    context,
    p == null ? 'New planned expense' : 'Edit planned expense',
    (c, refresh) => [
      _text('Title', (v) => title = v, initial: title),
      _amount(amount, (v) => amount = v, label: 'Expected price'),
      _text(
        'Description (optional)',
        (v) => description = v,
        initial: description,
      ),
      _date(c, 'Payment date (optional)', due, (d) {
        due = d;
        refresh();
      }),
      DropdownButtonFormField<int>(
        initialValue: preferred ?? 0,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Preferred account'),
        items: [
          const DropdownMenuItem(value: 0, child: Text('No preference')),
          for (final a in f.active)
            DropdownMenuItem(
              value: a.id,
              child: Text(a.name, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) => preferred = v == 0 ? null : v,
      ),
      DropdownButtonFormField<String>(
        initialValue: status,
        decoration: const InputDecoration(labelText: 'Status'),
        items: [
          for (final s in ['Planned', 'Ordered', 'Cancelled'])
            DropdownMenuItem(value: s, child: Text(s)),
        ],
        onChanged: (v) => status = v!,
      ),
      const Text('Only a confirmed payment changes balances.'),
    ],
    (r, key) => r.savePlan(
      key,
      title,
      parseMoney(amount),
      description: description,
      status: status,
      preferred: preferred,
      due: due,
      original: p,
    ),
  );
}

void payPlan(BuildContext context, Finance f, Plan p) {
  var amount = decimal(p.price), note = '';
  int? id = f.active.any((a) => a.id == p.preferred) ? p.preferred : null;
  schoolForm(
    context,
    'Confirm payment',
    (c, refresh) => [
      Text(p.title),
      Figure('Planned cost', php(p.price)),
      _amount(amount, (v) {
        amount = v;
        refresh();
      }, label: 'Actual paid amount'),
      _accounts(f, id, (v) {
        id = v;
        refresh();
      }),
      _text('Note (optional)', (v) => note = v, initial: note),
      if (previewMoney(amount) case final int n)
        Panel([
          Figure('Record expense', php(n)),
          const Text('Move this item to paid history.'),
          if (id != null && n > f.free(id!))
            const Text('Insufficient unreserved funds.'),
        ]),
    ],
    (r, key) {
      require(id != null, 'Choose the paying account.');
      return r.payPlan(key, p, parseMoney(amount), id!, note: note);
    },
    action: 'Confirm payment',
  );
}
