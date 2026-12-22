import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'components.dart';
export 'components.dart';

class SwipeCard extends StatefulWidget {
  const SwipeCard({
    super.key,
    required this.title,
    required this.edit,
    required this.remove,
    required this.child,
    this.toggle,
    this.done = false,
    this.tint,
  });
  final String title;
  final Widget child;
  final VoidCallback edit, remove;
  final Future<bool> Function(bool value)? toggle;
  final bool done;
  final Color? tint;
  @override
  State<SwipeCard> createState() => _SwipeState();
}

class _SwipeState extends State<SwipeCard> with SingleTickerProviderStateMixin {
  static _SwipeState? open;
  late final offset = AnimationController.unbounded(vsync: this);
  bool busy = false;
  // A drag recognizer may report an end on pointer cancellation.
  bool released = false;
  @override
  void dispose() {
    if (open == this) {
      open = null;
    }
    offset.dispose();
    super.dispose();
  }

  void settle([double x = 0]) {
    if (x == 0 && open == this) {
      open = null;
    }
    offset.animateTo(
      x,
      duration: motion(context, 190),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> toggle() async {
    if (busy || widget.toggle == null) {
      return;
    }
    busy = true;
    settle();
    try {
      final ok = await widget.toggle!(!widget.done);
      if (ok && mounted && !MediaQuery.disableAnimationsOf(context)) {
        HapticFeedback.lightImpact();
      }
    } finally {
      busy = false;
    }
  }

  void edit() {
    settle();
    widget.edit();
  }

  Future<void> remove() async {
    settle();
    if (await confirmRemoval(context, widget.title) && mounted) {
      widget.remove();
    }
  }

  String get label => widget.done ? 'Mark incomplete' : 'Complete';
  void menu() {
    if (open != this) {
      open?.settle();
    }
    if (widget.toggle == null && offset.value == 0) {
      edit();
      return;
    }
    if (offset.value != 0) {
      settle();
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.toggle != null)
                ListTile(
                  leading: const Icon(
                    Icons.check_circle_outline,
                    color: InkTone.sage,
                  ),
                  title: Text(label),
                  onTap: () {
                    Navigator.pop(ctx);
                    toggle();
                  },
                ),
              ListTile(
                title: const Text('Edit'),
                leading: const Icon(Icons.edit_outlined, color: InkTone.blue),
                onTap: () {
                  Navigator.pop(ctx);
                  edit();
                },
              ),
              ListTile(
                title: const Text('Delete'),
                leading: const Icon(Icons.delete_outline, color: InkTone.coral),
                onTap: () {
                  Navigator.pop(ctx);
                  remove();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: LayoutBuilder(
      builder: (c, box) {
        final threshold = (box.maxWidth * .38).clamp(88.0, 168.0);
        return ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Stack(
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: offset,
                  builder: (_, _) => offset.value < 0
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            for (final change in [true, false])
                              SizedBox(
                                width: 64,
                                height: double.infinity,
                                child: Material(
                                  color: change ? InkTone.blue : InkTone.coral,
                                  child: IconButton(
                                    tooltip: change
                                        ? 'Edit ${widget.title}'
                                        : 'Delete ${widget.title}',
                                    icon: Icon(
                                      change
                                          ? Icons.edit_outlined
                                          : Icons.delete_outline,
                                      color: InkTone.bg,
                                    ),
                                    onPressed: change ? edit : remove,
                                  ),
                                ),
                              ),
                          ],
                        )
                      : offset.value > 0
                      ? ColoredBox(
                          color: Color.lerp(
                            InkTone.card,
                            InkTone.sage,
                            (offset.value / threshold).clamp(0, 1),
                          )!,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Padding(
                              padding: const EdgeInsets.only(left: 16),
                              child: Icon(
                                widget.done ? Icons.undo : Icons.check_circle,
                                color: InkTone.bg,
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
              AnimatedBuilder(
                animation: offset,
                builder: (_, child) => Transform.translate(
                  offset: Offset(offset.value, 0),
                  child: child,
                ),
                child: Semantics(
                  button: true,
                  customSemanticsActions: {
                    if (widget.toggle != null)
                      CustomSemanticsAction(label: label): toggle,
                    const CustomSemanticsAction(label: 'Edit'): edit,
                    const CustomSemanticsAction(label: 'Delete'): remove,
                  },
                  child: Listener(
                    onPointerDown: (_) => released = false,
                    onPointerUp: (_) => released = true,
                    onPointerCancel: (_) {
                      released = false;
                      settle();
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: menu,
                      onLongPress: edit,
                      onHorizontalDragStart: (_) {
                        if (open != this) {
                          open?.settle();
                        }
                        open = this;
                        offset.stop();
                      },
                      onHorizontalDragUpdate: (d) {
                        offset.value = (offset.value + d.delta.dx).clamp(
                          -128.0,
                          widget.toggle == null ? 0.0 : threshold * 1.28,
                        );
                      },
                      onHorizontalDragCancel: settle,
                      onHorizontalDragEnd: (_) {
                        if (!released) {
                          settle();
                          return;
                        }
                        if (offset.value >= threshold) {
                          toggle();
                        } else {
                          settle(offset.value < -52 ? -128 : 0);
                        }
                      },
                      child: AnimatedContainer(
                        duration: motion(context, 140),
                        constraints: const BoxConstraints(minHeight: 64),
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color:
                              widget.tint ??
                              (widget.done
                                  ? Color.alphaBlend(
                                      InkTone.sage.withValues(alpha: .06),
                                      InkTone.card,
                                    )
                                  : InkTone.card),
                          border: Border.all(color: InkTone.border),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: widget.child,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class TaskFace extends StatelessWidget {
  const TaskFace(
    this.title,
    this.done,
    this.category,
    this.notes, {
    super.key,
    this.time,
  });
  final String title;
  final bool done;
  final String? category, time;
  final List<String> notes;
  @override
  Widget build(BuildContext context) {
    final color = InkTone.categories[category] ?? InkTone.muted;
    return Row(
      children: [
        Container(
          width: 6,
          height: 34,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (category != null)
                Text(category!, style: TextStyle(color: color, fontSize: 13)),
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: done ? InkTone.muted : InkTone.text),
              ),
              for (final line in notes)
                Text(line, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        SizedBox.square(
          dimension: 24,
          child: AnimatedOpacity(
            duration: motion(context, 140),
            opacity: done ? 1 : 0,
            child: const Icon(
              Icons.check_circle,
              size: 18,
              color: InkTone.sage,
            ),
          ),
        ),
        if (time != null)
          Padding(padding: const EdgeInsets.only(left: 8), child: Text(time!)),
      ],
    );
  }
}
