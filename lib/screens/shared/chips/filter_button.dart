import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/pill_face.dart';

/// Bouton de filtre : texte (et icône facultative) sur une gélule
/// ([PillFace]). Un choix d'un groupe ([choice] : « Tout, Films, Séries »)
/// n'a aucune forme tant qu'il n'est pas choisi ; une commande seule
/// (« Filtres », un menu) garde un fond léger. Remplace `ExpressiveButton`
/// dans les barres de filtres bibliothèque/Seerr — `ExpressiveButton` reste
/// utilisé tel quel par des écrans hors périmètre.
class FilterButton extends StatefulWidget {
  final bool isSelected;
  final bool choice;

  /// Plus petite : les filtres des pages denses (Statistiques, Collection).
  final bool dense;
  final Widget label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;

  const FilterButton({
    required this.isSelected,
    this.choice = false,
    this.dense = false,
    required this.label,
    this.icon,
    required this.onPressed,
    this.onLongPress,
    super.key,
  });

  @override
  State<FilterButton> createState() => _FilterButtonState();
}

class _FilterButtonState extends State<FilterButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => FocusRing(
        borderRadius: AppMaterial.pill,
        hoverOutline: false,
        onActivate: widget.onPressed,
        child: ExcludeFocus(
          child: InkWell(
            borderRadius: AppMaterial.pill,
            hoverColor: Colors.transparent,
            highlightColor: Colors.transparent,
            splashColor: Colors.transparent,
            onHover: (hovered) => setState(() => _hovered = hovered),
            onHighlightChanged: (pressed) => setState(() => _pressed = pressed),
            onTap: widget.onPressed,
            onLongPress: widget.onLongPress,
            child: PillFace(
              hovered: _hovered,
              pressed: _pressed,
              selected: widget.isSelected,
              idleFill: !widget.choice,
              child: Padding(
                padding: widget.dense
                    ? const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm, vertical: AppSpacing.xxs)
                    : const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                child: Builder(builder: _content),
              ),
            ),
          ),
        ),
      );

  Widget _content(BuildContext context) {
    final color = PillFace.focusedOf(context)
        ? AppColors.background
        : widget.isSelected || _hovered
            ? AppColors.textPrimary
            : AppColors.textPrimary.withValues(alpha: AppPill.idleLabel);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon, size: 16, color: color),
          const SizedBox(width: AppSpacing.xxs),
        ],
        DefaultTextStyle(
          style: (widget.dense
                  ? AppTypography.meta
                  : Theme.of(context).textTheme.bodyMedium!)
              .copyWith(color: color),
          child: IconTheme.merge(
            // Une icône dans `label` (ex. la flèche de CategoryChip) suit la
            // même couleur d'état sans que chaque appelant n'ait à la teinter.
            data: IconThemeData(color: color, size: 16),
            child: widget.label,
          ),
        ),
      ],
    );
  }
}
