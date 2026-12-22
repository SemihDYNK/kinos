import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

/// Un repère bref du lecteur (volume, saut, capture) : une petite gélule de
/// verre en haut au centre, jamais sur l'image.
class PlayerNotice extends StatelessWidget {
  const PlayerNotice({required this.icon, required this.label, super.key});
  final Widget icon;
  final String label;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + AppSpacing.xxl),
          child: FrostedSurface(
            borderRadius: AppMaterial.pill,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md, vertical: AppSpacing.sm),
              child: IconTheme.merge(
                data: const IconThemeData(
                    color: AppColors.textPrimary, size: AppSpacing.lg),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.xs,
                  children: [
                    icon,
                    Text(label,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.textPrimary,
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ])),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
