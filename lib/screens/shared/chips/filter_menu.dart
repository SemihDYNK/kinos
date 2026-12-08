import 'package:flutter/material.dart';

import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/screens/shared/chips/filter_button.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';

/// Un menu déroulant sous son bouton : les choix cochés, au clic comme au
/// clavier (flèches, Entrée, Échap). [multiple] le laisse ouvert pour
/// cocher à la suite ; sinon il se referme sur le choix.
class FilterMenu extends StatefulWidget {
  const FilterMenu({
    required this.label,
    required this.options,
    this.multiple = false,
    this.isSelected = false,
    this.icon,
    this.trigger,
    super.key,
  });

  final Widget label;
  final List<PopoverOption> options;
  final bool multiple;
  final bool isSelected;
  final IconData? icon;

  /// Remplace la puce de filtre ; reçoit de quoi ouvrir le menu.
  final Widget Function(VoidCallback toggle)? trigger;

  @override
  State<FilterMenu> createState() => _FilterMenuState();
}

class _FilterMenuState extends State<FilterMenu> {
  final _controller = AnchoredPopoverController();

  @override
  Widget build(BuildContext context) => AnchoredPopover(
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
