import 'package:flutter/material.dart';

import 'package:kinos/onboarding/onboarding_steps.dart';
import 'package:kinos/onboarding/onboarding_strings.dart';
import 'package:kinos/onboarding/steps/onboarding_page.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/screens/shared/kinos_glass_mark.dart';

class WelcomeStep extends StatelessWidget {
  const WelcomeStep({required this.steps, super.key});

  final List<OnboardingStep> steps;

  @override
  Widget build(BuildContext context) => OnboardingPage(
        // Le logo complet, pas le nom en toutes lettres.
        header: const Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.xl),
          child: KinosGlassWordmark(width: AppOnboardingLayout.wordmarkWidth),
        ),
        title: OnboardingStrings.welcomeTitle,
        lead: OnboardingStrings.welcomeLead,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final step in steps)
                if (step != OnboardingStep.welcome &&
                    step != OnboardingStep.done)
                  DecoratedBox(
                    decoration: BoxDecoration(
                        borderRadius: AppMaterial.pill,
                        border: Border.all(color: AppMaterial.edge)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
                      child: Text(OnboardingStrings.step(step),
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: onboardingSecondary)),
                    ),
                  ),
            ],
          ),
        ],
      );
}
