import '../../app/swipe.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../home/state.dart';
import 'editor.dart';
import 'repository.dart';
import 'state.dart';

Color eventColor(Event event) => event.accent != null
    ? InkTone.accents[event.accent!]
    : InkTone.categories[event.category] ??
          InkTone.accents[event.id % InkTone.accents.length];

class Pins extends StatelessWidget {
  const Pins({super.key, this.nearest = false});
  final bool nearest;
  @override
  Widget build(BuildContext context) => PlannerData(pinsProvider, (events) {
    if (nearest && events.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text(
          nearest ? 'Next pinned event' : 'Upcoming pins',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        if (events.isEmpty) const Text('No upcoming pinned events.'),
        for (final event in nearest ? events.take(1) : events)
          EventTile(event, countdown: true),
      ],
    );
  });
}

class EventTile extends ConsumerWidget {
  const EventTile(
    this.event, {
    super.key,
    this.countdown = false,
    this.showDate = false,
  });
  final Event event;
  final bool countdown, showDate;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = DateTime.parse(event.day);
    final days = ref.watch(
      localTimeProvider.select((now) => daysUntil(day, now)),
    );
    final minute = event.minute;
    final colors = Theme.of(context).colorScheme;
    final (label, color) = days < 0
        ? ('Past', colors.onSurfaceVariant)
        : days == 0
        ? ('Today', colors.primary)
        : ('Upcoming', InkTone.sage);
    final details = [
      if (showDate) MaterialLocalizations.of(context).formatFullDate(day),
      if (countdown)
        days == 0
            ? 'Today'
            : days == 1
            ? 'Tomorrow'
            : 'In $days days',
      if (countdown) MaterialLocalizations.of(context).formatMediumDate(day),
      if (minute == null && !countdown) 'All day',
      if (minute != null)
        TimeOfDay(hour: minute ~/ 60, minute: minute % 60).format(context),
    ].join(' · ');
    final accent = eventColor(event);
    return SwipeCard(
      key: ValueKey(event.id),
      title: event.title,
      edit: () => editEvent(context, day, event),
      remove: () => mutate(ref, (r) => r.deleteEvent(event)),
      tint: countdown
          ? Color.alphaBlend(accent.withValues(alpha: .1), InkTone.card)
          : null,
      child: Row(
        children: [
          if (showDate)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${day.day}\n${const ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][day.month - 1]}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: InkTone.bg,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            )
          else
            Container(
              width: 6,
              height: 42,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (showDate)
                  Text(label, style: TextStyle(color: color, fontSize: 12)),
                if (event.category != null)
                  Text(event.category!, style: TextStyle(color: accent)),
                Text(
                  event.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  [
                    details,
                    if (!countdown && event.description.isNotEmpty)
                      event.description,
                  ].join('\n'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: event.pinned ? 'Unpin event' : 'Pin event',
            icon: Icon(
              event.pinned ? Icons.push_pin : Icons.push_pin_outlined,
              color: event.pinned ? accent : InkTone.muted,
            ),
            onPressed: () => mutate(ref, (r) => r.pin(event)),
          ),
        ],
      ),
    );
  }
}
