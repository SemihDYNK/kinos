import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:kinos/models/settings/subtitle_settings_model.dart';
import 'package:kinos/providers/cultures_provider.dart';
import 'package:kinos/providers/dashboard/hero_items_provider.dart';
import 'package:kinos/providers/settings/subtitle_settings_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/settings/rows/setting_options.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/jellyfin_extension.dart';
import 'package:kinos/util/localization_helper.dart';

@RoutePage()
class LanguagesSettingsPage extends StatelessWidget {
  const LanguagesSettingsPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const SettingsBody(SettingsPage.languages);
}

const _colors = [
  ('Blanc', Colors.white),
  ('Jaune', Colors.yellow),
  ('Gris', Colors.grey),
  ('Noir', Colors.black),
];
const _weights = [
  ('Fine', FontWeight.w300),
  ('Normale', FontWeight.normal),
  ('Grasse', FontWeight.bold),
];
const _modes = [
  SubtitlePlaybackMode.$default,
  SubtitlePlaybackMode.smart,
  SubtitlePlaybackMode.onlyforced,
  SubtitlePlaybackMode.always,
  SubtitlePlaybackMode.none,
];

List<SettingsSection> languagesSections(BuildContext context, WidgetRef ref) {
  final l10n = context.localized;
  final style = ref.watch(subtitleSettingsProvider);
  final notifier = ref.read(subtitleSettingsProvider.notifier);
  final config =
      ref.watch(userProvider.select((value) => value?.userConfiguration));
  final user = ref.read(userProvider.notifier);
  final cultures = ref.watch(culturesProvider);

  SubtitleSettingsModel now() => ref.read(subtitleSettingsProvider);
  int percent(double value) => (value * 100).round();
  double fivePercent(double value, int by) =>
      ((percent(value) + by * 5) / 100).clamp(0, 1);

  /// Deux couleurs se valent quelle que soit leur opacité.
  bool hue(Color a, Color b) =>
      (a.a == 0) == (b.a == 0) &&
      (a.a == 0 || a.withValues(alpha: 1) == b.withValues(alpha: 1));

  SettingRow pick<T>(String label, List<(String, T)> choices, T current,
      bool Function(T, T) same, ValueChanged<T> onPick) {
    final chosen = choices.where((c) => same(c.$2, current)).firstOrNull;
    return SettingRow.choice(
      label: label,
      words: 'sous-titres style',
      value: chosen?.$1 ?? 'Personnalisée',
      options: [
        for (final (name, value) in choices)
          SettingOption(name, () => onPick(value),
              selected: same(value, current))
      ],
    );
  }

  SettingRow language(
      String label, String words, String? code, ValueChanged<String?> onPick) {
    final wanted = code?.trim().toLowerCase() ?? '';
    final culture =
        cultures.firstWhereOrNull((c) => c.matchesLanguageCode(wanted));
    return SettingRow.choice(
      label: label,
      words: '$words langue préférée',
      value: wanted.isEmpty
          ? l10n.anyLanguage
          : culture?.displayName ?? l10n.unknown,
      options: [
        SettingOption(l10n.anyLanguage, () => onPick(null),
            selected: wanted.isEmpty),
        for (final c in cultures)
          SettingOption(
              c.displayName ?? c.name ?? l10n.unknown,
              () => onPick(c.threeLetterISOLanguageName?.toLowerCase() ??
                  c.twoLetterISOLanguageName?.toLowerCase()),
              selected: wanted.isNotEmpty && c.matchesLanguageCode(wanted)),
      ],
    );
  }

  return [
    SettingsSection('', wide: true, [
      SettingRow.block(
        label: 'Aperçu des sous-titres',
        words: 'apparence style',
        child: _Preview(style),
      ),
    ]),
    SettingsSection('Apparence des sous-titres', [
      SettingRow.stepper(
        label: 'Taille',
        words: 'sous-titres style',
        value: '${style.fontSize.round()}',
        onAdjust: (by) => notifier.setFontSize(
            (now().fontSize.round() + by).toDouble().clamp(8, 160)),
      ),
      SettingRow.stepper(
        label: 'Hauteur',
        words: 'sous-titres position',
        value: '${percent(style.verticalOffset)} %',
        onAdjust: (by) => notifier.setVerticalOffset(
            (now().verticalOffset + by * .02).clamp(0.0, 1.0)),
      ),
      pick('Couleur', _colors, style.color, hue, notifier.setSubColor),
      pick('Épaisseur', _weights, style.fontWeight, (a, b) => a == b,
          notifier.setFontWeight),
      SettingRow.stepper(
        label: 'Contour',
        words: 'sous-titres style',
        value: '${style.outlineSize.round()}',
        onAdjust: (by) => notifier.setOutlineThickness(
            (now().outlineSize.round() + by).toDouble().clamp(1, 25)),
      ),
      pick(
          'Couleur du contour',
          [..._colors, ('Aucun', Colors.transparent)],
          style.outlineColor,
          hue,
          (color) => notifier.setOutlineColor(
              color.a == 0 ? color : color.withValues(alpha: .85))),
      SettingRow.stepper(
        label: 'Ombre',
        words: 'sous-titres style',
        value: '${percent(style.shadow)} %',
        onAdjust: (by) =>
            notifier.setShadowIntensity(fivePercent(now().shadow, by)),
      ),
      SettingRow.stepper(
        label: 'Fond',
        words: 'sous-titres style',
        value: '${percent(style.backGroundColor.a)} %',
        onAdjust: (by) => notifier
            .setBackGroundOpacity(fivePercent(now().backGroundColor.a, by)),
      ),
      pick(
          'Couleur du fond',
          _colors,
          style.backGroundColor.withValues(alpha: 1),
          hue,
          notifier.setBackgroundColor),
      SettingRow(
        label: "Rétablir le style d'origine",
        words: 'sous-titres défaut',
        onTap: notifier.resetSettings,
      ),
    ]),
    SettingsSection('Langues préférées', [
      language('Son', 'audio piste', config?.audioLanguagePreference,
          user.updateAudioLanguagePreference),
      language(
          'Sous-titres',
          l10n.settingsProfileSubtitleLanguage,
          config?.subtitleLanguagePreference,
          user.updateSubtitleLanguagePreference),
      SettingRow.choice(
        label: 'Les afficher',
        words: 'sous-titres ${l10n.settingsProfileSubtitleMode}',
        value: config?.subtitleMode?.label(context) ?? l10n.none,
        options: valueOptions(
            _modes,
            config?.subtitleMode,
            (mode) => mode!.label(context),
            (mode) => user.updateSubtitleMode(mode!)),
      ),
    ]),
    SettingsSection("D'un épisode à l'autre", [
      SettingRow.toggle(
        label: 'Garder la piste audio choisie',
        words: '${l10n.rememberAudioSelections} '
            '${l10n.rememberAudioSelectionsDesc}',
        on: config?.rememberAudioSelections ?? true,
        onChanged: (_) => user.setRememberAudioSelections(),
      ),
      SettingRow.toggle(
        label: 'Garder les sous-titres choisis',
        words: '${l10n.rememberSubtitleSelections} '
            '${l10n.rememberSubtitleSelectionsDesc}',
        on: config?.rememberSubtitleSelections ?? true,
        onChanged: (_) => user.setRememberSubtitleSelections(),
      ),
    ]),
  ];
}

/// Les sous-titres tels qu'ils seront, sur l'image d'un film.
class _Preview extends ConsumerWidget {
  const _Preview(this.style);
  final SubtitleSettingsModel style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final image = (ref.watch(heroItemsProvider).valueOrNull ?? const [])
        .map((item) => item.getPosters?.backDrop?.firstOrNull)
        .nonNulls
        .firstOrNull;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: AppSettings.rowPadding.left),
      child: ClipRRect(
        borderRadius: AppSettings.choiceRadius,
        child: AspectRatio(
          aspectRatio: settingsSplit(context)
              ? AppSettings.subtitleWide
              : AppSettings.subtitleNarrow,
          child: Stack(fit: StackFit.expand, children: [
            const ColoredBox(color: AppColors.surface),
            if (image != null)
              Image(
                image: image.imageProvider,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            SubtitleText(
              subModel: style,
              padding: EdgeInsets.zero,
              offset: style.verticalOffset,
              text: context.localized.subtitleConfiguratorPlaceHolder,
            ),
          ]),
        ),
      ),
    );
  }
}
