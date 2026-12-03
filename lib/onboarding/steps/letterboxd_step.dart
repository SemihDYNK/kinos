import 'package:flutter/material.dart';

import 'package:kinos/letterboxd/friends/letterboxd_friends_dialog.dart';
import 'package:kinos/letterboxd/letterboxd_import_dialog.dart';
import 'package:kinos/onboarding/onboarding_steps.dart';
import 'package:kinos/onboarding/onboarding_strings.dart';
import 'package:kinos/onboarding/steps/onboarding_page.dart';
import 'package:kinos/theme/app_theme.dart';

/// Le pseudo (amis et journal), puis l'import de l'historique, dans sa
/// fenêtre habituelle par-dessus le tutoriel.
class LetterboxdStep extends StatelessWidget {
  const LetterboxdStep({super.key});

  @override
  Widget build(BuildContext context) => OnboardingPage(
        title: OnboardingStrings.step(OnboardingStep.letterboxd),
        children: [
          const SizedBox(
              width: AppOnboardingLayout.formWidth,
              child: LetterboxdFriendsPanel()),
          const SizedBox(height: AppSpacing.lg),
          Text(OnboardingStrings.letterboxdHistory,
              style: Theme.of(context)
                  .textTheme
                  .labelLarge
                  ?.copyWith(color: onboardingSecondary)),
          OnboardingRow(
            label: OnboardingStrings.letterboxdImport,
            hint: OnboardingStrings.letterboxdImportHint,
            trailing: OnboardingButton(
                label: OnboardingStrings.letterboxdImportButton,
                onPressed: () => showLetterboxdImportDialog(context)),
          ),
        ],
      );
}
