import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/onboarding/intro_preview.dart';
import 'package:kinos/onboarding/steps/tint_preview.dart';
import 'package:kinos/providers/dashboard/hero_items_provider.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/screens/settings/rows/image_choice.dart';
import 'package:kinos/screens/settings/rows/setting_options.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/services/startup_session.dart';
import 'package:kinos/services/startup_sounds.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/light_mode.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/localization_helper.dart';

@RoutePage()
class AppearanceSettingsPage extends StatelessWidget {
  const AppearanceSettingsPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const SettingsBody(SettingsPage.appearance);
}

const _posterStep = .05;

List<SettingsSection> appearanceSections(BuildContext context, WidgetRef ref) {
  final l10n = context.localized;
  final settings = ref.watch(clientSettingsProvider);
  final notifier = ref.read(clientSettingsProvider.notifier);
  final vivid = ref.watch(detailTintVividProvider);
  final style = ref.watch(startupIntroStyleProvider);
  final sound = ref.watch(startupSoundProvider);
  final locale = settings.selectedLocale ??
      WidgetsBinding.instance.platformDispatcher.locale;

  return [
    SettingsSection("Teinte de l'accueil et des fiches", wide: true, [
      SettingRow.block(
        label: "Teinte de l'accueil et des fiches",
        words: 'couleur ambiance fond bridée discrète vive',
        child: ImageChoices([
          for (final value in [false, true])
            ImageChoice(
              label: value ? 'Vive' : 'Bridée',
              hint: value
                  ? "Comme une pochette d'album"
                  : 'La couleur du film, discrète',
              selected: vivid == value,
              onTap: () => setDetailTintVivid(ref, value),
              child: TintPreview(vivid: value),
            ),
        ]),
      ),
    ]),
    SettingsSection('Intro', wide: true, [
      SettingRow.block(
        label: l10n.settingsStartupStyleTitle,
        words: 'animation ${l10n.settingsStartupStyleDesc}',
        child: ImageChoices([
          for (final (value, image) in const [
            (StartupIntroStyle.films, 'films'),
            (StartupIntroStyle.galaxy, 'galaxy'),
            (StartupIntroStyle.aurora, 'aurora'),
          ])
            ImageChoice(
              label: startupIntroStyleLabel(context, value),
              selected: style == value,
              onTap: () => setStartupIntroStyle(ref, value),
              child: Image.asset('assets/intro/stills/$image.jpg',
                  fit: BoxFit.cover),
            ),
        ]),
      ),
    ]),
    SettingsSection('Au démarrage', [
      SettingRow.choice(
        label: 'Animation',
        hint: l10n.settingsStartupIntroDesc,
        words: '${l10n.settingsStartupIntroTitle} intro démarrage',
        options: valueOptions(
            StartupIntroMode.values,
            ref.watch(startupIntroModeProvider),
            (mode) => startupIntroModeLabel(context, mode),
            (mode) => setStartupIntroMode(ref, mode)),
      ),
      SettingRow.toggle(
        label: "Son de l'intro",
        words: 'démarrage ${l10n.settingsStartupSoundDesc}',
        on: sound,
        onChanged: (value) => setStartupSound(ref, value),
      ),
      SettingRow(
        label: "Voir l'intro choisie",
        words: 'aperçu animation démarrage',
        onTap: () => showIntroPreview(context,
            style: ref.read(startupIntroStyleProvider),
            brief: ref.read(startupIntroModeProvider) == StartupIntroMode.quick,
            sound: ref.read(startupSoundProvider)),
      ),
    ]),
    SettingsSection('Petit PC', [
      SettingRow.choice(
        label: 'Mode léger',
        hint: lightModeHint(ref.watch(lightModeProvider)),
        words: 'performance lent ralentissement fluidité économie effets '
            'petit pc portable',
        options: valueOptions(
            LightMode.values,
            ref.watch(lightModeProvider),
            lightModeLabel,
            (mode) => setLightMode(ref, mode),
            hint: lightModeHint),
      ),
    ]),
    SettingsSection('Affichage', [
      SettingRow.choice(
        label: 'Langue de Kinos',
        words: l10n.displayLanguage,
        value: _languageName(locale),
        options: [
          for (final entry in AppLocalizations.supportedLocales)
            SettingOption(
              _languageName(entry),
              () => notifier
                  .update((state) => state.copyWith(selectedLocale: entry)),
              selected: entry == locale,
            ),
        ],
      ),
      SettingRow.toggle(
        label: 'Flouter les épisodes à venir',
        hint: l10n.settingsBlurEpisodesDesc,
        words: 'spoil divulgâcher ${l10n.settingsBlurEpisodesTitle}',
        on: settings.blurUpcomingEpisodes,
        onChanged: notifier.setBlurEpisodes,
      ),
    ]),
    SettingsSection('Affiches', [
      SettingRow.block(
        label: 'Aperçu des affiches',
        words: 'jaquettes taille zoom',
        child: PosterStrip(size: settings.posterSize),
      ),
      SettingRow.stepper(
        label: l10n.settingsPosterSize,
        words: 'jaquettes zoom',
        value: '${(settings.posterSize * 100).round()} %',
        onAdjust: (by) => notifier.update((current) => current.copyWith(
            posterSize: ((current.posterSize + by * _posterStep) * 100)
                    .round()
                    .clamp(50, 150) /
                100)),
      ),
      SettingRow.toggle(
        label: AdaptiveLayout.of(context).isDesktop
            ? 'Curseur de taille dans la bibliothèque'
            : l10n.settingsPosterPinch,
        words: 'zoom affiches',
        on: settings.pinchPosterZoom,
        onChanged: (value) => notifier
            .update((current) => current.copyWith(pinchPosterZoom: value)),
      ),
    ]),
  ];
}

