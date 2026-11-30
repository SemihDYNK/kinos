import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';

/// Fine barre de progression, arrondie, près du bord bas d'une vignette —
/// visible seulement si [progress] (0-100) est entamé. Partagée entre
/// "Continuer à regarder" et la liste d'épisodes d'une saison.
class MediaProgressBar extends StatelessWidget {
  final double progress;

  const MediaProgressBar({required this.progress, super.key});

  @override
  Widget build(BuildContext context) {
    if (progress <= 0) return const SizedBox.shrink();
    final value = (progress / 100).clamp(0.0, 1.0);
    // Une barre arrondie, posée un peu au-dessus du bord, avec un halo
    // blanc autour de la partie vue (jamais teintée).
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.xs, 0, AppSpacing.xs, AppSpacing.xs),
        child: SizedBox(
          height: height,
          child: Stack(fit: StackFit.expand, children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.progressTrack,
                borderRadius: AppMaterial.pill,
              ),
            ),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: value,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.textPrimary,
                  borderRadius: AppMaterial.pill,
                  boxShadow: [
                    BoxShadow(
                        color: AppMaterial.progressGlow,
                        blurRadius: AppMaterial.progressGlowBlur),
                  ],
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  static const height = AppSpacing.xxs;
}
