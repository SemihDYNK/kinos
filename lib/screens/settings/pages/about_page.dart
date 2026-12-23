import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/update_provider.dart';
import 'package:kinos/screens/crash_screen/crash_screen.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/screens/settings/widgets/settings_update_information.dart';
import 'package:kinos/screens/shared/kinos_glass_mark.dart';
import 'package:kinos/screens/shared/media/external_urls.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/update/kinos_updater.dart';
import 'package:kinos/update/update_dialog.dart';
import 'package:kinos/util/application_info.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/update_checker.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

@RoutePage()
class AboutSettingsPage extends ConsumerStatefulWidget {
  const AboutSettingsPage({super.key});

  @override
  ConsumerState<AboutSettingsPage> createState() => _AboutSettingsPageState();
}

class _AboutSettingsPageState extends ConsumerState<AboutSettingsPage> {
  @override
  void initState() {
    super.initState();
    // La nouvelle version est vue : son annonce s'éteint.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final latest = ref.read(updateProvider).latestRelease;
      if (latest == null ||
          ref.read(clientSettingsProvider).lastViewedUpdate == latest.version) {
        return;
      }
      ref
          .read(clientSettingsProvider.notifier)
          .update((value) => value.copyWith(lastViewedUpdate: latest.version));
    });
  }

  @override
  Widget build(BuildContext context) => const SettingsBody(SettingsPage.about);
}

/// Le code dont Kinos est issu.
const _sourceUrl = 'https://github.com/DonutWare/Fladder';

List<SettingsSection> aboutSections(BuildContext context, WidgetRef ref) {
  final info = ref.watch(applicationInfoProvider);
  final updates = ref.watch(updateProvider);
  final latest = updates.latestRelease;
  final newer = latest?.isNewerThanCurrent ?? false;
  final others = [
    for (final release in updates.lastRelease)
      if (release != latest) release
  ];
  final check = ref
      .watch(clientSettingsProvider.select((value) => value.checkForUpdates));

  void notes(String title, List<ReleaseInfo> releases) =>
      showKinosWindow<void>(context,
          builder: (_) => KinosWindow(
                title: title,
                scrolls: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.xs,
                  children: [
                    for (final release in releases)
                      UpdateInformation(
                          releaseInfo: release, expanded: releases.length == 1),
                  ],
                ),
              ));

  return [
    SettingsSection(
      'Kinos ${info.version}',
      note: '${info.versionAndPlatform} · build ${info.buildNumber}',
      [
        if (latest != null && newer && kinosCanSelfUpdate)
          SettingRow(
            label: 'Mettre à jour et redémarrer',
            hint: 'La version ${latest.version} est disponible',
            words: 'mise à jour',
            onTap: () => showUpdateDialog(context, latest),
          ),
        SettingRow.toggle(
          label: 'Chercher les mises à jour',
          hint: newer
              ? 'Une nouvelle version est disponible.'
              : 'Une fois, à chaque ouverture de Kinos.',
          words: 'vérifier automatiquement',
          on: check,
          onChanged: (value) => ref
              .read(clientSettingsProvider.notifier)
              .update((current) => current.copyWith(checkForUpdates: value)),
        ),
        if (latest != null)
          SettingRow(
            label: 'Nouveautés',
            words: 'version notes ${context.localized.latestReleases}',
            value: latest.version,
            onTap: () => notes('Nouveautés', [latest]),
          ),
        if (others.isNotEmpty)
          SettingRow(
            label: 'Versions précédentes',
            words: 'notes historique',
            onTap: () => notes('Versions précédentes', others),
          ),
      ],
    ),
    SettingsSection(
      'Projet',
      note: 'Fork de Fladder, par DonutWare · licence GPL-3.0',
      [
        SettingRow(
          label: 'Code source',
          words: 'github fladder',
          value: 'GitHub',
          onTap: () => launchUrl(context, _sourceUrl),
        ),
        SettingRow(
          label: context.localized.aboutLicenses,
          onTap: () => showLicensePage(
            context: context,
            applicationIcon: const KinosGlassMark(size: 55),
            applicationVersion: info.versionPlatformBuild,
            applicationLegalese: 'Kinos — fork de Fladder par DonutWare',
            useRootNavigator: true,
          ),
        ),
        SettingRow(
          label: context.localized.errorLogs,
          words: 'journaux erreurs plantage',
          onTap: () => showDialog(
              context: context, builder: (context) => const CrashScreen()),
        ),
      ],
    ),
  ];
}
