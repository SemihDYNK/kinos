import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/settings/client_settings_model.dart';
import 'package:kinos/models/settings/video_player_settings.dart';
import 'package:kinos/onboarding/onboarding_strings.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/servers_screen.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/screens/settings/widgets/settings_owner_header.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/upcoming/upcoming_providers.dart';
import 'package:kinos/upcoming/upcoming_strings.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/localization_helper.dart';

/// Un réglage que la recherche peut proposer. [page] est le titre de sa
/// page ; [words] aide à le trouver sans être affiché.
class SettingsSearchEntry {
  const SettingsSearchEntry(
      {required this.label,
      required this.page,
      required this.route,
      this.words = ''});
  final String label;
  final String page;
  final PageRouteInfo route;
  final String words;
}

const _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', //
  'ë': 'e', 'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u',
  'ü': 'u', 'œ': 'oe', '’': "'",
};

/// Minuscules, sans accents.
String foldSettingsText(String text) => text
    .toLowerCase()
    .split('')
    .map((letter) => _accents[letter] ?? letter)
    .join();

/// Les réglages qui contiennent tous les mots de [query] : d'abord ceux dont
/// le libellé commence par la recherche, puis ceux dont le libellé la
/// contient, puis ceux que seule leur description rapproche.
List<SettingsSearchEntry> searchSettings(
    List<SettingsSearchEntry> entries, String query) {
  final folded = foldSettingsText(query.trim());
  if (folded.isEmpty) return const [];
  final words = folded.split(RegExp(r'\s+'));
  final ranked = <(int, SettingsSearchEntry)>[];
  for (final entry in entries) {
    final label = foldSettingsText(entry.label);
    final all = '$label ${foldSettingsText('${entry.page} ${entry.words}')}';
    if (!words.every(all.contains)) continue;
    ranked.add((
      label.startsWith(folded)
          ? 0
          : words.every(label.contains)
              ? 1
              : 2,
      entry
    ));
  }
  return [
    for (var rank = 0; rank < 3; rank++)
      for (final (value, entry) in ranked)
        if (value == rank) entry
  ];
}

