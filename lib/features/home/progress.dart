import 'package:material_ui/material_ui.dart';

import 'tasks.dart';

class DailyProgress extends StatelessWidget {
  const DailyProgress({super.key, required this.counts});
  final Counts counts;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ringSize = MediaQuery.textScalerOf(context).scale(24) * 3 + 44;
    final ring = Semantics(
      label: 'Daily progress',
      value: '${counts.percent}%',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: ringSize,
        child: Stack(
          fit: StackFit.expand,
          children: [
            TweenAnimationBuilder<double>(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 260),
              tween: Tween(
                begin: 0,
                end: counts.total == 0 ? 0 : counts.done / counts.total,
              ),
              curve: Curves.easeOut,
              builder: (_, value, _) => CircularProgressIndicator(
                value: value,
                strokeWidth: 9,
                strokeCap: StrokeCap.round,
                backgroundColor: colors.outlineVariant,
              ),
            ),
            Center(
              child: Text(
                '${counts.percent}%',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Today',
          style: theme.textTheme.titleMedium?.copyWith(color: colors.primary),
        ),
        const SizedBox(height: 6),
        Text(
          '${counts.done} / ${counts.total}',
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          counts.total == 0 ? 'No tasks assigned' : 'Tasks completed',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
        gradient: LinearGradient(
          colors: [colors.surfaceContainer, colors.surface],
        ),
      ),
      child: LayoutBuilder(
        builder: (_, constraints) => constraints.maxWidth < ringSize * 2
            ? Column(children: [summary, const SizedBox(height: 20), ring])
            : Row(
                children: [
                  Expanded(child: summary),
                  ring,
                ],
              ),
      ),
    );
  }
}

class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.now,
    required this.stats,
    required this.open,
  });
  final DateTime now;
  final Map<String, Counts> stats;
  final ValueChanged<DateTime> open;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final width = MediaQuery.textScalerOf(context).scale(12) * 4;
    return LayoutBuilder(
      builder: (_, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 1; i <= 7; i++)
              Builder(
                builder: (_) {
                  final day = shift(now, i - now.weekday);
                  final today = i == now.weekday;
                  final count = stats[dayKey(day)];
                  final value = i > now.weekday
                      ? '—'
                      : count == null
                      ? '·'
                      : '${count.percent}%';
                  final full = MaterialLocalizations.of(context)
                      .formatFullDate(day);
                  final label = i > now.weekday
                      ? 'Future'
                      : count == null
                      ? 'No tasks'
                      : value;
                  return SizedBox(
                    width: (constraints.maxWidth / 7).clamp(
                      width,
                      double.infinity,
                    ),
                    child: Semantics(
                      label: '$full, $label',
                      button: true,
                      selected: today,
                      onTap: () => open(day),
                      excludeSemantics: true,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Material(
                          color: today ? colors.primary : colors.surface,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            onTap: () => open(day),
                            borderRadius: BorderRadius.circular(14),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              child: DefaultTextStyle(
                                style: theme.textTheme.labelMedium!.copyWith(
                                  color: today
                                      ? colors.onPrimary
                                      : colors.onSurface,
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      const [
                                        'Mon',
                                        'Tue',
                                        'Wed',
                                        'Thu',
                                        'Fri',
                                        'Sat',
                                        'Sun',
                                      ][i - 1],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${day.day}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(value),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}
