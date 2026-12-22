import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/settings/display_name.dart';
import 'theme.dart';
export 'theme.dart';

class Brand extends ConsumerWidget {
  const Brand({super.key, this.action});
  final Widget? action;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        const SizedBox(
          width: 30,
          height: 32,
          child: Stack(
            children: [
              Positioned(left: 8, bottom: 2, child: _Leaf(InkTone.peach)),
              Positioned(left: 0, top: 2, child: _Leaf(InkTone.teal)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text.rich(
            TextSpan(
              text: 'LifeOS ',
              style: heading.copyWith(fontSize: 19),
              children: [
                TextSpan(
                  text: 'by ${ref.watch(displayNameProvider).value ?? ""}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: InkTone.muted,
                  ),
                ),
              ],
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        ?action,
      ],
    ),
  );
}

class _Leaf extends StatelessWidget {
  const _Leaf(this.color);
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    decoration: BoxDecoration(
      color: color.withValues(alpha: .92),
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(16),
        bottomRight: Radius.circular(16),
        topRight: Radius.circular(3),
        bottomLeft: Radius.circular(3),
      ),
    ),
  );
}

class BadgeIcon extends StatelessWidget {
  const BadgeIcon(this.icon, this.color, {super.key});
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(9),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .15),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Icon(icon, color: color, size: 22),
  );
}

class Plus extends StatelessWidget {
  const Plus(this.label, this.add, {super.key});
  final String label;
  final VoidCallback add;
  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    tooltip: label,
    onPressed: add,
    icon: const Icon(Icons.add),
  );
}

class CategoryField extends StatelessWidget {
  const CategoryField(this.value, this.changed, {super.key});
  final String? value;
  final ValueChanged<String?> changed;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: DropdownButtonFormField<String>(
      initialValue: value ?? '',
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Category (optional)'),
      items: [
        for (final entry in {'': InkTone.muted, ...InkTone.categories}.entries)
          DropdownMenuItem(
            value: entry.key,
            child: Row(
              children: [
                Icon(Icons.circle, size: 12, color: entry.value),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    entry.key.isEmpty ? 'Uncategorized' : entry.key,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
      ],
      onChanged: (v) => changed(v == '' ? null : v),
    ),
  );
}

Future<bool> confirmRemoval(BuildContext c, String title) => showDialog<bool>(
  context: c,
  builder: (ctx) => AlertDialog(
    title: const Text('Delete this item?'),
    content: Text(title, maxLines: 4, overflow: TextOverflow.ellipsis),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(ctx, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: InkTone.coral),
        onPressed: () => Navigator.pop(ctx, true),
        child: const Text('Delete'),
      ),
    ],
  ),
).then((v) => v ?? false);
