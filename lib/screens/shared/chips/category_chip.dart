import 'package:flutter/material.dart';

import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/screens/shared/chips/filter_menu.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/map_bool_helper.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';

/// Un filtre à choix multiples : un menu déroulant sous sa puce, appliqué à
/// chaque coche.
class CategoryChip<T> extends StatelessWidget {
  final Map<T, bool> items;
  final Widget label;
  final Widget Function(T item) labelBuilder;
  final IconData? activeIcon;
  final Function(Map<T, bool> value)? onSave;
  final VoidCallback? onClear;

  const CategoryChip({
    required this.label,
    this.activeIcon,
    required this.items,
    required this.labelBuilder,
    this.onSave,
    this.onClear,
    super.key,
  });

  /// Le texte d'un libellé, avec ou sans icône devant.
  static String? _textOf(Widget label) => switch (label) {
        Text(:final data) => data,
        Row(:final children) => children.map(_textOf).nonNulls.firstOrNull,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final selection = items.included.isNotEmpty;
    return FilterMenu(
      multiple: true,
      title: _textOf(label),
      value: selection
          ? [
              for (final item in items.included) _textOf(labelBuilder(item))
            ].nonNulls.join(', ')
          : null,
      isSelected: selection,
      icon: selection ? (activeIcon ?? IconsaxPlusBold.archive_tick) : null,
      label: label,
      options: [
        if (selection && onClear != null)
          PopoverOption(
            content: Text(context.localized.clear),
            selected: false,
            onSelect: onClear,
          ),
        for (final entry in items.entries)
          PopoverOption(
            content: labelBuilder(entry.key),
            selected: entry.value,
            onSelect: () =>
                onSave?.call({...items, entry.key: !entry.value}),
          ),
      ],
    );
  }
}
