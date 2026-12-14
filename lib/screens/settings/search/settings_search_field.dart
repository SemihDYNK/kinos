import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:kinos/theme/app_theme.dart';

/// Le champ de recherche des réglages. ↑ ↓ en sortent au clavier
/// directionnel, Entrée ouvre le premier résultat, Échap l'efface.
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
      borderRadius: AppRadii.controlBorder,
      borderSide: BorderSide(color: AppColors.border),
    );
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        // Le champ garde le focus tant que rien n'est ouvert.
        onEditingComplete: onSubmitted,
        style: Theme.of(context)
            .textTheme
            .bodyMedium
            ?.copyWith(color: AppColors.textPrimary),
        cursorColor: AppColors.textPrimary,
        decoration: InputDecoration(
          isDense: true,
          hintText: 'Chercher un réglage…',
          hintStyle: const TextStyle(color: AppColors.textSecondary),
          prefixIcon:
              const Icon(Icons.search_rounded, color: AppColors.textSecondary),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Effacer · Échap',
                  onPressed: _clear,
                  icon: const Icon(Icons.close_rounded,
                      color: AppColors.textSecondary)),
          filled: true,
          fillColor: AppColors.surface,
          border: border,
          enabledBorder: border,
          focusedBorder: border.copyWith(
              borderSide: const BorderSide(color: AppColors.focus)),
        ),
      ),
    );
  }
}
