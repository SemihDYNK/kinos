import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/settings/home_row_model.dart';
import 'package:kinos/providers/home_preferences_provider.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/settings/home_rows_provider.dart';
import 'package:kinos/recommendations/library_index/library_index_provider.dart';
import 'package:kinos/recommendations/providers/recommendation_providers.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/screens/settings/widgets/add_home_row.dart';
import 'package:kinos/screens/settings/widgets/home_preferences_editors.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';

@RoutePage()
class HomeSettingsPage extends ConsumerStatefulWidget {
  const HomeSettingsPage({super.key});

  @override
  ConsumerState<HomeSettingsPage> createState() => _HomeSettingsPageState();
}

class _HomeSettingsPageState extends ConsumerState<HomeSettingsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(homePreferencesProvider.notifier).load();
    });
  }

  @override
  Widget build(BuildContext context) => const SettingsBody(SettingsPage.home);
}

const _cutoffStep = 5;
const _defaultCutoff = 14;
const _cacheDays = [1, 3, 7, 14, 30];

/// Un nouveau calcul des recommandations vient d'être demandé.
final _recomputingProvider = StateProvider.autoDispose<bool>((ref) => false);

List<SettingsSection> homeSections(BuildContext context, WidgetRef ref) {
  final l10n = context.localized;
  final settings = ref.watch(clientSettingsProvider);
  final notifier = ref.read(clientSettingsProvider.notifier);
  final rows = ref.watch(homeRowsProvider);
  final library = ref.watch(homePreferencesProvider);
  final recomputing = ref.watch(_recomputingProvider);

  Future<void> recompute() async {
    final busy = ref.read(_recomputingProvider.notifier);
    busy.state = true;
    try {
      await forceRecommendationRecompute(ref);
      if (!context.mounted) return;
      KinosSnack.show(
          "Recommandations : nouveau calcul au prochain retour à l'accueil",
          context: context);
    } finally {
      if (busy.mounted) busy.state = false;
    }
  }

  return [
    SettingsSection('Rangées', [
      for (final (index, row) in rows.indexed)
        _homeRow(context, ref, row,
            first: index == 0, last: index == rows.length - 1),
      SettingRow(
        label: 'Ajouter une rangée',
        hint: 'Un réalisateur, un studio, une collection, un genre',
        words: 'accueil décennie',
        onTap: () => showAddHomeRow(context),
      ),
    ]),
    SettingsSection('Continuer à regarder', [
      SettingRow.stepper(
        label: 'Oublier une série après',
        hint: 'Sans nouvel épisode regardé',
        words: '${l10n.settingsNextUpCutoffDays} à suivre',
        value: '${settings.nextUpDateCutoff?.inDays ?? _defaultCutoff} jours',
        onAdjust: (by) => notifier.update((current) => current.copyWith(
            nextUpDateCutoff: Duration(
                days: ((current.nextUpDateCutoff?.inDays ?? _defaultCutoff) +
                        by * _cutoffStep)
                    .clamp(1, 730)))),
      ),
    ]),
    SettingsSection('Ajouts récents', [
      SettingRow.toggle(
        label: 'Masquer ce qui est déjà vu',
        words: l10n.hidePlayedInLatestTitle,
        on: library.hidePlayedInLatest,
        onChanged: library.loading
            ? null
            : (value) async {
                final preferences = ref.read(homePreferencesProvider.notifier);
                preferences.setHidePlayedInLatest(value);
                final result = await preferences.save();
                if (result.isSuccess) return;
                preferences.revert();
                if (context.mounted) {
                  KinosSnack.show("Le serveur n'a pas gardé ce réglage",
                      context: context);
                }
              },
      ),
      SettingRow(
        label: 'Bibliothèques et leur ordre',
        hint: 'Et les dossiers à regrouper',
        words: '${l10n.libraryOrderTitle} ${l10n.groupedFoldersTitle}',
        value: library.orderedLibraryIds.isEmpty
            ? null
            : '${library.orderedLibraryIds.length}',
        onTap: () => showLibraryOrder(context),
      ),
      SettingRow.toggle(
        label: 'Montrer toutes les collections',
        hint: 'Même celles que Kinos ne sait pas lire',
        words: l10n.clientSettingsShowAllCollectionsTitle,
        on: settings.showAllCollectionTypes,
        onChanged: (value) => notifier.update(
            (current) => current.copyWith(showAllCollectionTypes: value)),
      ),
    ]),
    SettingsSection("Si l'accueil semble faux", [
      SettingRow(
        label: 'Refaire les recommandations',
        hint: recomputing
            ? 'Nouveau calcul demandé…'
            : 'Sinon elles changent une fois par jour',
        words: 'recalculer',
        onTap: recomputing ? null : recompute,
      ),
      SettingRow(
        label: 'Recharger la bibliothèque',
        hint: 'Si une rangée montre un contenu périmé',
        words: 'vider le cache',
        onTap: () async {
          await clearLibraryIndex(ref.read);
          if (!context.mounted) return;
          KinosSnack.show(
              'Bibliothèque rechargée en entier au prochain accueil',
              context: context);
        },
      ),
    ]),
  ];
}

SettingRow _homeRow(BuildContext context, WidgetRef ref, HomeRowModel row,
    {required bool first, required bool last}) {
  final notifier = ref.read(homeRowsProvider.notifier);
  final days = int.tryParse(row.params['cacheDays'] ?? '') ?? 7;
  void move(int by) {
    if (by < 0 ? first : last) return;
    by < 0 ? notifier.moveUp(row.id) : notifier.moveDown(row.id);
  }

  Widget arrow(IconData icon, String label, int by, bool enabled) => Tooltip(
        message: label,
        child: InkResponse(
          canRequestFocus: false,
          radius: AppSettings.stepButton / 2,
          onTap: enabled ? () => move(by) : null,
          child: SizedBox.square(
            dimension: AppSettings.stepButton,
            child: Opacity(
                opacity: enabled ? 1 : .3,
                child: Icon(icon, size: AppDetailLayout.popoverCheckSize)),
          ),
        ),
      );

  return SettingRow.toggle(
    // Déplacée, la rangée garde le focus.
    key: ValueKey(row.id),
    label: row.title,
    hint: row.title == row.type.label ? null : row.type.label,
    words: 'rangée accueil',
    on: row.enabled,
    onChanged: (_) => notifier.toggle(row.id),
    onMove: move,
    trailing: Material(
      type: MaterialType.transparency,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        arrow(Icons.keyboard_arrow_up_rounded, 'Monter', -1, !first),
        arrow(Icons.keyboard_arrow_down_rounded, 'Descendre', 1, !last),
      ]),
    ),
    menu: [
      if (!first) SettingOption('Monter', () => move(-1)),
      if (!last) SettingOption('Descendre', () => move(1)),
      if (row.type == HomeRowType.seerrDiscovery)
        for (final value in _cacheDays)
          SettingOption(context.localized.discoveryCacheDays(value),
              () => notifier.setDiscoveryCacheDays(row.id, value),
              selected: value == days),
      SettingOption('Supprimer', () => notifier.remove(row.id)),
    ],
  );
}
