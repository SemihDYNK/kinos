import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/settings/pages/about_page.dart';
import 'package:kinos/screens/settings/pages/advanced_page.dart';
import 'package:kinos/screens/settings/pages/appearance_page.dart';
import 'package:kinos/screens/settings/pages/downloads_page.dart';
import 'package:kinos/screens/settings/pages/home_page.dart';
import 'package:kinos/screens/settings/pages/languages_page.dart';
import 'package:kinos/screens/settings/pages/playback_page.dart';
import 'package:kinos/screens/settings/pages/profile_page.dart';
import 'package:kinos/screens/settings/pages/servers_page.dart';
import 'package:kinos/screens/settings/pages/services_page.dart';
import 'package:kinos/screens/settings/pages/shortcuts_page.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';

/// Des réglages qui vont ensemble, sous un titre.
class SettingsSection {
  const SettingsSection(this.title, this.rows,
      {this.note, this.wide = false, this.replacesTitle = false});
  final String title;
  final List<SettingRow> rows;

  /// Une phrase sous les lignes : état, avertissement.
  final String? note;

  /// Au-dessus des colonnes, sur toute la largeur.
  final bool wide;

  /// Tient lieu de titre à la page (le nom du profil).
  final bool replacesTitle;
}

typedef SettingsSections = List<SettingsSection> Function(
    BuildContext context, WidgetRef ref);

/// Les pages des réglages, dans l'ordre de la liste de gauche.
enum SettingsPage {
  profile('Profil', 'Vous', ProfileSettingsRoute(), profileSections),
  servers('Serveurs', 'Vous', ServersRoute(), serversSections),
  services('Services', 'Vous', ServicesSettingsRoute(), servicesSections),
  appearance(
      'Apparence', 'Kinos', AppearanceSettingsRoute(), appearanceSections),
  home('Accueil', 'Kinos', HomeSettingsRoute(), homeSections),
  playback('Lecture', 'Kinos', PlayerSettingsRoute(), playbackSections),
  languages('Langues et sous-titres', 'Kinos', LanguagesSettingsRoute(),
      languagesSections),
  shortcuts('Raccourcis', 'Kinos', ShortcutsSettingsRoute(), shortcutsSections),
  downloads(
      'Téléchargements', 'Kinos', DownloadsSettingsRoute(), downloadsSections),
  advanced('Avancé', '', AdvancedSettingsRoute(), advancedSections),
  about('À propos', '', AboutSettingsRoute(), aboutSections);

  const SettingsPage(this.title, this.group, this.route, this._sections);
  final String title;

  /// Le groupe de la liste ; vide pour les pages du bas.
  final String group;
  final PageRouteInfo route;
  final SettingsSections _sections;

  /// Les sections qui ont au moins une ligne sur cet appareil et ce profil.
  List<SettingsSection> sections(BuildContext context, WidgetRef ref) => [
        for (final section in _sections(context, ref))
          if (section.rows.isNotEmpty) section
      ];

  /// Une page sans réglage ici (téléchargements refusés, écran tactile sans
  /// clavier) ne se montre pas.
  static List<SettingsPage> visible(BuildContext context, WidgetRef ref) => [
        for (final page in values)
          if (page.sections(context, ref).isNotEmpty) page
      ];
}