String _languageName(Locale locale) {
  try {
    return lookupAppLocalizations(locale).nativeName;
  } catch (_) {
    return 'English';
  }
}

String lightModeLabel(LightMode mode) => switch (mode) {
      LightMode.off => 'Désactivé',
      LightMode.medium => 'Moyen',
      LightMode.strong => 'Fort',
    };

String lightModeHint(LightMode mode) => switch (mode) {
      LightMode.off => 'Tous les effets',
      LightMode.medium => 'Sans halo ni fond maillé, intro rapide, aperçu '
          'de la barre du lecteur par le serveur seulement',
      LightMode.strong => 'En plus : verre sans flou, intro simple, image '
          'du lecteur mise à l\'échelle au plus simple',
    };

String startupIntroModeLabel(BuildContext context, StartupIntroMode mode) =>
    switch (mode) {
      StartupIntroMode.auto => context.localized.startupIntroAuto,
      StartupIntroMode.full => context.localized.startupIntroFull,
      StartupIntroMode.quick => context.localized.startupIntroQuick,
      StartupIntroMode.legacy => context.localized.startupIntroLegacy,
    };

String startupIntroStyleLabel(BuildContext context, StartupIntroStyle style) =>
    switch (style) {
      StartupIntroStyle.aurora => context.localized.startupStyleAurora,
      // Son nom, le même dans toutes les langues.
      StartupIntroStyle.films => '1.0',
      StartupIntroStyle.galaxy => context.localized.startupStyleGalaxy,
    };

/// Les affiches de la bibliothèque à la taille choisie.
class PosterStrip extends ConsumerWidget {
  const PosterStrip({required this.size, super.key});
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final images = [
      for (final item in ref.watch(heroItemsProvider).valueOrNull ?? const [])
        if (item.getPosters?.primary case final image?) image
    ];
    if (images.isEmpty) return const SizedBox.shrink();
    final height = AppSettings.posterStripHeight * size / 1.5;
    return ExcludeSemantics(
      child: Container(
        height: AppSettings.posterStripHeight,
        margin: EdgeInsets.fromLTRB(AppSettings.rowPadding.left, AppSpacing.sm,
            AppSettings.rowPadding.right, AppSpacing.xs),
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.bottomLeft,
            maxWidth: double.infinity,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final image in images)
                  AnimatedContainer(
                    duration: AppMotion.enabled(context)
                        ? AppDurations.selection
                        : Duration.zero,
                    curve: AppMotion.easeOut,
                    width: height * 2 / 3,
                    height: height,
                    margin: const EdgeInsets.only(right: AppSpacing.sm),
                    clipBehavior: Clip.antiAlias,
                    decoration: const BoxDecoration(
                        borderRadius: AppRadii.cardBorder,
                        color: AppColors.surface),
                    child: Image(
                      image: image.imageProvider,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
