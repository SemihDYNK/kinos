import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/theme/app_theme.dart';

/// Ce qui est tapé dans la recherche des réglages.
final settingsQueryProvider = StateProvider.autoDispose<String>((ref) => '');

typedef SettingsHit = ({SettingsPage page, SettingRow row});

const _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', //
  'ë': 'e', 'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u',
  'ü': 'u', 'œ': 'oe', '’': "'",
};

/// Sans accents ni majuscules, pour comparer.
String foldSettingsText(String text) =>
    text.toLowerCase().split('').map((c) => _accents[c] ?? c).join();

/// Tous les réglages de cet appareil et de ce profil, page par page : les
/// lignes mêmes des pages.
List<SettingsHit> allSettings(BuildContext context, WidgetRef ref) => [
      for (final page in SettingsPage.values)
        for (final section in page.sections(context, ref))
          for (final row in section.rows) (page: page, row: row)
    ];

/// Chaque mot tapé doit se trouver dans le nom, l'explication ou la page ;
/// les noms qui commencent par la demande viennent d'abord.
List<SettingsHit> searchSettings(List<SettingsHit> settings, String query) {
  final folded = foldSettingsText(query.trim());
  if (folded.isEmpty) return const [];
  final words = folded.split(RegExp(r'\s+'));
  final ranks = <List<SettingsHit>>[[], [], []];
  for (final hit in settings) {
    final row = hit.row;
    final label = foldSettingsText(row.label);
    final all = '$label ${foldSettingsText('${row.hint ?? ''} ${row.words} '
        '${hit.page.title}')}';
    if (!words.every(all.contains)) continue;
    ranks[label.startsWith(folded)
            ? 0
            : words.every(label.contains)
                ? 1
                : 2]
        .add(hit);
  }
  return [for (final rank in ranks) ...rank];
}

/// Le champ de recherche. ↑ ↓ en sortent au clavier directionnel, Entrée
/// ouvre le premier résultat, Échap l'efface.
class SettingsSearchField extends StatelessWidget {
  const SettingsSearchField(
      {required this.controller,
      required this.onChanged,
      required this.onSubmitted,
      super.key});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  void _clear() {
    controller.clear();
    onChanged('');
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => TraversalDirection.down,
      LogicalKeyboardKey.arrowUp => TraversalDirection.up,
      _ => null,
    };
    if (direction != null) {
      FocusManager.instance.primaryFocus?.focusInDirection(direction);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        controller.text.isNotEmpty) {
      _clear();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    const border = OutlineInputBorder(
        borderRadius: AppMaterial.pill, borderSide: BorderSide.none);
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: SizedBox(
        height: AppSettings.searchHeight,
        child: TextField(
          controller: controller,
          onChanged: onChanged,
          // Le champ garde le focus tant que rien n'est ouvert.
          onEditingComplete: onSubmitted,
          style: AppSettings.label,
          cursorColor: AppColors.textPrimary,
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Chercher un réglage',
            hintStyle: AppSettings.label.copyWith(color: AppSettings.softer),
            contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
            suffixIcon: controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Effacer',
                    onPressed: _clear,
                    icon: Icon(Icons.close_rounded, color: AppSettings.softer)),
            filled: true,
            fillColor: AppSettings.field,
            border: border,
            enabledBorder: border,
            focusedBorder: border.copyWith(
                borderSide: const BorderSide(
                    color: AppColors.focus, width: AppWindow.fieldFocus)),
          ),
        ),
      ),
    );
  }
}

/// Les réglages trouvés, à la place de la page.
class SettingsResults extends StatelessWidget {
  const SettingsResults(this.hits, {required this.onOpen, super.key});
  final List<SettingsHit> hits;
  final ValueChanged<SettingsHit> onOpen;

  @override
  Widget build(BuildContext context) => SettingsScroll(
        title: switch (hits.length) {
          0 => 'Aucun réglage',
          1 => '1 réglage',
          final count => '$count réglages',
        },
        child: Align(
          alignment: AlignmentDirectional.topStart,
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppSettings.columnMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hits.isEmpty)
                  Padding(
                    padding: AppSettings.rowPadding,
                    child: Text(
                        'Essayez un autre mot, par exemple « langue » ou '
                        '« affiches ».',
                        style: AppSettings.label
                            .copyWith(color: AppSettings.softer)),
                  ),
                for (final hit in hits)
                  SettingRow(
                    label: hit.row.label,
                    hint: hit.page.title,
                    value: hit.row.shownValue,
                    onTap: () => onOpen(hit),
                  ),
              ],
            ),
          ),
        ),
      );
}
