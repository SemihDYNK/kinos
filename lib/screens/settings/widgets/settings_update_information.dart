import 'package:flutter/material.dart';

import 'package:markdown_widget/widget/markdown.dart';

import 'package:kinos/screens/shared/media/external_urls.dart';
import 'package:kinos/util/list_padding.dart';
import 'package:kinos/util/update_checker.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/update/kinos_updater.dart';
import 'package:kinos/update/update_dialog.dart';

class UpdateInformation extends StatelessWidget {
  final ReleaseInfo releaseInfo;
  final bool expanded;
  const UpdateInformation({
    required this.releaseInfo,
    this.expanded = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      backgroundColor: AppColors.surface,
      collapsedBackgroundColor: releaseInfo.isNewerThanCurrent ? AppColors.surfaceHigh : AppColors.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: AppRadii.controlBorder, side: BorderSide(color: AppColors.borderStrong)),
      collapsedShape: RoundedRectangleBorder(
          borderRadius: AppRadii.controlBorder,
          side: BorderSide(color: releaseInfo.isNewerThanCurrent ? AppColors.borderStrong : AppColors.border)),
      iconColor: AppColors.textPrimary,
      collapsedIconColor: AppColors.textSecondary,
      title: Text(releaseInfo.version, style: AppTypography.cardTitle),
      initiallyExpanded: expanded,
      childrenPadding: const EdgeInsets.all(AppSpacing.md),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MarkdownWidget(
          data: releaseInfo.changelog,
          shrinkWrap: true,
        ),
        if (releaseInfo.isNewerThanCurrent && kinosCanSelfUpdate)
          FilledButton(
            onPressed: () => showUpdateDialog(context, releaseInfo),
            child: const Text('Mettre à jour et redémarrer'),
          ),
        ...releaseInfo.preferredDownloads.entries.map(
          (entry) {
            return FilledButton(
              onPressed: () => launchUrl(context, entry.value),
              child: Text(
                entry.key.prettifyKey(),
              ),
            );
          },
        ),
        const Divider(color: AppColors.border),
        ...releaseInfo.otherDownloads.entries.map(
          (entry) {
            return OutlinedButton(
              onPressed: () => launchUrl(context, entry.value),
              child: Text(
                entry.key.prettifyKey(),
              ),
            );
          },
        )
      ].addInBetween(const SizedBox(height: AppSpacing.sm)),
    );
  }
}
