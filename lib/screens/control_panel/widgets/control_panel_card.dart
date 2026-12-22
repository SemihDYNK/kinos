import 'package:flutter/material.dart';

import 'package:kinos/screens/settings/widgets/settings_label_divider.dart';
import 'package:kinos/theme/app_theme.dart';

/// Une section de l'administration : son titre, puis son contenu aligné sur
/// les lignes. Avec [onTapTitle], le titre ouvre la page complète.
class ControlPanelCard extends StatelessWidget {
  final String? title;
  final VoidCallback? onTapTitle;
  final Widget child;

  /// Le contenu est fait de lignes, qui ont déjà leur marge.
  final bool flush;
  const ControlPanelCard({
    this.title,
    this.onTapTitle,
    required this.child,
    this.flush = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null && onTapTitle == null)
          SettingsLabelDivider(label: title)
        else if (title != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FocusRing(
              borderRadius: AppMaterial.pill,
              onActivate: onTapTitle,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                SettingsLabelDivider(label: title),
                const Icon(Icons.chevron_right_rounded),
                const SizedBox(width: AppSpacing.sm),
              ]),
            ),
          ),
        Padding(
          padding: EdgeInsets.symmetric(
              horizontal: flush ? 0 : AppSpacing.md),
          child: DefaultTextStyle.merge(
              style: AppSettings.label.copyWith(color: AppSettings.soft),
              child: child),
        ),
      ],
    );
  }
}
