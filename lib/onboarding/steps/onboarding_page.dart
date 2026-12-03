import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';

/// Le texte secondaire posé sur le verre du tutoriel.
final onboardingSecondary =
    AppColors.textPrimary.withValues(alpha: AppOnboardingLayout.secondaryAlpha);

/// La mise en page commune d'une étape : titre, phrase d'introduction, puis
/// son contenu.
class OnboardingPage extends StatelessWidget {
  const OnboardingPage(
      {required this.title,
      this.lead,
      this.header,
      this.children = const [],
      super.key});

  final String title;
  final String? lead;

  /// Posé au-dessus du titre (le nom de Kinos sur « Bienvenue »).
  final Widget? header;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (header != null) header!,
          Text(title, style: AppTypography.displayMedium),
          if (lead case final lead?) ...[
            const SizedBox(height: AppSpacing.xs),
            ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppOnboardingLayout.leadWidth),
              child: Text(lead,
                  style: Theme.of(context)
                      .textTheme
                      .bodyLarge
                      ?.copyWith(color: onboardingSecondary)),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          ...children,
        ],
      );
}

/// Un bouton du tutoriel, atteignable au clavier avec son anneau.
class OnboardingButton extends StatelessWidget {
  const OnboardingButton(
      {required this.label,
      required this.onPressed,
      this.primary = false,
      this.autofocus = false,
      this.focusNode,
      super.key});

  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onPressed == null ? AppOnboardingLayout.disabledOpacity : 1,
        child: FocusRing(
          borderRadius: AppMaterial.pill,
          onActivate: onPressed,
          autofocus: autofocus,
          focusNode: focusNode,
          child: ExcludeFocus(
            child: primary
                ? FilledButton(onPressed: onPressed, child: Text(label))
                : OutlinedButton(onPressed: onPressed, child: Text(label)),
          ),
        ),
      );
}

/// Une ligne « libellé … valeur ou commande ».
class OnboardingRow extends StatelessWidget {
  const OnboardingRow(
      {required this.label, required this.trailing, this.hint, super.key});

  final String label;
  final String? hint;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodyLarge),
                if (hint case final hint?)
                  Text(hint,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: onboardingSecondary)),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          trailing,
        ]),
      );
}
