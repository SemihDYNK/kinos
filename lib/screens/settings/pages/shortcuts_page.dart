import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/settings/client_settings_model.dart';
import 'package:kinos/models/settings/key_combinations.dart';
import 'package:kinos/models/settings/video_player_settings.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/screens/settings/widgets/key_listener.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/localization_helper.dart';

@RoutePage()
class ShortcutsSettingsPage extends StatelessWidget {
  const ShortcutsSettingsPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const SettingsBody(SettingsPage.shortcuts);
}

List<SettingsSection> shortcutsSections(BuildContext context, WidgetRef ref) {
  if (AdaptiveLayout.inputDeviceOf(context) == InputDevice.touch) {
    return const [];
  }
  final video = ref.watch(videoPlayerSettingsProvider);
  final client = ref.watch(clientSettingsProvider);
  return [
    SettingsSection('Dans le lecteur', [
      for (final entry in VideoHotKeys.values)
        _shortcut(
            context,
            entry,
            entry.label(context),
            video.hotKeys[entry],
            video.defaultShortCuts[entry]!,
            (value) => ref
                .read(videoPlayerSettingsProvider.notifier)
                .setShortcuts(MapEntry(entry, value))),
    ]),
    SettingsSection('Partout', [
      for (final entry in GlobalHotKeys.values)
        _shortcut(
            context,
            entry,
            // « Plein écran » existe aussi dans le lecteur.
            video.defaultShortCuts.keys
                    .any((e) => e.label(context) == entry.label(context))
                ? '${entry.label(context)} hors du lecteur'
                : entry.label(context),
            client.shortcuts[entry],
            client.defaultShortCuts[entry]!,
            (value) => ref
                .read(clientSettingsProvider.notifier)
                .setShortcuts(MapEntry(entry, value))),
    ]),
  ];
}

final _keys = <(Object, bool), GlobalKey<KeyListenerWidgetState>>{};

GlobalKey<KeyListenerWidgetState> _keyOf(Object entry, {required bool spare}) =>
    _keys.putIfAbsent((entry, spare), GlobalKey<KeyListenerWidgetState>.new);

SettingRow _shortcut(
    BuildContext context,
    Object entry,
    String label,
    KeyCombination? current,
    KeyCombination defaults,
    ValueChanged<KeyCombination> onChanged) {
  final combo = current ?? defaults;
  final main = _keyOf(entry, spare: false);
  final spare = _keyOf(entry, spare: true);
  void listen(GlobalKey<KeyListenerWidgetState> key) =>
      key.currentState?.listen();
  return SettingRow(
    label: label,
    words: '${context.localized.keyboardShortCuts} touche',
    onTap: () => listen(main),
    trailing: KeyCombinationWidget(
      mainKey: main,
      spareKey: spare,
      currentKey: current,
      defaultKey: defaults,
      onChanged: onChanged,
    ),
    menu: [
      SettingOption('Changer la touche', () => listen(main)),
      if (combo.key != null)
        SettingOption('Changer la seconde touche', () => listen(spare)),
      if (combo.altKey != null)
        SettingOption('Retirer la seconde touche',
            () => onChanged(combo.setKeys(null, alt: true))),
      if (combo.key != null)
        SettingOption(
            'Retirer la touche', () => onChanged(combo.setKeys(null))),
      if (current != null && current != defaults)
        SettingOption(
            "Revenir à la touche d'origine", () => onChanged(defaults)),
    ],
  );
}
