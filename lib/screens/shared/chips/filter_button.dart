import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

/// Bouton de filtre sobre — texte (+ icône optionnelle) dans une pastille
/// de verre, jamais un fond coloré plein. L'état actif se lit par la
/// couleur du texte et une pastille éclairée par en dessous
/// ([ActiveMaterial]), pas par un badge. Remplace `ExpressiveButton` dans les barres de
/// filtres bibliothèque/Seerr — `ExpressiveButton` reste utilisé tel quel
/// par des écrans hors périmètre de cette réécriture (bibliothèques,
/// musique).
class FilterButton extends StatelessWidget {
  final bool isSelected;
  final Widget label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;

  const FilterButton({
    required this.isSelected,
    required this.label,
    this.icon,
    required this.onPressed,
    this.onLongPress,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? AppColors.textPrimary : AppColors.textSecondary;
    return FocusRing(
      borderRadius: AppMaterial.pill,
      onActivate: onPressed,
      child: ExcludeFocus(
        child: InkWell(
          borderRadius: AppMaterial.pill,
          hoverColor: AppMaterial.hoverFill,
          onTap: onPressed,
          onLongPress: onLongPress,
          child: _lit(
              isSelected,
              AnimatedContainer(
                duration: AppDurations.hover,
                curve: AppMotion.easeOut,
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                decoration: BoxDecoration(
                  borderRadius: AppMaterial.pill,
                  border: Border.all(
                      color: isSelected
                          ? AppMaterial.activeEdge
                          : AppMaterial.idleEdge),
                  color: isSelected
                      ? AppMaterial.activeFill
                      : AppMaterial.idleFill,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 16, color: color),
                      const SizedBox(width: AppSpacing.xxs),
                    ],
                    DefaultTextStyle(
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium!
                          .copyWith(color: color),
                      child: IconTheme.merge(
                        // Une icône dans `label` (ex. la flèche de CategoryChip)
                        // suit la même couleur d'état sans que chaque appelant
                        // n'ait à la teinter lui-même.
                        data: IconThemeData(color: color, size: 16),
                        child: label,
                      ),
                    ),
                  ],
                ),
              )),
        ),
      ),
    );
  }

  /// La puce choisie s'éclaire par en dessous, sous son contenu.
  static Widget _lit(bool selected, Widget child) => selected
      ? CustomPaint(
          painter: const MaterialLight(AppMaterial.pill, active: true),
          child: child)
      : child;
}
