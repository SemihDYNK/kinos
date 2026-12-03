import 'package:flutter/material.dart';

import 'package:kinos/anilist/anilist_account_dialog.dart';
import 'package:kinos/onboarding/onboarding_steps.dart';
import 'package:kinos/onboarding/onboarding_strings.dart';
import 'package:kinos/onboarding/steps/onboarding_page.dart';
import 'package:kinos/theme/app_theme.dart';

class AnilistStep extends StatelessWidget {
  const AnilistStep({super.key});

  @override
  Widget build(BuildContext context) => OnboardingPage(
        title: OnboardingStrings.step(OnboardingStep.anilist),
        children: const [
          SizedBox(
              width: AppOnboardingLayout.formWidth,
              child: AnilistAccountPanel()),
        ],
      );
}
