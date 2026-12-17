import 'package:flutter/material.dart';

import '../models/nail_models.dart';
import '../models/nail_sets.dart';
import 'nail_style_swatch.dart';

class NailSetBrowser extends StatelessWidget {
  const NailSetBrowser({
    super.key,
    required this.styles,
    required this.enabled,
    required this.onApply,
    required this.onShift,
  });

  final List<NailStyle> styles;
  final bool enabled;
  final ValueChanged<NailSet> onApply;
  final VoidCallback onShift;

  @override
  Widget build(BuildContext context) {
    final ids = styles.map((s) => s.id).toSet();
    final active = ids.length < 2
        ? null
        : NailSet.values
              .where(
                (set) =>
                    ids.contains(set.base) &&
                    ids.contains(set.accent) &&
                    ids.difference({
                      set.base,
                      set.companion,
                      set.accent,
                    }).isEmpty,
              )
              .firstOrNull;
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  active?.title ?? '整手搭配',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
              TextButton.icon(
                key: const ValueKey('nail-set-shift'),
                onPressed: enabled && ids.length > 1 ? onShift : null,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('换个顺序'),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 96,
          child: ListView.separated(
            key: const PageStorageKey('nail-sets'),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: NailSet.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 9),
            itemBuilder: (context, index) {
              final set = NailSet.values[index];
              final selected = active == set;
              final palette = set.palette;
              return Semantics(
                selected: selected,
                button: true,
                child: Material(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(17),
                    side: BorderSide(
                      color: selected
                          ? colors.primary
                          : const Color(0xFFECE4E4),
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  color: selected ? const Color(0xFFFBEEF1) : Colors.white,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: ValueKey('nail-set-${set.name}'),
                    onTap: enabled ? () => onApply(set) : null,
                    child: SizedBox(
                      width: 119,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (final (i, style) in palette.indexed)
                                Transform.rotate(
                                  angle: (i - 1) * .12,
                                  child: NailStyleSwatch(
                                    style: style,
                                    width: 32,
                                    height: i == 1 ? 49 : 43,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            set.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            styles.length < 2 ? '单片先试主色，多片可看跳色搭配' : '整手套用后，可点照片上的单片指甲单独换款',
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}
