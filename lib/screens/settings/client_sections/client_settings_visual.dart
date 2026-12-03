import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/onboarding/intro_preview.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/screens/settings/settings_list_tile.dart';
import 'package:kinos/screens/settings/widgets/settings_label_divider.dart';
import 'package:kinos/screens/settings/widgets/settings_list_group.dart';
import 'package:kinos/screens/shared/input_fields.dart';
import 'package:kinos/services/startup_session.dart';
import 'package:kinos/services/startup_sounds.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/item_actions.dart';

/// Langue et affichage des jaquettes.
///
/// Le thème est unique (sombre, sans accent) : ni mode, ni couleur, ni
/// variante de schéma ne sont proposés. Les réglages du fond flouté et de la
/// barre du haut ne concernent que l'ancienne disposition TV et ne sont plus
/// exposés.
List<Widget> buildClientSettingsVisual(
  BuildContext context,
  WidgetRef ref,
  TextEditingController libraryPageSizeController,
) {
  final clientSettings = ref.watch(clientSettingsProvider);
  final notifier = ref.read(clientSettingsProvider.notifier);
  Locale currentLocale = WidgetsBinding.instance.platformDispatcher.locale;
  return settingsListGroup(
    context,
    SettingsLabelDivider(label: context.localized.settingsVisual),
    [
      SettingsListTileEnum(
        label: Text(context.localized.displayLanguage),
        currentWidget: Localizations.override(
          context: context,
          locale: ref.watch(clientSettingsProvider.select((value) => (value.selectedLocale ?? currentLocale))),
          child: Builder(builder: (context) {
            String language = "English";
            try {
              language = context.localized.nativeName;
            } catch (_) {}
            return Text(language);
          }),
        ),
        itemBuilder: (context) {
          return [
            ...AppLocalizations.supportedLocales.map(
              (entry) => ItemActionButton(
                label: Localizations.override(
                  context: context,
                  locale: entry,
                  child: Builder(builder: (context) {
                    return Text("${context.localized.nativeName} (${entry.toDisplayCode()})");
                  }),
                ),
                action: () => notifier.update((state) => state.copyWith(selectedLocale: entry)),
              ),
            )
          ];
        },
      ),
      SettingsListTileEnum(
        label: const Text("Teinte de l'accueil et des fiches"),
        subLabel: const Text(
            "La couleur tirée de l'image d'un film ou d'une série : discrète, ou vive comme une pochette d'album."),
        current: ref.watch(detailTintVividProvider) ? 'Vive' : 'Bridée',
        itemBuilder: (context) => [
          ItemActionButton(
            label: const Text('Bridée'),
            action: () => setDetailTintVivid(ref, false),
          ),
          ItemActionButton(
            label: const Text('Vive'),
            action: () => setDetailTintVivid(ref, true),
          ),
        ],
      ),
      SettingsListTileEnum(
        label: Text(context.localized.settingsStartupIntroTitle),
        subLabel: Text(context.localized.settingsStartupIntroDesc),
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
      SettingsListTileEnum(
        label: Text(context.localized.settingsStartupStyleTitle),
        subLabel: Text(context.localized.settingsStartupStyleDesc),
        current: startupIntroStyleLabel(
            context, ref.watch(startupIntroStyleProvider)),
        itemBuilder: (context) => [
          for (final style in StartupIntroStyle.values)
            ItemActionButton(
              label: Text(startupIntroStyleLabel(context, style)),
              action: () => setStartupIntroStyle(ref, style),
            ),
        ],
      ),
      SettingsListTile(
        label: const Text("Aperçu de l'intro"),
        subLabel: const Text('Rejoue le style choisi en plein écran.'),
        onTap: () => showIntroPreview(context,
            style: ref.read(startupIntroStyleProvider),
            sound: ref.read(startupSoundProvider)),
      ),
      SettingsListTileCheckbox(
        label: Text(context.localized.settingsStartupSoundTitle),
        subLabel: Text(context.localized.settingsStartupSoundDesc),
        value: ref.watch(startupSoundProvider),
        onChanged: (value) =>
            setStartupSound(ref, value ?? !ref.read(startupSoundProvider)),
      ),
      SettingsListTileCheckbox(
        label: Text(context.localized.settingsBlurredPlaceholderTitle),
        subLabel: Text(context.localized.settingsBlurredPlaceholderDesc),
        value: clientSettings.blurPlaceHolders,
        onChanged: (value) => notifier.setBlurPlaceholders(value ?? !clientSettings.blurPlaceHolders),
      ),
      SettingsListTileCheckbox(
        label: Text(context.localized.settingsBlurEpisodesTitle),
        subLabel: Text(context.localized.settingsBlurEpisodesDesc),
        value: clientSettings.blurUpcomingEpisodes,
        onChanged: (value) => notifier.setBlurEpisodes(value ?? !clientSettings.blurUpcomingEpisodes),
      ),
      SettingsListTileCheckbox(
        label: Text(AdaptiveLayout.of(context).isDesktop
            ? context.localized.settingsShowScaleSlider
            : context.localized.settingsPosterPinch),
        value: clientSettings.pinchPosterZoom,
        onChanged: (value) => notifier.update(
          (current) => current.copyWith(pinchPosterZoom: value ?? !current.pinchPosterZoom),
        ),
      ),
      SettingsSliderTile(
        label: Text(context.localized.settingsPosterSize),
        valueLabel: "${(clientSettings.posterSize * 100).round()} %",
        min: 0.5,
        max: 1.5,
        divisions: 20,
        value: clientSettings.posterSize,
        onChanged: (value) => notifier.update((current) => current.copyWith(posterSize: value)),
      ),
      SettingsListTile(
        label: Text(context.localized.libraryPageSizeTitle),
        subLabel: Text(context.localized.libraryPageSizeDesc),
        trailing: IntInputField(
          controller: libraryPageSizeController,
          placeHolder: "500",
          onSubmitted: (value) => notifier.update(
            (current) => current.copyWith(libraryPageSize: value),
          ),
        ),
      ),
    ],
  );
}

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
      StartupIntroStyle.gallery => context.localized.startupStyleGallery,
      StartupIntroStyle.galaxy => context.localized.startupStyleGalaxy,
    };
