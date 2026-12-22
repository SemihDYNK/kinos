import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';

/// Une information du serveur : son nom, sa valeur à droite.
class ControlPanelInfoItem extends StatelessWidget {
  final String label;
  final String info;
  const ControlPanelInfoItem({
    required this.label,
    required this.info,
    super.key,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
        child: Row(children: [
          Expanded(child: Text(label, style: AppSettings.label)),
          const SizedBox(width: AppSettings.rowGap),
          Flexible(
            child: Text(info,
                textAlign: TextAlign.end,
                style: AppSettings.label.copyWith(
                    color: AppSettings.soft,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ),
        ]),
      );
}

/// Une barre d'avancement ou de remplissage : blanche, jamais teintée.
class ControlMeter extends StatelessWidget {
  const ControlMeter({required this.value, super.key});

  /// De 0 à 1 ; null tant qu'on ne sait pas.
  final double? value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
        child: LinearProgressIndicator(
          value: value,
          minHeight: AppSpacing.xxs,
          borderRadius: AppMaterial.pill,
          backgroundColor: AppWindow.fillHover,
          color: AppColors.textPrimary,
        ),
      );
}
