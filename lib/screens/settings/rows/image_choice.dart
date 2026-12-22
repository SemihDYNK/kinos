import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';

/// Un choix qui se voit : son image, son nom dessous.
class ImageChoice {
  const ImageChoice(
      {required this.label,
      required this.selected,
      required this.onTap,
      required this.child,
      this.hint});
  final String label;
  final String? hint;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
}

const _ring = AppSettings.choiceRing + AppSettings.choiceRingGap;

/// Des choix sur image, côte à côte ; un anneau blanc entoure celui retenu.
class ImageChoices extends StatelessWidget {
  const ImageChoices(this.choices, {super.key});
  final List<ImageChoice> choices;

  @override
  Widget build(BuildContext context) => Padding(
        // L'anneau déborde : c'est l'image qui s'aligne sur le texte.
        padding: EdgeInsets.fromLTRB(AppSettings.rowPadding.left - _ring,
            AppSpacing.xs, AppSettings.rowPadding.right - _ring, AppSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (index, choice) in choices.indexed) ...[
              if (index > 0) const SizedBox(width: AppSpacing.lg),
              Expanded(child: _Choice(choice)),
            ],
          ],
        ),
      );
}

class _Choice extends StatelessWidget {
  const _Choice(this.choice);
  final ImageChoice choice;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: choice.selected,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FocusRing(
              borderRadius: AppSettings.choiceOuterRadius,
              posterMotion: true,
              onActivate: choice.onTap,
              child: AnimatedContainer(
                duration: AppMotion.enabled(context)
                    ? AppDurations.selection
                    : Duration.zero,
                padding: const EdgeInsets.all(AppSettings.choiceRingGap),
                decoration: BoxDecoration(
                  borderRadius: AppSettings.choiceOuterRadius,
                  border: Border.all(
                      width: AppSettings.choiceRing,
                      color: choice.selected
                          ? AppColors.focus
                          : AppColors.focus.withValues(alpha: 0)),
                ),
                child: ClipRRect(
                  borderRadius: AppSettings.choiceRadius,
                  child: AspectRatio(
                      aspectRatio: AppSettings.choiceRatio,
                      child: choice.child),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: _ring),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(choice.label, style: AppSettings.label),
                  if (choice.hint != null)
                    Text(choice.hint!,
                        style: AppSettings.hint
                            .copyWith(color: AppSettings.softer)),
                ],
              ),
            ),
          ],
        ),
      );
}