/// Les réglages visibles sur cet appareil et pour ce profil, dans l'ordre
/// des pages. Une nouvelle ligne de réglage s'ajoute aussi ici, avec la même
/// condition d'affichage.
List<SettingsSearchEntry> settingsSearchEntries(
    BuildContext context, WidgetRef ref) {
  final l10n = context.localized;
  final desktop = AdaptiveLayout.of(context).isDesktop;
  final input = AdaptiveLayout.inputDeviceOf(context);
  final user = ref.watch(userProvider);
  final player = ref
      .watch(videoPlayerSettingsProvider.select((value) => value.wantedPlayer));
  final upcoming = ref.watch(upcomingProvider.select((s) => s.enabled));
  final seerr = user?.seerrCredentials?.isConfigured ?? false;
  final servers = ref.watch(
      currentProfileProvider.select((profile) => profile?.servers.length ?? 1));
  const seerrWords = 'demandes overseerr jellyseerr';

  List<SettingsSearchEntry> page(
          String title, PageRouteInfo route, List<(String, String)> rows) =>
      [
        for (final (label, words) in rows)
          SettingsSearchEntry(
              label: label, page: title, route: route, words: words)
      ];

  return [
    ...page(l10n.managementApplication, const ClientSettingsRoute(), [
      (l10n.displayLanguage, ''),
      (
        "Teinte de l'accueil et des fiches",
        'couleur ambiance fond bridée vive'
      ),
      (l10n.settingsStartupIntroTitle, l10n.settingsStartupIntroDesc),
      (l10n.settingsStartupStyleTitle, l10n.settingsStartupStyleDesc),
      ("Aperçu de l'intro", 'animation démarrage'),
      (l10n.settingsStartupSoundTitle, l10n.settingsStartupSoundDesc),
      (
        l10n.settingsBlurredPlaceholderTitle,
        l10n.settingsBlurredPlaceholderDesc
      ),
      (
        l10n.settingsBlurEpisodesTitle,
        '${l10n.settingsBlurEpisodesDesc} spoil'
      ),
      (
        desktop ? l10n.settingsShowScaleSlider : l10n.settingsPosterPinch,
        'zoom'
      ),
      (l10n.settingsPosterSize, 'jaquettes zoom'),
      (l10n.libraryPageSizeTitle, l10n.libraryPageSizeDesc),
      ("Rangées de l'accueil", 'genre réalisateur studio collection'),
      (l10n.settingsNextUpCutoffDays, 'à suivre'),
      (
        l10n.clientSettingsShowAllCollectionsTitle,
        l10n.clientSettingsShowAllCollectionsDesc
      ),
      ('Recalculer les recommandations', ''),
      ('Vider le cache de la bibliothèque', 'recharger'),
      (
        l10n.settingsEnableOsMediaControls,
        l10n.settingsEnableOsMediaControlsDesc
      ),
      if (input == InputDevice.pointer) (l10n.mouseDragSupport, 'souris'),
      (l10n.incognitoModeGlobal, l10n.incognitoModeDesc),
      (l10n.lockscreen, l10n.timeOut),
      if (input != InputDevice.touch)
        for (final key in GlobalHotKeys.values)
          (key.label(context), '${l10n.keyboardShortCuts} touche'),
      if ((user?.canDownload ?? false) && !kIsWeb) ...[
        if (desktop) (l10n.downloadsPath, l10n.downloadsTitle),
        if (!desktop)
          (
            l10n.clientSettingsRequireWifiTitle,
            l10n.clientSettingsRequireWifiDesc
          ),
        ('Qualité', l10n.downloadsTitle),
        (l10n.maxConcurrentDownloadsTitle, l10n.maxConcurrentDownloadsDesc),
      ],
      (l10n.settingsLayoutSizesTitle, l10n.settingsLayoutSizesDesc),
      (l10n.settingsLayoutModesTitle, l10n.settingsLayoutModesDesc),
    ]),
    ...page(l10n.settingsProfileTitle, const ProfileSettingsRoute(), [
      ('Photo de profil', 'avatar image'),
      ('Nom du profil', 'renommer pseudo tickets'),
      (serversTitle, 'jellyfin ajouter relier ami'),
      (l10n.settingSecurityApplockTitle, l10n.settingsSecurity),
      (l10n.password, l10n.settingsSecurity),
      (l10n.settingsProfileSubtitleLanguage, l10n.subtitles),
      (l10n.settingsProfileSubtitleMode, l10n.subtitles),
      ('Préférence de piste audio', 'langue'),
      if (servers < 2) (l10n.seerr, seerrWords),
      if (seerr) ...[
        (UpcomingStrings.settingsTitle, UpcomingStrings.settingsDesc),
        if (upcoming) (UpcomingStrings.regionTitle, 'pays'),
      ],
      (l10n.anilistTitle, 'anime'),
      (l10n.letterboxdTitle, 'import journal notes'),
      ('Amis Letterboxd', 'notes'),
      ('Affiches TMDB', 'clé api images partage séance'),
      (OnboardingStrings.replay, OnboardingStrings.replayHint),
      (l10n.settingsLocalUrlTitle, 'adresse serveur réseau'),
      (accountIncognitoLabel, l10n.incognitoModeDesc),
    ]),
    ...page(serversTitle, const ServersRoute(), [
      ('Ajouter un serveur', 'jellyfin relier ami'),
      if (servers > 1) (l10n.seerr, seerrWords),
    ]),
    ...page(l10n.settingsPlayerTitle, const PlayerSettingsRoute(), [
      (l10n.videoScaling, 'format image'),
      (l10n.settingsAutoNextTitle, l10n.settingsAutoNextDesc),
      if (player == PlayerOptions.libMPV)
        (
          l10n.settingsPlayerPlayPauseFadeTitle,
          l10n.settingsPlayerPlayPauseFadeDesc
        ),
      if (!kIsWeb && player != PlayerOptions.nativePlayer)
        (
          l10n.playerSettingsAmbientBlurTitle,
          l10n.playerSettingsAmbientBlurDesc
        ),
      (
        l10n.homeStreamingQualityTitle,
        '${l10n.homeStreamingQualityDesc} débit'
      ),
      (
        l10n.internetStreamingQualityTitle,
        '${l10n.internetStreamingQualityDesc} débit'
      ),
      for (final segment in ref
          .watch(videoPlayerSettingsProvider
              .select((value) => value.segmentSkipSettings))
          .keys)
        (segment.label(context), '${l10n.mediaSegmentActions} passer'),
      (l10n.rememberAudioSelections, l10n.rememberAudioSelectionsDesc),
      (l10n.rememberSubtitleSelections, l10n.rememberSubtitleSelectionsDesc),
      (
        l10n.settingsPlayerCustomSubtitlesTitle,
        l10n.settingsPlayerCustomSubtitlesDesc
      ),
      if (user?.userSettings != null) ...[
        (l10n.skipBackLength, l10n.navigation),
        (l10n.skipForwardLength, l10n.navigation),
      ],
      (l10n.enableSpeedBoostTitle, l10n.enableSpeedBoostDesc),
      if (input != InputDevice.touch)
        for (final key in VideoHotKeys.values)
          (key.label(context), '${l10n.keyboardShortCuts} touche'),
      if (PlayerOptions.available.length != 1 &&
          (kIsWeb || defaultTargetPlatform != TargetPlatform.linux))
        (l10n.playerSettingsBackendTitle, 'moteur mpv mdk'),
      if (player == PlayerOptions.libMPV) ...[
        (
          l10n.settingsPlayerVideoHWAccelTitle,
          l10n.settingsPlayerVideoHWAccelDesc
        ),
        (l10n.settingsPlayerBufferSizeTitle, l10n.settingsPlayerBufferSizeDesc),
        if (!kIsWeb)
          (
            l10n.settingsPlayerNativeLibassAccelTitle,
            l10n.settingsPlayerNativeLibassAccelDesc
          ),
      ],
    ]),
    ...page('Radarr et Sonarr', const ArrSettingsRoute(), [
      ('Radarr', 'films url clé api connexion'),
      ('Sonarr', 'séries url clé api connexion'),
    ]),
    ...page(l10n.about, const AboutSettingsRoute(), [
      (l10n.about, 'kinos version mise à jour ${l10n.latestReleases}'),
    ]),
  ];
}
