import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../home/state.dart';
import 'editor.dart';
import 'repository.dart';
import 'state.dart';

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
          nearest ? 'Next event' : 'Upcoming pins',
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
    final days = daysUntil(day, ref.watch(localTimeProvider));
    final minute = event.minute;
    final colors = Theme.of(context).colorScheme;
    final (label, color) = days < 0
        ? ('Past', colors.onSurfaceVariant)
        : days == 0
        ? ('Today', colors.primary)
        : ('Upcoming', const Color(0xffa9cba3));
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
    return Card(
      color: Theme.of(context).colorScheme.surface,
      child: ListTile(
        onTap: () => editEvent(context, day, event),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showDate)
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: color),
              ),
            Text(event.title),
          ],
        ),
        subtitle: Text(
          [
            if (details.isNotEmpty) details,
            if (!countdown && event.description.isNotEmpty) event.description,
          ].join('\n'),
        ),
        trailing: IconButton(
          tooltip: event.pinned ? 'Unpin event' : 'Pin event',
          icon: Icon(
            event.pinned ? Icons.push_pin : Icons.push_pin_outlined,
            color: event.pinned ? Theme.of(context).colorScheme.primary : null,
          ),
          onPressed: () => mutate(ref, (repo) => repo.pin(event)),
        ),
      ),
    );
  }
}
