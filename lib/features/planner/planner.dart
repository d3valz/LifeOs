import '../../app/components.dart';

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../home/state.dart';
import '../home/tasks.dart';
import 'editor.dart';
import 'events.dart';
import 'repository.dart';
import 'state.dart';

class PlannerPage extends ConsumerStatefulWidget {
  const PlannerPage({super.key});
  @override
  ConsumerState<PlannerPage> createState() => _PlannerState();
}

class _PlannerState extends ConsumerState<PlannerPage> {
  DateTime? selected;
  double drag = 0;
  void select(DateTime day) => setState(() => selected = day);
  void move(DateTime day, int step) {
    final month = DateTime(day.year, day.month + step);
    if (month.year < 1 || month.year > 9999) return;
    select(
      DateTime(
        month.year,
        month.month,
        math.min(day.day, DateTime(month.year, month.month + 1, 0).day),
      ),
    );
  }

  void quickAdd(DateTime day) {
    select(day);
    editEvent(context, day);
  }

  @override
  Widget build(BuildContext context) {
    final allEvents = ref.watch(allEventsProvider);
    final eventDays = ref.watch(eventsByDayProvider);
    final today = ref.watch(localTimeProvider.select((d) => shift(d, 0)));
    final day = selected ?? today;
    final agenda = eventDays[dayKey(day)] ?? const <Event>[];
    final dates = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final month = DateTime(day.year, day.month);
    final start = month.weekday - 1;
    final length = DateTime(day.year, day.month + 1, 0).day;
    final height = math.max(
      48.0,
      MediaQuery.textScalerOf(context).scale(16) + 30,
    );
    final header = <Widget>[
      const Brand(),
      Row(
        children: [
          Expanded(
            child: Text('Planner', style: theme.textTheme.headlineMedium),
          ),
          OutlinedButton(
            onPressed: () => setState(() => selected = null),
            child: const Text('Today'),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Card(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => move(day, -1),
                ),
                Expanded(
                  child: Text(
                    dates.formatMonthYear(day),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => move(day, 1),
                ),
              ],
            ),
            Row(
              children: [
                for (final label in [
                  'Mon',
                  'Tue',
                  'Wed',
                  'Thu',
                  'Fri',
                  'Sat',
                  'Sun',
                ])
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (_) => drag = 0,
              onHorizontalDragUpdate: (event) => drag += event.delta.dx,
              onHorizontalDragEnd: (event) {
                final speed = event.primaryVelocity ?? 0;
                if (drag.abs() > 48 || speed.abs() > 300) {
                  move(day, drag < 0 ? 1 : -1);
                }
              },
              child: Column(
                children: [
                  for (var row = 0; row * 7 < start + length; row++)
                    Row(
                      children: [
                        for (var col = 0; col < 7; col++)
                          Expanded(
                            child: SizedBox(
                              height: height,
                              child: Builder(
                                builder: (_) {
                                  final number = row * 7 + col - start + 1;
                                  if (number < 1 || number > length) {
                                    return const SizedBox.shrink();
                                  }
                                  final date = DateTime(
                                    day.year,
                                    day.month,
                                    number,
                                  );
                                  return _DayCell(
                                    date: date,
                                    selected: day.day == number,
                                    today: date == today,
                                    events: eventDays[dayKey(date)] ?? const [],
                                    onTap: () => select(date),
                                    onLongPress: () => quickAdd(date),
                                  );
                                },
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(child: Text('Agenda', style: theme.textTheme.titleLarge)),
          Plus('Add event', () => editEvent(context, day)),
        ],
      ),
      Text(
        dates.formatFullDate(day),
        style: theme.textTheme.titleMedium?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
      const SizedBox(height: 10),
      if (allEvents.hasValue)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (agenda.isEmpty) const Text('No events scheduled.'),
            for (final event in agenda.reversed) EventTile(event),
          ],
        )
      else if (allEvents.hasError)
        TextButton(
          onPressed: () => ref.invalidate(allEventsProvider),
          child: const Text('Unable to load. Retry'),
        )
      else
        const LinearProgressIndicator(),
      const Pins(),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Divider(),
      ),
      Text('All events', style: theme.textTheme.titleLarge),
      const SizedBox(height: 8),
      ...allEvents.when<List<Widget>>(
        data: (events) => [if (events.isEmpty) const Text('No events yet.')],
        loading: () => [const LinearProgressIndicator()],
        error: (_, _) => [
          TextButton(
            onPressed: () => ref.invalidate(allEventsProvider),
            child: const Text('Unable to load events. Retry'),
          ),
        ],
      ),
    ];
    final all = allEvents.asData?.value ?? const <Event>[];
    return SafeArea(
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: header.length + all.length,
        itemBuilder: (_, i) {
          if (i < header.length) {
            return header[i];
          }
          final event = all[i - header.length];
          return EventTile(
            event,
            key: ValueKey('event-${event.id}'),
            showDate: true,
          );
        },
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.selected,
    required this.today,
    required this.events,
    required this.onTap,
    required this.onLongPress,
  });
  final DateTime date;
  final bool selected, today;
  final List<Event> events;
  final VoidCallback onTap, onLongPress;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final labels = [
      MaterialLocalizations.of(context).formatFullDate(date),
      if (today) 'Today',
      if (events.isNotEmpty) 'Events',
    ];
    return Semantics(
      label: labels.join(', '),
      selected: selected,
      button: true,
      onTap: onTap,
      onLongPress: onLongPress,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: selected ? colors.primary : null,
            borderRadius: BorderRadius.circular(14),
            border: today
                ? Border.all(
                    color: selected ? colors.onSurface : colors.primary,
                    width: 2,
                  )
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${date.day}',
                    style: TextStyle(
                      color: selected ? colors.onPrimary : colors.onSurface,
                      fontSize: 16,
                      fontWeight: today || selected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 9,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final event in events.take(3))
                      Container(
                        width: 7,
                        height: 7,
                        margin: const EdgeInsets.symmetric(horizontal: 1),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: eventColor(event),
                          border: Border.all(color: InkTone.bg, width: .7),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
