import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';

/// Une carte de choix du tutoriel : son image, son nom, un contour blanc
/// quand elle est retenue.
class ChoiceCard extends StatelessWidget {
  const ChoiceCard(
      {required this.label,
      required this.selected,
      required this.onTap,
      required this.width,
      required this.child,
      super.key});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => FocusRing(
        onActivate: onTap,
        child: Semantics(
          button: true,
          selected: selected,
          child: Container(
            width: width,
            clipBehavior: Clip.antiAlias,
            decoration: const BoxDecoration(
              color: AppColors.background,
              borderRadius: AppRadii.cardBorder,
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: AppRadii.cardBorder,
              border: Border.all(
                  color: selected ? AppColors.textPrimary : AppMaterial.edge),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                child,
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                  child: Text(label,
                      style: Theme.of(context).textTheme.labelLarge),
                ),
              ],
            ),
          ),
        ),
      );
}
