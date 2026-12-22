import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/syncing/transcode_download_model.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/sync/background_download_provider.dart';
import 'package:kinos/providers/sync_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/settings/rows/setting_options.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/bitrate_helper.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/size_formatting.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';

@RoutePage()
class DownloadsSettingsPage extends StatelessWidget {
  const DownloadsSettingsPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const SettingsBody(SettingsPage.downloads);
}

/// La place prise par les téléchargements.
final _usedSpaceProvider = FutureProvider.autoDispose<int>(
    (ref) => ref.watch(syncProvider.notifier).directorySize);

List<SettingsSection> downloadsSections(BuildContext context, WidgetRef ref) {
  final allowed =
      ref.watch(userProvider.select((value) => value?.canDownload ?? false));
  if (!allowed || kIsWeb) return const [];
  final l10n = context.localized;
  final settings = ref.watch(clientSettingsProvider);
  final notifier = ref.read(clientSettingsProvider.notifier);
  final folder = ref.watch(syncProvider.notifier).savePath;
  final desktop = AdaptiveLayout.of(context).isDesktop;
  final quality = settings.transcodeDownloadModel;

  void setQuality(
          TranscodeDownloadModel Function(TranscodeDownloadModel) change) =>
      notifier.update((current) => current.copyWith(
          transcodeDownloadModel: change(current.transcodeDownloadModel)));

  Future<void> pickFolder() async {
    if (folder != null) {
      final change = await confirmInPanel(context,
          title: l10n.pathEditTitle,
          body: l10n.pathEditDesc,
          accept: l10n.change);
      if (!change) return;
    }
    final picked = await FilePicker.platform.getDirectoryPath(
        dialogTitle: l10n.pathEditSelect, initialDirectory: folder);
    if (picked != null) await notifier.setSyncPath(picked);
  }

  return [
    SettingsSection('Sur cet appareil', [
      if (desktop)
        SettingRow(
          label: 'Dossier',
          hint: folder ?? 'Aucun dossier choisi',
          words: '${l10n.downloadsPath} ${l10n.downloadsTitle}',
          onTap: pickFolder,
          menu: [
            if (folder?.isNotEmpty ?? false) ...[
              SettingOption('Changer de dossier', pickFolder),
              SettingOption('Oublier ce dossier', () async {
                final clear = await confirmInPanel(context,
                    title: l10n.pathClearTitle,
                    body: l10n.pathEditDesc,
                    accept: l10n.clear,
                    danger: true);
                if (clear) await notifier.setSyncPath(null);
              }),
            ],
          ],
        ),
      SettingRow(
        label: 'Espace utilisé',
        words: l10n.downloadsSyncedData,
        value: switch (ref.watch(_usedSpaceProvider).valueOrNull) {
          null => '…',
          0 => 'Rien',
          final int size => size.byteFormat ?? '…',
        },
      ),
      SettingRow(
        label: 'Tout supprimer',
        words: '${l10n.downloadsTitle} vider',
        danger: true,
        onTap: () async {
          final clear = await confirmInPanel(context,
              title: l10n.downloadsClearTitle,
              body: l10n.downloadsClearDesc,
              accept: l10n.clear,
              danger: true);
          if (!clear) return;
          await ref.read(syncProvider.notifier).removeAllSyncedData();
          ref.invalidate(_usedSpaceProvider);
        },
      ),
    ]),
    SettingsSection('Nouveaux téléchargements', [
      // Le Wi-Fi n'a de sens que sur un appareil mobile.
      if (!desktop)
        SettingRow.toggle(
          label: l10n.clientSettingsRequireWifiTitle,
          hint: l10n.clientSettingsRequireWifiDesc,
          on: settings.requireWifi,
          onChanged: notifier.setRequireWifi,
        ),
      SettingRow.choice(
        label: 'Qualité',
        words: '${l10n.downloadsTitle} conversion transcodage',
        options: [
          SettingOption(l10n.qualityOptionsOriginal,
              () => setQuality((m) => m.copyWith(enabled: false)),
              hint: 'Le fichier du serveur, tel quel',
              selected: !quality.enabled),
          SettingOption(
              'Convertie', () => setQuality((m) => m.copyWith(enabled: true)),
              hint: 'Plus légère, préparée par le serveur',
              selected: quality.enabled),
        ],
      ),
      if (quality.enabled) ...[
        SettingRow.choice(
          label: l10n.bitrateLabel,
          options: valueOptions(
              Bitrate.values.where((value) => value != Bitrate.auto),
              quality.maxBitrate,
              (value) => value.label(context),
              (value) => setQuality((m) => m.copyWith(maxBitrate: value))),
        ),
        SettingRow.choice(
          label: l10n.resolutionLabel,
          options: valueOptions(
              MaxHeight.values,
              quality.maxHeight,
              (value) => value.label,
              (value) => setQuality((m) => m.copyWith(maxHeight: value))),
        ),
        SettingRow.choice(
          label: l10n.videoCodecLabel,
          options: valueOptions(
              VideoCodec.values,
              quality.videoCodec,
              (value) => value.name.toUpperCase(),
              (value) => setQuality((m) => m.copyWith(videoCodec: value))),
        ),
        SettingRow.choice(
          label: l10n.audioCodecLabel,
          options: valueOptions(
              AudioCodec.values,
              quality.audioCodec,
              (value) => value.name.toUpperCase(),
              (value) => setQuality((m) => m.copyWith(audioCodec: value))),
        ),
        SettingRow.choice(
          label: l10n.containerLabel,
          options: valueOptions(
              VideoContainer.values,
              quality.container,
              (value) => value.name.toUpperCase(),
              (value) => setQuality((m) => m.copyWith(container: value))),
        ),
      ],
      SettingRow.stepper(
        label: 'En même temps',
        words: '${l10n.maxConcurrentDownloadsTitle} ${l10n.downloadsTitle}',
        value: settings.maxConcurrentDownloads == 0
            ? 'Sans limite'
            : '${settings.maxConcurrentDownloads}',
        onAdjust: (by) {
          final value =
              (ref.read(clientSettingsProvider).maxConcurrentDownloads + by)
                  .clamp(0, 20);
          notifier.update(
              (current) => current.copyWith(maxConcurrentDownloads: value));
          ref
              .read(backgroundDownloaderProvider.notifier)
              .setMaxConcurrent(value);
        },
      ),
    ]),
  ];
}
