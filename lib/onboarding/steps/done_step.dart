import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/onboarding/onboarding_status.dart';
import 'package:kinos/onboarding/onboarding_steps.dart';
import 'package:kinos/onboarding/onboarding_strings.dart';
import 'package:kinos/onboarding/steps/onboarding_page.dart';
import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/screens/settings/client_sections/client_settings_visual.dart'
    show startupIntroStyleLabel;
import 'package:kinos/services/startup_session.dart';
import 'package:kinos/theme/app_theme.dart';

/// Le récapitulatif : ce qui est réglé, et un raccourci vers ce qui manque.
class DoneStep extends ConsumerWidget {
  const DoneStep({required this.steps, required this.onGo, super.key});

  final List<OnboardingStep> steps;
  final ValueChanged<OnboardingStep> onGo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final configured = ref.watch(onboardingConfiguredProvider);
    final value = Theme.of(context).textTheme.bodyLarge;
    return OnboardingPage(
      title: OnboardingStrings.doneTitle,
      lead: OnboardingStrings.doneLead,
      children: [
        OnboardingRow(
          label: OnboardingStrings.doneTint,
          trailing: Text(
              ref.watch(detailTintVividProvider)
                  ? OnboardingStrings.tintVivid
                  : OnboardingStrings.tintDull,
              style: value),
        ),
        OnboardingRow(
          label: OnboardingStrings.doneIntro,
          trailing: Text(
              startupIntroStyleLabel(
                  context, ref.watch(startupIntroStyleProvider)),
              style: value),
        ),
        for (final step in steps)
          if (step.isService)
            OnboardingRow(
              label: OnboardingStrings.step(step),
              trailing: configured.contains(step)
                  ? Text(OnboardingStrings.active,
                      style: value?.copyWith(color: AppColors.success))
                  : OnboardingButton(
                      label: OnboardingStrings.configure,
                      onPressed: () => onGo(step)),
            ),
      ],
    );
  }
}
