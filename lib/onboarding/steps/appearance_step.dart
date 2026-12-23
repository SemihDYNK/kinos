import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/onboarding/intro_preview.dart';
import 'package:kinos/onboarding/onboarding_steps.dart';
import 'package:kinos/onboarding/onboarding_strings.dart';
import 'package:kinos/onboarding/steps/choice_card.dart';
import 'package:kinos/onboarding/steps/onboarding_page.dart';
import 'package:kinos/onboarding/steps/tint_preview.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/screens/settings/pages/appearance_page.dart'
    show startupIntroModeLabel, startupIntroStyleLabel;
import 'package:kinos/screens/settings/settings_list_tile.dart';
import 'package:kinos/services/startup_session.dart';
import 'package:kinos/services/startup_sounds.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/item_actions.dart';

/// Teinte, intro, langue et vignettes sans spoil. Chaque choix passe par le
/// même réglage que la page des réglages.
class AppearanceStep extends ConsumerWidget {
  const AppearanceStep({super.key});

  static List<Color> _swatch(StartupIntroStyle style) => switch (style) {
        StartupIntroStyle.galaxy => AppOnboardingLayout.introGalaxy,
        StartupIntroStyle.films => AppOnboardingLayout.introFilms,
        StartupIntroStyle.aurora => AppOnboardingLayout.introAurora,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(clientSettingsProvider);
    final notifier = ref.read(clientSettingsProvider.notifier);
    final style = ref.watch(startupIntroStyleProvider);
    final locale = settings.selectedLocale ?? Localizations.localeOf(context);
    final section = Theme.of(context)
        .textTheme
        .labelLarge
        ?.copyWith(color: onboardingSecondary);
    return OnboardingPage(
      title: OnboardingStrings.step(OnboardingStep.appearance),
      lead: OnboardingStrings.appearanceLead,
      children: [
        Text(OnboardingStrings.tintLabel, style: section),
        const SizedBox(height: AppSpacing.xs),
        const TintChoice(),
        const SizedBox(height: AppSpacing.lg),
        Text(OnboardingStrings.introLabel, style: section),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppOnboardingLayout.choiceSpacing,
          runSpacing: AppOnboardingLayout.choiceSpacing,
          children: [
            for (final value in [
              StartupIntroStyle.films,
              StartupIntroStyle.galaxy,
              StartupIntroStyle.aurora,
            ])
              ChoiceCard(
                label: startupIntroStyleLabel(context, value),
                selected: value == style,
                width: AppOnboardingLayout.introCardWidth,
                onTap: () => setStartupIntroStyle(ref, value),
                child: Container(
                  height: AppOnboardingLayout.introCardHeight,
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: _swatch(value))),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        OnboardingButton(
          label: OnboardingStrings.introPreview,
          onPressed: () => showIntroPreview(context,
              style: ref.read(startupIntroStyleProvider),
              brief:
                  ref.read(startupIntroModeProvider) == StartupIntroMode.quick,
              sound: ref.read(startupSoundProvider)),
        ),
        const SizedBox(height: AppSpacing.sm),
        SettingsListTileEnum(
          label: const Text(OnboardingStrings.introMode),
          current: startupIntroModeLabel(
              context, ref.watch(startupIntroModeProvider)),
          itemBuilder: (context) => [
            for (final mode in StartupIntroMode.values)
              ItemActionButton(
                label: Text(startupIntroModeLabel(context, mode)),
                action: () => setStartupIntroMode(ref, mode),
              ),
          ],
        ),
        SettingsListTileCheckbox(
          label: const Text(OnboardingStrings.introSound),
          value: ref.watch(startupSoundProvider),
          onChanged: (value) =>
              setStartupSound(ref, value ?? !ref.read(startupSoundProvider)),
        ),
        SettingsListTileEnum(
          label: const Text(OnboardingStrings.language),
          currentWidget: Localizations.override(
            context: context,
            locale: locale,
            child: Builder(
                builder: (context) => Text(context.localized.nativeName)),
          ),
          itemBuilder: (context) => [
            for (final entry in AppLocalizations.supportedLocales)
              ItemActionButton(
                label: Localizations.override(
                  context: context,
                  locale: entry,
                  child: Builder(
                      builder: (context) => Text(
                          '${context.localized.nativeName} (${entry.toDisplayCode()})')),
                ),
                action: () => notifier.update(
                    (current) => current.copyWith(selectedLocale: entry)),
              ),
          ],
        ),
        SettingsListTileCheckbox(
          label: const Text(OnboardingStrings.spoilers),
          subLabel: const Text(OnboardingStrings.spoilersHint),
          value: settings.blurUpcomingEpisodes,
          onChanged: (value) =>
              notifier.setBlurEpisodes(value ?? !settings.blurUpcomingEpisodes),
        ),
      ],
    );
  }
}
