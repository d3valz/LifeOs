import '../../app/components.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../home/state.dart';
import 'repository.dart';
import 'state.dart';

Future<void> editEvent(BuildContext context, DateTime day, [Event? event]) =>
    _show(context, _Editor(day: day, event: event));
Future<void> editWeekly(BuildContext context, [Objective? objective]) =>
    _show(context, _Editor(objective: objective));

Future<void> _show(BuildContext context, Widget editor) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => editor,
    );

class _Editor extends ConsumerStatefulWidget {
  const _Editor({this.day, this.event, this.objective});
  final DateTime? day;
  final Event? event;
  final Objective? objective;
  @override
  ConsumerState<_Editor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<_Editor> {
  final form = GlobalKey<FormState>();
  late DateTime? day = widget.day;
  late bool enabled =
      widget.event?.pinned ?? widget.objective?.repeating ?? false;
  late String? category = widget.objective?.category ?? widget.event?.category;
  late int? accent = widget.event?.accent;
  late int? minute = widget.event?.minute;
  String title = '', description = '';
  bool busy = false, failed = false;
  bool get weekly => widget.day == null;
  bool get editing => widget.event != null || widget.objective != null;
  String get kind => weekly ? 'weekly objective' : 'event';

  Future<void> submit({bool remove = false}) async {
    if (busy) return;
    if (remove) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Delete $kind?'),
          content: Text(
            weekly
                ? 'This removes this week’s task and stops future repeats. Recorded completions stay in history.'
                : 'This removes the event from the calendar and pinned list.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: InkTone.coral),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    } else {
      if (!form.currentState!.validate()) return;
      form.currentState!.save();
    }
    setState(() => busy = true);
    final saved = await mutate(ref, (repo) {
      if (weekly) {
        if (remove) return repo.deleteWeekly(widget.objective!);
        return repo.saveWeekly(
          original: widget.objective,
          title: title,
          description: description,
          category: category,
          repeating: enabled,
        );
      }
      if (remove) return repo.deleteEvent(widget.event!);
      return repo.saveEvent(
        original: widget.event,
        title: title,
        description: description,
        category: category,
        day: day!,
        minute: minute,
        pinned: enabled,
        accent: accent,
      );
    }, weekly: weekly);
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context);
    } else {
      setState(() {
        failed = true;
        busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(localTimeProvider);
    final time = minute == null
        ? null
        : TimeOfDay(hour: minute! ~/ 60, minute: minute! % 60);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${editing ? 'Edit' : 'New'} $kind',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              TextFormField(
                initialValue: widget.event?.title ?? widget.objective?.title,
                decoration: const InputDecoration(labelText: 'Title'),
                textCapitalization: TextCapitalization.sentences,
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter a title'
                    : null,
                onSaved: (v) => title = v!,
              ),
              TextFormField(
                initialValue:
                    widget.event?.description ?? widget.objective?.description,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                ),
                minLines: 1,
                maxLines: 4,
                onSaved: (v) => description = v!,
              ),
              CategoryField(category, (v) => setState(() => category = v)),
              if (!weekly)
                Wrap(
                  children: [
                    for (int i = -1; i < 6; i++)
                      IconButton(
                        tooltip: [
                          'Automatic color',
                          'Teal',
                          'Periwinkle',
                          'Apricot',
                          'Sage',
                          'Gold',
                          'Coral',
                        ][i + 1],
                        onPressed: () =>
                            setState(() => accent = i == -1 ? null : i),
                        icon: Icon(
                          (accent ?? -1) == i
                              ? Icons.check_circle
                              : Icons.circle_outlined,
                          color: i < 0 ? InkTone.muted : InkTone.accents[i],
                        ),
                      ),
                  ],
                ),
              if (!weekly) ...[
                TextButton.icon(
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(
                    MaterialLocalizations.of(context).formatFullDate(day!),
                  ),
                  onPressed: () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: day,
                      currentDate: now,
                      firstDate: DateTime(1),
                      lastDate: DateTime(9999, 12, 31),
                    );
                    if (date != null && mounted) setState(() => day = date);
                  },
                ),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.schedule),
                      label: Text(
                        time?.format(context) ?? 'Set time (optional)',
                      ),
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: time ?? TimeOfDay.fromDateTime(now),
                        );
                        if (picked != null && mounted) {
                          setState(
                            () => minute = picked.hour * 60 + picked.minute,
                          );
                        }
                      },
                    ),
                    if (time != null)
                      IconButton(
                        tooltip: 'Clear time',
                        onPressed: () => setState(() => minute = null),
                        icon: const Icon(Icons.close),
                      ),
                  ],
                ),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(weekly ? 'Repeat every Monday' : 'Pin event'),
                value: enabled,
                onChanged: (v) => setState(() => enabled = v),
              ),
              if (failed)
                const Text('Could not save. Reopen this item to try again.'),
              FilledButton(
                onPressed: busy ? null : () => submit(),
                child: Text('Save $kind'),
              ),
              if (editing)
                TextButton(
                  onPressed: busy ? null : () => submit(remove: true),
                  child: Text('Delete $kind'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
