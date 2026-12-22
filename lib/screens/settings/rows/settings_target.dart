import 'package:flutter/widgets.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/screens/settings/rows/settings_page.dart';

/// Le réglage choisi dans la recherche : sa page et son libellé.
class SettingsTarget {
  const SettingsTarget({required this.page, required this.label});
  final SettingsPage page;
  final String label;
}

/// Le réglage à montrer ; remis à vide une fois signalé.
final settingsTargetProvider = StateProvider<SettingsTarget?>((ref) => null);

/// La page qui porte les lignes ; nulle hors des réglages (tutoriel).
class SettingsPageScope extends InheritedWidget {
  const SettingsPageScope(
      {required this.page, required super.child, super.key});
  final SettingsPage page;

  static SettingsPage? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsPageScope>()?.page;

  @override
  bool updateShouldNotify(SettingsPageScope old) => old.page != page;
}
