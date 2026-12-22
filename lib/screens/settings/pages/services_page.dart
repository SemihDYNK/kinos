import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/anilist/anilist_account_dialog.dart';
import 'package:kinos/anilist/anilist_runtime.dart';
import 'package:kinos/arr/models/arr_service.dart';
import 'package:kinos/arr/providers/arr_providers.dart';
import 'package:kinos/arr/providers/qbittorrent_providers.dart';
import 'package:kinos/arr/screens/arr_settings_screen.dart';
import 'package:kinos/letterboxd/friends/letterboxd_friends_dialog.dart';
import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart';
import 'package:kinos/letterboxd/letterboxd_import_controller.dart'
    show letterboxdImportProvider;
import 'package:kinos/letterboxd/letterboxd_import_dialog.dart';
import 'package:kinos/letterboxd/letterboxd_providers.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/screens/settings/widgets/tmdb_key_dialog.dart';
import 'package:kinos/services/tmdb_key_store.dart';
import 'package:kinos/upcoming/upcoming_providers.dart';
import 'package:kinos/upcoming/upcoming_strings.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

@RoutePage()
class ServicesSettingsPage extends StatelessWidget {
  const ServicesSettingsPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const SettingsBody(SettingsPage.services);
}

const _linked = 'Relié';
const _notLinked = 'Non relié';

List<SettingsSection> servicesSections(BuildContext context, WidgetRef ref) {
  final l10n = context.localized;
  final import = ref.watch(letterboxdImportProvider);
  final films =
      ref.watch(letterboxdSnapshotProvider).valueOrNull?.records.length ?? 0;
  final friends = ref.watch(letterboxdFriendsAccountProvider).valueOrNull;
  final anilist = ref.watch(anilistConnectionProvider).valueOrNull != null;
  final tmdb = ref.watch(tmdbApiKeyProvider).valueOrNull != null;
  final seerr = ref.watch(userProvider
      .select((value) => value?.seerrCredentials?.isConfigured ?? false));
  final upcoming = ref.watch(upcomingProvider.select((s) => s.enabled));
  final region =
      ref.watch(upcomingProvider.select((s) => s.settings?.region)) ?? 'FR';

  SettingRow arr(ArrService service, String hint) {
    final linked =
        ref.watch(arrCredentialsProvider(service)).valueOrNull?.isConfigured ??
            false;
    return SettingRow(
      label: service.label,
      hint: hint,
      words: 'url clé api connexion téléchargement',
      value: linked ? _linked : _notLinked,
      dot: linked,
      onTap: () => showKinosWindow<void>(context,
          builder: (_) => KinosWindow(
              title: service.label,
              scrolls: true,
              kind: hint,
              child: ArrServiceSettingsCard(service: service))),
    );
  }

  final torrent =
      ref.watch(qbittorrentCredentialsProvider).valueOrNull?.isConfigured ??
          false;

  return [
    SettingsSection('Votre journal', [
      SettingRow(
        label: l10n.letterboxdTitle,
        // Un import en cours (même fenêtre fermée) montre sa progression.
        hint: import.busy
            ? (import.total > 0
                ? 'Import en cours · ${import.done} / ${import.total} films'
                : 'Import en cours…')
            : null,
        words: 'import journal notes ${l10n.letterboxdHint}',
        value: films > 0 ? '$films films' : _notLinked,
        dot: films > 0,
        onTap: () => showLetterboxdImportDialog(context),
      ),
      SettingRow(
        label: 'Amis Letterboxd',
        hint: 'Leurs notes sur les fiches des films',
        words: 'pseudo comptes suivis',
        value: friends?.username ?? _notLinked,
        dot: friends != null,
        onTap: () => showLetterboxdFriendsDialog(context),
      ),
      SettingRow(
        label: l10n.anilistTitle,
        words: 'anime ${l10n.anilistAccount}',
        value: anilist ? _linked : _notLinked,
        dot: anilist,
        onTap: () => showAnilistAccountDialog(context),
      ),
    ]),
    if (seerr)
      SettingsSection('À venir', [
        SettingRow.toggle(
          label: UpcomingStrings.settingsTitle,
          hint: 'Sorties de vos suivis et de vos goûts',
          words: UpcomingStrings.settingsDesc,
          on: upcoming,
          onChanged: ref.read(upcomingProvider.notifier).setEnabled,
        ),
        if (upcoming)
          SettingRow.choice(
            label: 'Pays des sorties',
            words: 'pays région sorties',
            value: UpcomingStrings.regionName(region),
            options: [
              for (final MapEntry(key: code, value: name)
                  in UpcomingStrings.regions.entries)
                SettingOption(name,
                    () => ref.read(upcomingProvider.notifier).setRegion(code),
                    selected: code == region),
            ],
          ),
      ]),
    SettingsSection('Téléchargement', [
      arr(ArrService.radarr, 'Films'),
      arr(ArrService.sonarr, 'Séries'),
      SettingRow(
        label: 'qBittorrent',
        hint: 'Mettre en pause et reprendre un téléchargement',
        words: 'client torrent connexion',
        value: torrent ? _linked : _notLinked,
        dot: torrent,
        onTap: () => showKinosWindow<void>(context,
            builder: (_) => const KinosWindow(
                title: 'qBittorrent',
                scrolls: true,
                kind: 'Une seule instance, partagée par Radarr et Sonarr. '
                    'Sert à mettre en pause et à reprendre un téléchargement.',
                child: QBittorrentSettingsCard())),
      ),
    ]),
    SettingsSection('Images', [
      SettingRow(
        label: 'Affiches TMDB',
        hint: "Toutes les affiches d'un film au partage d'une séance",
        words: 'clé api images partage séance',
        value: tmdb ? 'Clé enregistrée' : 'Facultatif',
        dot: tmdb,
        onTap: () => showTmdbKeyDialog(context),
      ),
    ]),
  ];
}
