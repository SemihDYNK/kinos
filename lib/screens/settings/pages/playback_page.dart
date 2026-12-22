import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/items/media_segments_model.dart';
import 'package:kinos/models/settings/video_player_settings.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/settings/rows/setting_options.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/bitrate_helper.dart';
import 'package:kinos/util/box_fit_extension.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/wrappers/pip_manager.dart';

@RoutePage()
class PlayerSettingsPage extends StatelessWidget {
  const PlayerSettingsPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const SettingsBody(SettingsPage.playback);
}

const _skipStep = 5;
const _boostStep = .25;

List<SettingsSection> playbackSections(BuildContext context, WidgetRef ref) {
  final l10n = context.localized;
  final settings = ref.watch(videoPlayerSettingsProvider);
  final notifier = ref.read(videoPlayerSettingsProvider.notifier);
  final atHome = ref.watch(connectivityStatusProvider).homeInternet;
  final user = ref.watch(userProvider.select((value) => value?.userSettings));
  final player = settings.wantedPlayer;
  final mobile = !AdaptiveLayout.of(context).isDesktop && !kIsWeb;
  final touch = AdaptiveLayout.inputDeviceOf(context) == InputDevice.touch;

  VideoPlayerSettingsModel now() => ref.read(videoPlayerSettingsProvider);

  return [
    SettingsSection('Qualité', [
      SettingRow.choice(
        label: 'À la maison',
        hint: atHome ? 'En ce moment' : null,
        dot: atHome ? true : null,
        words: '${l10n.homeStreamingQualityTitle} débit qualité diffusion',
        options: valueOptions(
            Bitrate.values,
            settings.maxHomeBitrate,
            (value) => value.label(context),
            (value) => notifier.state = now().copyWith(maxHomeBitrate: value)),
      ),
      SettingRow.choice(
        label: 'Ailleurs',
        hint: atHome ? null : 'En ce moment',
        dot: atHome ? null : true,
        words: '${l10n.internetStreamingQualityTitle} débit qualité diffusion',
        options: valueOptions(
            Bitrate.values,
            settings.maxInternetBitrate,
            (value) => value.label(context),
            (value) =>
                notifier.state = now().copyWith(maxInternetBitrate: value)),
      ),
    ]),
    SettingsSection('Enchaîner', [
      SettingRow.choice(
        label: 'Épisode suivant',
        words: '${l10n.settingsAutoNextTitle} ${l10n.settingsAutoNextDesc}',
        options: valueOptions(
            AutoNextType.values,
            settings.nextVideoType,
            (value) => switch (value) {
                  AutoNextType.off => 'Ne pas proposer',
                  AutoNextType.smart => 'Au générique',
                  AutoNextType.static => '30 s avant la fin',
                },
            (value) => notifier.state = now().copyWith(nextVideoType: value)),
      ),
      for (final entry in settings.segmentSkipSettings.entries
          .sorted((a, b) => b.key.index.compareTo(a.key.index)))
        SettingRow.choice(
          label: entry.key.label(context),
          words: '${l10n.mediaSegmentActions} passer',
          options: valueOptions(
              SegmentSkip.values,
              entry.value,
              (value) => switch (value) {
                    SegmentSkip.none => 'Ne rien faire',
                    SegmentSkip.askToSkip => 'Proposer',
                    SegmentSkip.skipOnce => 'Passer une fois',
                    SegmentSkip.skip => 'Passer seul',
                  },
              (value) => notifier.state = now().copyWith(segmentSkipSettings: {
                    ...now().segmentSkipSettings,
                    entry.key: value
                  })),
        ),
    ]),
    SettingsSection('Avancer et reculer', [
      if (user != null) ...[
        SettingRow.stepper(
          label: 'Reculer de',
          words: l10n.skipBackLength,
          value: '${user.skipBackDuration.inSeconds} s',
          onAdjust: (by) => ref.read(userProvider.notifier).setBackwardSpeed(
              ((ref
                              .read(userProvider)
                              ?.userSettings
                              ?.skipBackDuration
                              .inSeconds ??
                          0) +
                      by * _skipStep)
                  .clamp(5, 120)),
        ),
        SettingRow.stepper(
          label: 'Avancer de',
          words: l10n.skipForwardLength,
          value: '${user.skipForwardDuration.inSeconds} s',
          onAdjust: (by) => ref.read(userProvider.notifier).setForwardSpeed(
              ((ref
                              .read(userProvider)
                              ?.userSettings
                              ?.skipForwardDuration
                              .inSeconds ??
                          0) +
                      by * _skipStep)
                  .clamp(5, 120)),
        ),
      ],
      SettingRow.toggle(
        label:
            touch ? l10n.enableSpeedBoostTitle : 'Accélérer en tenant Espace',
        words: '${l10n.enableSpeedBoostTitle} ${l10n.enableSpeedBoostDesc}',
        on: settings.enableSpeedBoost,
        onChanged: notifier.setEnableSpeedBoost,
      ),
      if (settings.enableSpeedBoost)
        SettingRow.stepper(
          label: 'Vitesse tenue',
          words: l10n.speedBoostRateTitle,
          value:
              '${settings.speedBoostRate.toStringAsFixed(2).replaceFirst('.', ',')}×',
          onAdjust: (by) => notifier.setSpeedBoostRate(
              ((now().speedBoostRate + by * _boostStep) * 100)
                      .round()
                      .clamp(25, 300) /
                  100),
        ),
      if (touch) ...[
        SettingRow.toggle(
          label: l10n.enableDoubleTapSeekTitle,
          hint: l10n.enableDoubleTapSeekDesc,
          on: settings.enableDoubleTapSeek,
          onChanged: notifier.setEnableDoubleTapSeek,
        ),
        SettingRow.toggle(
          label: l10n.enableEdgeGesturesTitle,
          hint: l10n.enableEdgeGesturesDesc,
          on: settings.enableEdgeGestures,
          onChanged: notifier.setEnableEdgeGestures,
        ),
        SettingRow.toggle(
          label: l10n.reverseEdgeGesturesTitle,
          hint: l10n.reverseEdgeGesturesDesc,
          on: settings.reverseEdgeGestures,
          onChanged: notifier.setReverseEdgeGestures,
        ),
      ],
    ]),
    SettingsSection('Image et son', [
      if (mobile)
        SettingRow.toggle(
          label: l10n.videoScalingFillScreenTitle,
          hint: settings.fillScreen
              ? l10n.videoScalingFillScreenNotif
              : l10n.videoScalingFillScreenDesc,
          on: settings.fillScreen,
          onChanged: (value) => notifier.setFillScreen(value),
        ),
      if (pipPlatformSupported)
        SettingRow.toggle(
          label: l10n.pictureInPictureAutoTitle,
          hint: l10n.pictureInPictureSubtitle,
          on: settings.enablePictureInPicture,
          onChanged: notifier.setEnablePictureInPicture,
        ),
      SettingRow.choice(
        label: 'Cadrage',
        words: '${l10n.videoScaling} format image',
        options: valueOptions(
            BoxFit.values,
            settings.videoFit,
            (value) => switch (value) {
                  BoxFit.contain => 'Entière',
                  BoxFit.cover => "Remplir l'écran",
                  BoxFit.fill => 'Étirer',
                  BoxFit.none => "Taille d'origine",
                  _ => value.label(context),
                },
            notifier.setFitType),
      ),
      if (!kIsWeb && player != PlayerOptions.nativePlayer)
        SettingRow.toggle(
          label: 'Bords flous',
          hint: "Prolonge l'image dans les bandes noires. "
              'Demande plus à la carte graphique',
          words: l10n.playerSettingsAmbientBlurTitle,
          on: settings.ambientBlur,
          onChanged: notifier.setAmbientBlur,
        ),
      if (player == PlayerOptions.libMPV)
        SettingRow.toggle(
          label: 'Fondu du son à la pause',
          words: '${l10n.settingsPlayerPlayPauseFadeTitle} '
              '${l10n.settingsPlayerPlayPauseFadeDesc}',
          on: settings.enablePlayPauseFade,
          onChanged: notifier.setEnablePlayPauseFade,
        ),
    ]),
  ];
}
