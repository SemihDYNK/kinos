import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/settings/video_player_settings.dart';
import 'package:kinos/providers/arguments_provider.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/settings/home_settings_provider.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/settings/rows/setting_options.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/screens/video_player/components/video_player_options_sheet.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';

@RoutePage()
class AdvancedSettingsPage extends StatelessWidget {
  const AdvancedSettingsPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const SettingsBody(SettingsPage.advanced);
}

const _bufferStep = 16;
const _defaultPageSize = 500;

List<SettingsSection> advancedSections(BuildContext context, WidgetRef ref) {
  final l10n = context.localized;
  final video = ref.watch(videoPlayerSettingsProvider);
  final videoNotifier = ref.read(videoPlayerSettingsProvider.notifier);
  final client = ref.watch(clientSettingsProvider);
  final clientNotifier = ref.read(clientSettingsProvider.notifier);
  final sizes =
      ref.watch(homeSettingsProvider.select((value) => value.layoutStates));
  final modes =
      ref.watch(homeSettingsProvider.select((value) => value.screenLayouts));
  final arguments = ref.watch(argumentsStateProvider);
  final input = AdaptiveLayout.inputDeviceOf(context);
  final player = video.wantedPlayer;
  final defaultPlayer = '${l10n.defaultLabel} '
      '(${PlayerOptions.platformDefaults.label(context)})';

  /// Au moins une valeur reste cochée.
  Set<T> flip<T>(Set<T> values, T value) => values.contains(value)
      ? (values.length == 1 ? values : ({...values}..remove(value)))
      : {...values, value};

  return [
    SettingsSection('Lecteur vidéo', [
      // Sous Linux, mpv est le seul moteur autorisé : pas de sélecteur.
      if (PlayerOptions.available.length != 1 &&
          (kIsWeb || defaultTargetPlatform != TargetPlatform.linux))
        SettingRow.choice(
          label: 'Moteur',
          hint: 'Sur Windows et macOS seulement',
          words: '${l10n.playerSettingsBackendTitle} mpv mdk',
          options: [
            SettingOption(
                defaultPlayer,
                () => videoNotifier.state = ref
                    .read(videoPlayerSettingsProvider)
                    .copyWith(playerOptions: null),
                selected: video.playerOptions == null),
            for (final entry in PlayerOptions.available)
              SettingOption(
                  entry.label(context),
                  () => videoNotifier.state = ref
                      .read(videoPlayerSettingsProvider)
                      .copyWith(playerOptions: entry),
                  selected: video.playerOptions == entry),
          ],
        ),
      if (player == PlayerOptions.libMPV) ...[
        SettingRow.toggle(
          label: 'Accélération matérielle',
          hint: 'Conseillée',
          words: '${l10n.settingsPlayerVideoHWAccelTitle} gpu',
          on: video.hardwareAccel,
          onChanged: videoNotifier.setHardwareAccel,
        ),
        SettingRow.stepper(
          label: 'Mémoire tampon',
          hint: 'Plus grande si la connexion coupe',
          words: l10n.settingsPlayerBufferSizeTitle,
          value: '${video.bufferSize} Mo',
          onAdjust: (by) => videoNotifier.setBufferSize(
              (ref.read(videoPlayerSettingsProvider).bufferSize +
                      by * _bufferStep)
                  .clamp(16, 512)),
        ),
        if (!kIsWeb)
          SettingRow.toggle(
            label: 'Rendu fidèle des sous-titres',
            hint: 'Pour les styles des animés',
            words: '${l10n.settingsPlayerNativeLibassAccelTitle} libass',
            on: video.useLibass,
            onChanged: videoNotifier.setUseLibass,
          ),
      ],
      if (player == PlayerOptions.nativePlayer)
        SettingRow.toggle(
          label: l10n.mediaTunnelingTitle,
          hint: l10n.mediaTunnelingDesc,
          on: video.enableTunneling,
          onChanged: videoNotifier.setMediaTunneling,
        ),
      if (arguments.leanBackMode)
        SettingRow.choice(
          label: l10n.playerSettingsScreensaverTitle,
          hint: l10n.playerSettingsScreensaverDesc,
          options: valueOptions(Screensaver.values, video.screensaver,
              (value) => value.label(context), videoNotifier.setScreensaver),
        ),
      if (player == PlayerOptions.libMDK)
        SettingRow.toggle(
          label: l10n.advancedVideoOptionsTitle,
          hint: l10n.advancedVideoOptionsDesc,
          on: video.enableAdvancedVideoOptions,
          onChanged: (value) {
            videoNotifier.setEnableAdvancedVideoOptions(value);
            ref.read(videoPlayerProvider.notifier).init();
          },
        ),
      if (!AdaptiveLayout.of(context).isDesktop &&
          !kIsWeb &&
          !arguments.htpcMode)
        SettingRow(
          label: l10n.playerSettingsOrientationTitle,
          hint: l10n.playerSettingsOrientationDesc,
          onTap: () => showOrientationOptions(context, ref),
        ),
    ]),
    SettingsSection('Commandes', [
      SettingRow.toggle(
        label: 'Touches multimédia du clavier',
        words: l10n.settingsEnableOsMediaControls,
        on: client.enableMediaKeys,
        onChanged: clientNotifier.setMediaKeys,
      ),
      if (input == InputDevice.pointer)
        SettingRow.toggle(
          label: 'Faire défiler en glissant à la souris',
          words: l10n.mouseDragSupport,
          on: client.mouseDragSupport,
          onChanged: (value) => clientNotifier
              .update((current) => current.copyWith(mouseDragSupport: value)),
        ),
      if (input == InputDevice.dPad)
        SettingRow.toggle(
          label: l10n.clientSettingsUseSystemIMETitle,
          hint: l10n.clientSettingsUseSystemIMEDesc,
          on: client.useSystemIME,
          onChanged: clientNotifier.useSystemIME,
        ),
      if (defaultTargetPlatform == TargetPlatform.android)
        SettingRow.toggle(
          label: l10n.leanBackModeTitle,
          hint: '${l10n.leanBackModeDesc}\n${l10n.leanBackModeInfo}',
          on: client.forceLeanBackMode,
          onChanged: clientNotifier.setForceLeanBackMode,
        ),
    ]),
    SettingsSection('Interface', [
      SettingRow.choice(
        label: "Taille de l'interface",
        hint: 'Celles que Kinos peut prendre selon la fenêtre',
        words: l10n.settingsLayoutSizesTitle,
        multiple: true,
        options: [
          for (final size in ViewSize.values)
            SettingOption(
                size.label(context),
                () => ref.read(homeSettingsProvider.notifier).setViewSize(
                    flip(ref.read(homeSettingsProvider).layoutStates, size)),
                selected: sizes.contains(size)),
        ],
      ),
      SettingRow.choice(
        label: 'Panneaux',
        words: l10n.settingsLayoutModesTitle,
        multiple: true,
        options: [
          for (final mode in LayoutMode.values)
            SettingOption(
                mode.label(context),
                () => ref.read(homeSettingsProvider.notifier).setLayoutModes(
                    flip(ref.read(homeSettingsProvider).screenLayouts, mode)),
                selected: modes.contains(mode)),
        ],
      ),
      SettingRow.toggle(
        label: 'Images floues pendant le chargement',
        words: l10n.settingsBlurredPlaceholderTitle,
        on: client.blurPlaceHolders,
        onChanged: clientNotifier.setBlurPlaceholders,
      ),
      SettingRow.stepper(
        label: 'Titres chargés à la fois',
        words: l10n.libraryPageSizeTitle,
        value: client.libraryPageSize == 0
            ? 'Tous'
            : '${client.libraryPageSize ?? _defaultPageSize}',
        onAdjust: (by) => clientNotifier.update((current) => current.copyWith(
            libraryPageSize:
                ((current.libraryPageSize ?? _defaultPageSize) + by * 100)
                    .clamp(0, 2000))),
      ),
    ]),
    if (kDebugMode)
      SettingsSection('Développement', [
        SettingRow(
          label: "Vider le cache d'images",
          onTap: PaintingBinding.instance.imageCache.clear,
        ),
        SettingRow(
          label: l10n.clearAllSettings,
          danger: true,
          onTap: () async {
            final router = context.router;
            final clear = await confirmInPanel(context,
                title: l10n.clearAllSettingsQuestion,
                body: l10n.unableToReverseAction,
                accept: l10n.clear,
                danger: true);
            if (!clear) return;
            await ref.read(sharedPreferencesProvider).clear();
            router.push(LoginRoute());
          },
        ),
      ]),
  ];
}
