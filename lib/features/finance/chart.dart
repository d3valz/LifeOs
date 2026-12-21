import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../home/state.dart';
import 'shared.dart';

const periods = ['1W', '1M', '3M', '1Y', 'All'];
DateTime _utcDay(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// Step points only. No observations are generated before the first posting.
List<({DateTime day, int amount})> chartPoints(
  Map<String, int> closes,
  DateTime now,
  String period,
) {
  if (closes.isEmpty) return [];
  final today = _utcDay(now);
  final first = _utcDay(DateTime.parse(closes.keys.first));
  final months = switch (period) {
    '1M' => 1,
    '3M' => 3,
    '1Y' => 12,
    _ => 0,
  };
  final anchor = DateTime.utc(today.year, today.month - months);
  final lastDay = DateTime.utc(anchor.year, anchor.month + 1, 0).day;
  var start = period == 'All'
      ? first
      : period == '1W'
      ? today.subtract(const Duration(days: 6))
      : DateTime.utc(anchor.year, anchor.month, math.min(today.day, lastDay));
  if (start.isBefore(first)) start = first;
  final points = <({DateTime day, int amount})>[];
  int? carry;
  for (final row in closes.entries) {
    final day = _utcDay(DateTime.parse(row.key));
    if (day.isAfter(today)) continue;
    if (day.isBefore(start)) {
      carry = row.value;
      continue;
    }
    if (points.isEmpty && carry != null && day.isAfter(start)) {
      points.add((day: start, amount: carry));
    }
    points.add((day: day, amount: row.value));
  }
  if (points.isEmpty && carry != null) points.add((day: start, amount: carry));
  if (points.isNotEmpty && points.last.day.isBefore(today)) {
    points.add((day: today, amount: points.last.amount));
  }
  return points;
}

class BalanceChart extends ConsumerStatefulWidget {
  const BalanceChart({super.key});
  @override
  ConsumerState<BalanceChart> createState() => _ChartState();
}

class _ChartState extends ConsumerState<BalanceChart> {
  String period = '1M';
  @override
  Widget build(BuildContext context) {
    final now = ref.watch(localTimeProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Balance history')),
      body: SafeArea(
        child: FinanceView((f) {
          final closes = f.closes();
          final points = chartPoints(closes, now, period);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              VisibilityButton(f),
              if (f.hidden)
                const Text('Amounts are hidden.')
              else ...[
                Wrap(
                  spacing: 6,
                  children: [
                    for (final p in periods)
                      ChoiceChip(
                        label: Text(p),
                        selected: period == p,
                        onSelected: (_) => setState(() => period = p),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                if (points.isEmpty)
                  const Text('No balance history yet.')
                else ...[
                  Panel([
                    Figure(
                      'Latest close',
                      f.money(points.last.amount),
                      large: true,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 160,
                      child: CustomPaint(
                        painter: _Steps(
                          points,
                          Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(dateLabel(context, points.first.day)),
                        Text(dateLabel(context, points.last.day)),
                      ],
                    ),
                  ]),
                  const Text(
                    'Combined daily balances include corrections. Between postings the previous balance carries forward.',
                  ),
                  const SizedBox(height: 12),
                  for (final point in points.reversed)
                    Figure(
                      '${dateLabel(context, point.day)}${closes.containsKey(isoDay(point.day)) ? '' : ' · carried'}',
                      f.money(point.amount),
                    ),
                ],
              ],
            ],
          );
        }),
      ),
    );
  }
}

class _Steps extends CustomPainter {
  final List<({DateTime day, int amount})> points;
  final Color color;
  _Steps(this.points, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final days = math.max(
      1,
      points.last.day.difference(points.first.day).inDays,
    );
    final top = math.max(1, points.map((p) => p.amount).reduce(math.max));
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    final line = Path();
    var y = size.height - 8;
    for (final p in points) {
      final x =
          6 +
          (size.width - 12) * p.day.difference(points.first.day).inDays / days;
      if (p != points.first) line.lineTo(x, y);
      y = size.height - 8 - (size.height - 16) * (p.amount / top);
      if (p == points.first) {
        line.moveTo(x, y);
      } else {
        line.lineTo(x, y);
      }
      if (p == points.last) canvas.drawCircle(Offset(x, y), 3, paint);
    }
    canvas.drawPath(line, paint);
  }

  @override
  bool shouldRepaint(_Steps old) => old.points != points || old.color != color;
}
