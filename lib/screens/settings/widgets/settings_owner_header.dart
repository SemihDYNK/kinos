import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';

/// Le seul « profil » : la personne. Chez un serveur, c'est un « compte ».
const kinosProfileTitle = 'Profil Kinos';

/// L'incognito coupe les rapports d'un compte à son serveur, pas des autres.
const accountIncognitoLabel = 'Mode incognito sur ce compte';

/// Ouvre une moitié de la page de profil et dit à qui sont les réglages qui
/// suivent : à la personne, ou à son compte sur un serveur.
class SettingsOwnerHeader extends StatelessWidget {
  const SettingsOwnerHeader(
      {required this.title, required this.hint, super.key});
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(
            left: AppSpacing.xxs,
            right: AppSpacing.xxs,
            top: AppSpacing.xl,
            bottom: AppSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
                header: true,
                child: Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.displaySmall)),
            const SizedBox(height: AppSpacing.xxs),
            Text(hint,
                style: AppTypography.meta
                    .copyWith(color: AppColors.textSecondary)),
          ],
        ),
      );
}
