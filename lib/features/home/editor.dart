import '../../app/components.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'tasks.dart';
import 'state.dart';

Future<void> editTask(BuildContext context, DateTime day, [Task? task]) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => TaskEditor(day: day, task: task),
    );

class TaskEditor extends ConsumerStatefulWidget {
  const TaskEditor({super.key, required this.day, this.task});
  final DateTime day;
  final Task? task;
  @override
  ConsumerState<TaskEditor> createState() => _EditorState();
}

class _EditorState extends ConsumerState<TaskEditor> {
  final form = GlobalKey<FormState>();
  late DateTime day = widget.day;
  TaskDraft? get draft => widget.task?.draft;
  late String? category = draft?.category;
  late String priority = draft?.priority ?? 'Normal';
  late int? minute = draft?.minute;
  String title = '', description = '';
  bool busy = false;
  bool failed = false;

  Future<void> submit({bool remove = false}) async {
    if (busy) return;
    if (remove) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete task?'),
          content: Text(
            widget.task!.done
                ? 'This removes the task from the daily list. Its completion stays in your activity history.'
                : 'This removes the task from your schedule.',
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
      if (yes != true || !mounted) return;
    } else {
      if (!form.currentState!.validate()) return;
      form.currentState!.save();
    }
    setState(() => busy = true);
    final ok = await change(
      ref,
      (repo) => remove
          ? repo.delete(widget.task!)
          : repo.save(
              TaskDraft(
                title,
                dayKey(day),
                description: description,
                priority: priority,
                category: category,
                minute: minute,
              ),
              original: widget.task,
            ),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() {
        busy = false;
        failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = shift(ref.watch(localTimeProvider), 0);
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
                draft == null ? 'New task' : 'Edit task',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              TextFormField(
                initialValue: draft?.title,
                decoration: const InputDecoration(labelText: 'Title'),
                textCapitalization: TextCapitalization.sentences,
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Enter a task title' : null,
                onSaved: (v) => title = v!,
              ),
              TextFormField(
                initialValue: draft?.description,
                minLines: 1,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                ),
                onSaved: (v) => description = v!,
              ),
              const SizedBox(height: 12),
              CategoryField(category, (v) => category = v),
              DropdownButtonFormField<String>(
                initialValue: priority,
                decoration: const InputDecoration(labelText: 'Priority'),
                items: [
                  for (final p in ['Low', 'Normal', 'High'])
                    DropdownMenuItem(value: p, child: Text(p)),
                ],
                onChanged: (v) => setState(() => priority = v!),
              ),
              TextButton.icon(
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text(
                  MaterialLocalizations.of(context).formatFullDate(day),
                ),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: day,
                    firstDate: DateTime(1),
                    lastDate: DateTime(9999, 12, 31),
                    currentDate: today,
                  );
                  if (picked != null && mounted) setState(() => day = picked);
                },
              ),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.schedule),
                    label: Text(time?.format(context) ?? 'Set time (optional)'),
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime:
                            time ??
                            TimeOfDay.fromDateTime(ref.read(localTimeProvider)),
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
              if (failed)
                const Text(
                  'Not saved. Check for a date change or duplicate recovery.',
                ),
              FilledButton(
                onPressed: busy ? null : () => submit(),
                child: const Text('Save task'),
              ),
              if (draft != null)
                TextButton(
                  onPressed: busy ? null : () => submit(remove: true),
                  child: const Text('Delete task'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
