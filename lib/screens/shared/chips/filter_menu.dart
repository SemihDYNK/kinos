import 'package:flutter/material.dart';

import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/screens/shared/chips/filter_button.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';

/// Sous lui, les filtres sont des lignes du panneau de verre : chacune ouvre
/// sa page au lieu d'un menu.
class FilterRows extends InheritedWidget {
  const FilterRows({required super.child, super.key});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FilterRows>() != null;

  @override
  bool updateShouldNotify(FilterRows oldWidget) => false;
}

/// Un menu déroulant sous son bouton : les choix cochés, au clic comme au
/// clavier (flèches, Entrée, Échap). [multiple] le laisse ouvert pour
/// cocher à la suite ; sinon il se referme sur le choix.
class FilterMenu extends StatefulWidget {
  const FilterMenu({
    required this.label,
    required this.options,
    this.title,
    this.multiple = false,
    this.isSelected = false,
    this.icon,
    this.trigger,
    this.value,
    super.key,
  });

  final Widget label;

  /// Le titre de sa page, dans un panneau.
  final String? title;
  final List<PopoverOption> options;
  final bool multiple;
  final bool isSelected;
  final IconData? icon;

  /// Remplace la puce de filtre ; reçoit de quoi ouvrir le menu.
  final Widget Function(VoidCallback toggle)? trigger;

  /// Ce qui est choisi, à droite de la ligne dans un panneau ([FilterRows]).
  final String? value;

  @override
  State<FilterMenu> createState() => _FilterMenuState();
}

class _FilterMenuState extends State<FilterMenu> {
  final _controller = AnchoredPopoverController();

  /// Les choix à jour, pour la page ouverte : elle vit dans le panneau, pas
  /// sous ce widget.
  late final _options = ValueNotifier(widget.options);

  @override
  void didUpdateWidget(FilterMenu oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _options.value = widget.options;
    });
  }

  @override
  void dispose() {
    _options.dispose();
    super.dispose();
  }

  void _openPage(BuildContext row) {
    // Au retour, le focus retombe sur cette ligne, même après un clic.
    Focus.maybeOf(row, createDependency: false)
        ?.traversalDescendants
        .firstOrNull
        ?.requestFocus();
    showGlassPanel<void>(
      row,
      builder: (_) => PanelPage(
        title: widget.title ?? '',
        child: ValueListenableBuilder(
          valueListenable: _options,
          builder: (context, options, _) => PopoverOptionList(options: options),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FilterRows.of(context)
      ? Focus(
          canRequestFocus: false,
          skipTraversal: true,
          child: Builder(
            builder: (row) => PanelChoice(
              label: widget.label,
              value: widget.value,
              opens: true,
              onTap: widget.options.isEmpty ? null : () => _openPage(row),
            ),
          ),
        )
      : _menu(context);

  Widget _menu(BuildContext context) => AnchoredPopover(
        controller: _controller,
        preferredDirection: AxisDirection.down,
        popoverBuilder: (context, close) => PopoverOptionList(
          options: widget.options,
          onSelected: widget.multiple ? null : close,
        ),
        child: widget.trigger?.call(_controller.toggle) ??
            FilterButton(
              isSelected: widget.isSelected,
              icon: widget.icon,
              label: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  widget.label,
                  const Icon(IconsaxPlusLinear.arrow_down, size: 16),
                ],
              ),
              onPressed: widget.options.isEmpty ? null : _controller.toggle,
            ),
      );
}
