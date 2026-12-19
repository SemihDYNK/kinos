import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import 'package:kinos/screens/crash_screen/crash_screen.dart';
import 'package:kinos/screens/settings/settings_scaffold.dart';
import 'package:kinos/screens/settings/widgets/settings_update_information.dart';
import 'package:kinos/screens/shared/kinos_logo.dart';
import 'package:kinos/screens/shared/media/external_urls.dart';
import 'package:kinos/util/application_info.dart';
import 'package:kinos/util/list_padding.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/screens/shared/kinos_glass_mark.dart';

class _Socials {
  final String label;
  final String url;
  final FaIconData icon;

  const _Socials(this.label, this.url, this.icon);
}

const socials = [
  // TODO (hors dépôt) : remplacer par l'URL réelle du dépôt Kinos une
  // fois publié.
  _Socials(
    'Github',
    'https://github.com/DonutWare/Fladder',
    FontAwesomeIcons.githubAlt,
  ),
  // Pas d'équivalent Weblate pour Kinos — le lien menait au projet de
  // traduction communautaire de Fladder, pas au tien.
];

@RoutePage()
class AboutSettingsPage extends ConsumerWidget {
  const AboutSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final applicationInfo = ref.watch(applicationInfoProvider);

    return SettingsScaffold(
      label: "",
      items: [
        const Align(alignment: Alignment.centerLeft, child: KinosLogo()),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${applicationInfo.versionAndPlatform} · build ${applicationInfo.buildNumber}',
              style: AppTypography.body,
            ),
            const SizedBox(height: AppSpacing.xxs),
            const Text(
              'Fork de Fladder, par DonutWare · licence GPL-3.0',
              style: AppTypography.meta,
            ),
          ],
        ),
        // Pas de section sponsors ici : les liens de funding_model.dart
        // mènent aux comptes personnels des mainteneurs de Fladder —
        // les afficher sous "Kinos" laisserait croire qu'ils financent
        // ce fork. Le modèle reste disponible si tu veux y mettre les
        // tiens et rebrancher une section équivalente.
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final social in socials)
              OutlinedButton.icon(
                onPressed: () => launchUrl(context, social.url),
                icon: FaIcon(social.icon, size: AppSpacing.md),
                label: Text(social.label),
              ),
            OutlinedButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationIcon: const KinosGlassMark(size: 55),
                applicationVersion: applicationInfo.versionPlatformBuild,
                applicationLegalese: "Kinos — fork de Fladder par DonutWare",
                useRootNavigator: true,
              ),
              child: Text(context.localized.aboutLicenses),
            ),
            OutlinedButton(
              onPressed: () => showDialog(
                context: context,
                builder: (context) => const CrashScreen(),
              ),
              child: Text(context.localized.errorLogs),
            ),
          ],
        ),
        const SettingsUpdateInformation(),
      ].addInBetween(const SizedBox(height: AppSpacing.lg)),
    );
  }
}
