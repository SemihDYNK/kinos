import 'package:flutter/material.dart';

import 'package:kinos/onboarding/onboarding_steps.dart';
import 'package:kinos/onboarding/onboarding_strings.dart';
import 'package:kinos/onboarding/steps/onboarding_page.dart';
import 'package:kinos/theme/app_theme.dart';

class WelcomeStep extends StatelessWidget {
  const WelcomeStep({required this.steps, super.key});

  final List<OnboardingStep> steps;

  @override
  Widget build(BuildContext context) => OnboardingPage(
        header: const Padding(
          padding: EdgeInsets.only(bottom: AppSpacing.md),
          child: Text(OnboardingStrings.welcomeMark,
              style: AppTypography.heroEditorial),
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
