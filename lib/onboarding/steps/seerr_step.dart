import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/onboarding/onboarding_steps.dart';
import 'package:kinos/onboarding/onboarding_strings.dart';
import 'package:kinos/onboarding/steps/onboarding_page.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/settings/settings_list_tile.dart';
import 'package:kinos/screens/settings/widgets/seerr_connection_dialog.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/upcoming/upcoming_providers.dart';
import 'package:kinos/upcoming/upcoming_strings.dart';
import 'package:kinos/widgets/shared/item_actions.dart';

/// La connexion à Seerr, puis, une fois relié, la page Prochainement et sa
/// région.
class SeerrStep extends ConsumerWidget {
  const SeerrStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final configured = ref.watch(
        userProvider.select((u) => u?.seerrCredentials?.isConfigured ?? false));
    return OnboardingPage(
      title: OnboardingStrings.step(OnboardingStep.seerr),
      lead: OnboardingStrings.seerrLead,
      children: [
        const SizedBox(
            width: AppOnboardingLayout.formWidth, child: SeerrConnectionForm()),
        if (configured) ...[
          const SizedBox(height: AppSpacing.lg),
          const _Upcoming(),
        ],
      ],
    );
  }
}

class _Upcoming extends ConsumerWidget {
  const _Upcoming();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(upcomingProvider.select((s) => s.enabled));
    final region =
        ref.watch(upcomingProvider.select((s) => s.settings?.region)) ?? 'FR';
    final controller = ref.read(upcomingProvider.notifier);
    return Column(children: [
      SettingsListTileCheckbox(
        label: const Text(UpcomingStrings.settingsTitle),
        subLabel: const Text(UpcomingStrings.settingsDesc),
        value: enabled,
        onChanged: (value) => controller.setEnabled(value ?? !enabled),
      ),
      if (enabled)
        SettingsListTileEnum(
          label: const Text(UpcomingStrings.regionTitle),
          current: UpcomingStrings.regionName(region),
          itemBuilder: (context) => [
            for (final MapEntry(key: code, value: name)
                in UpcomingStrings.regions.entries)
              ItemActionButton(
                label: Text(name),
                action: () => controller.setRegion(code),
              ),
          ],
        ),
    ]);
  }
}
