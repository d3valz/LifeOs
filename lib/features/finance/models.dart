import 'dart:math';

import 'package:drift/drift.dart';

part 'school.dart';

// Keep sums within a checked range, including a debit and credit in flight.
const maxCentavos = 9000000000000000;

class FinanceError implements Exception {
  final String message;
  const FinanceError(this.message);
}

void require(bool valid, String message) {
  if (!valid) throw FinanceError(message);
}

int parseMoney(String input, {bool zero = false}) {
  final text = input.trim();
  const error = 'Enter a PHP amount with up to two decimal places.';
  require(
    RegExp(r'^(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)(?:\.[0-9]{1,2})?$')
        .hasMatch(text),
    error,
  );
  final parts = text.replaceAll(',', '').split('.');
  final raw =
      parts.first + (parts.length == 1 ? '00' : parts.last.padRight(2, '0'));
  final value = int.tryParse(raw);
  if (value == null || value > maxCentavos) {
    throw const FinanceError('Amount too large.');
  }
  require(zero || value > 0, 'Amount must be positive.');
  return value;
}

String decimal(int value) =>
    '${value ~/ 100}.${(value % 100).toString().padLeft(2, '0')}';
String php(int value) {
  final parts = decimal(value.abs()).split('.');
  final pesos = parts.first.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '${value < 0 ? '−' : ''}₱$pesos.${parts.last}';
}

String operationKey() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

enum Kind {
  opening('Opening balance'),
  income('Income'),
  expense('Expense'),
  transfer('Transfer'),
  adjustment('Adjustment'),
  receipt('Payment received'),
  reversal('Reversal');

  const Kind(this.label);
  final String label;
}

class Account {
  final int id, icon, order;
  final String name;
  final bool archived;
  Account(QueryRow row)
    : id = row.read('id'),
      name = row.read('name'),
      icon = row.read('icon'),
      order = row.read('sort_order'),
      archived = row.read<int>('archived') == 1;
}

class Due {
  final int id, expected, paid;
  final String title, description, payer;
  final String? day;
  final bool cancelled;
  Due(QueryRow row, this.paid)
    : id = row.read('id'),
      expected = row.read('expected'),
      title = row.read('title'),
      description = row.read('description'),
      payer = row.read('payer'),
      day = row.readNullable('expected_day'),
      cancelled = row.data['cancelled_utc'] != null;
  int get remaining => cancelled ? 0 : expected - paid;
  String get status => cancelled
      ? 'Cancelled'
      : paid == expected
      ? 'Received'
      : paid > 0
      ? 'Partially received'
      : 'Pending';
}

class Entry {
  final int id, amount, offset;
  final int? debit,
      credit,
      receivable,
      prior,
      target,
      reversalOf,
      replacementOf;
  final String title, notes, day;
  final Kind kind;
  final DateTime effective, recorded;
  Entry(QueryRow row)
    : id = row.read('id'),
      amount = row.read('amount'),
      debit = row.readNullable('debit'),
      credit = row.readNullable('credit'),
      receivable = row.readNullable('receivable'),
      prior = row.readNullable('prior'),
      target = row.readNullable('target'),
      reversalOf = row.readNullable('reversal_of'),
      replacementOf = row.readNullable('replacement_of'),
      title = row.read('title'),
      notes = row.read('notes'),
      day = row.read('local_day'),
      offset = row.read('offset_minutes'),
      kind = Kind.values.byName(row.read('kind')),
      effective = DateTime.fromMicrosecondsSinceEpoch(
        row.read('effective_utc'),
        isUtc: true,
      ),
      recorded = DateTime.fromMicrosecondsSinceEpoch(
        row.read('recorded_utc'),
        isUtc: true,
      );
  int get net => credit == null
      ? -amount
      : debit == null
      ? amount
      : 0;
  bool involves(int account) => credit == account || debit == account;
}

class Posting {
  final Kind kind;
  final int amount;
  final int? debit, credit, receivable, expectedPaid, expectedBalance;
  final String title, notes;
  final DateTime? effective;
  const Posting(
    this.kind,
    this.amount,
    this.title, {
    this.notes = '',
    this.debit,
    this.credit,
    this.receivable,
    this.expectedPaid,
    this.expectedBalance,
    this.effective,
  });
}

