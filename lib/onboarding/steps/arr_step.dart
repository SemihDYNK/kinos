import 'package:flutter/material.dart';

import 'package:kinos/arr/models/arr_service.dart';
import 'package:kinos/arr/screens/arr_settings_screen.dart';
import 'package:kinos/arr/widgets/arr_desktop_scope.dart';
import 'package:kinos/onboarding/onboarding_steps.dart';
import 'package:kinos/onboarding/onboarding_strings.dart';
import 'package:kinos/onboarding/steps/onboarding_page.dart';
import 'package:kinos/theme/app_theme.dart';

/// Radarr et Sonarr côte à côte ; qBittorrent reste dans les réglages.
class ArrStep extends StatelessWidget {
  const ArrStep({super.key});

  @override
  Widget build(BuildContext context) => OnboardingPage(
        title: OnboardingStrings.step(OnboardingStep.arr),
        lead: OnboardingStrings.arrLead,
        children: [
          ArrDesktopScope(
            child: LayoutBuilder(builder: (context, constraints) {
              const cards = [
                ArrServiceSettingsCard(service: ArrService.radarr),
                ArrServiceSettingsCard(service: ArrService.sonarr),
              ];
              if (constraints.maxWidth <
                  AppOnboardingLayout.arrColumnsMinWidth) {
                return const Column(spacing: AppSpacing.md, children: cards);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.md,
                children: [for (final card in cards) Expanded(child: card)],
              );
            }),
          ),
        ],
      );
}