class Finance {
  final Map<int, Account> accounts;
  final Map<int, Due> dues;
  final List<Entry> entries, recent;
  final Map<int, int> balances;
  final Set<int> reversed;
  final bool hidden;
  final School school;
  int get reserved => school.reserved;
  int get spendable => available - reserved;
  int free(int account) => balances[account]! - school.inAccount(account);
  final int available, pending;
  int get projected => available + pending;
  List<Account> get active =>
      accounts.values.where((a) => !a.archived).toList();
  List<Due> get outstanding =>
      dues.values.where((d) => d.remaining > 0).toList();
  String money(int value) => hidden ? '••••' : php(value);
  Finance._(
    this.accounts,
    this.dues,
    this.entries,
    this.recent,
    this.balances,
    this.reversed,
    this.hidden,
    this.school,
    this.available,
    this.pending,
  );

  // Replay only valid legs. A reversal removes its original from the effective
  // timeline while both records remain visible in the audit history.
  factory Finance.fromRows(
    List<QueryRow> accountRows,
    List<QueryRow> dueRows,
    List<QueryRow> ledger,
    bool hidden,
    School school,
  ) {
    final accounts = {
      for (final row in accountRows) row.read<int>('id'): Account(row),
    };
    final entries = ledger.map(Entry.new).toList();
    // SQL returns posting IDs in order. Keep the five newest before replay
    // sorts by effective date (which can be backdated).
    final recent = entries.reversed.take(5).toList(growable: false);
    // Keep a replacement in its original slot when postings share a timestamp.
    final slots = <int, int>{};
    for (final e in entries) {
      slots[e.id] = slots[e.replacementOf] ?? e.id;
    }
    entries.sort((a, b) {
      final time = a.effective.compareTo(b.effective);
      if (time != 0) return time;
      final slot = slots[a.id]!.compareTo(slots[b.id]!);
      return slot != 0 ? slot : a.id.compareTo(b.id);
    });
    final reversed = entries.map((e) => e.reversalOf).whereType<int>().toSet();
    final balances = {for (final id in accounts.keys) id: 0};
    final receipts = <int, int>{};
    var available = 0;
    for (final e in entries) {
      if (e.reversalOf != null || reversed.contains(e.id)) continue;
      if (e.debit case final id?) {
        final after = balances[id]! - e.amount;
        require(
          after >= 0,
          'Insufficient funds. Check the account and transaction date.',
        );
        balances[id] = after;
      }
      if (e.credit case final id?) {
        balances[id] = balances[id]! + e.amount;
      }
      available += e.net;
      require(
        available <= maxCentavos,
        'Total balance exceeds the supported range.',
      );
      if (e.receivable case final id?) {
        receipts[id] = (receipts[id] ?? 0) + e.amount;
        require(
          receipts[id]! <= maxCentavos,
          'Payment exceeds the expected amount.',
        );
      }
    }
    for (final a in accounts.values) {
      require(
        !a.archived || balances[a.id] == 0,
        'Restore the archived account first.',
      );
    }
    var pending = 0;
    final dues = <int, Due>{};
    for (final row in dueRows) {
      final id = row.read<int>('id');
      final due = Due(row, receipts[id] ?? 0);
      require(
        due.expected >= due.paid,
        'Expected amount cannot be less than payments already received.',
      );
      pending += due.remaining;
      require(
        available + pending <= maxCentavos,
        'Projected balance exceeds the supported range.',
      );
      dues[id] = due;
    }
    school.validate(balances);
    return Finance._(
      accounts,
      dues,
      entries,
      recent,
      balances,
      reversed,
      hidden,
      school,
      available,
      pending,
    );
  }

  List<Entry> history({int? account, Kind? kind, String? from, String? to}) =>
      entries.reversed
          .where(
            (e) =>
                (account == null || e.involves(account)) &&
                (kind == null || e.kind == kind) &&
                (from == null || e.day.compareTo(from) >= 0) &&
                (to == null || e.day.compareTo(to) <= 0),
          )
          .toList();

  // Closing totals start at the first real posting. Days between postings
  // carry the previous close. No accounts or expected receipts are added here.
  Map<String, int> closes() {
    final changes = <String, int>{};
    for (final e in entries) {
      if (e.reversalOf != null || reversed.contains(e.id)) continue;
      changes[e.day] = (changes[e.day] ?? 0) + e.net;
    }
    var total = 0;
    final days = changes.keys.toList()..sort();
    return {for (final day in days) day: total += changes[day]!};
  }
}
