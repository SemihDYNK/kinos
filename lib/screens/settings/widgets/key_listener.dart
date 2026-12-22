import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/settings/key_combinations.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';

// Only use for actively checking if a shortcut is being changed
bool changingShortCut = false;

/// La touche d'un raccourci, et sa touche de rechange si elle existe.
class KeyCombinationWidget extends StatelessWidget {
  final KeyCombination? currentKey;
  final KeyCombination defaultKey;
  final ValueChanged<KeyCombination> onChanged;
  final GlobalKey<KeyListenerWidgetState>? mainKey;
  final GlobalKey<KeyListenerWidgetState>? spareKey;

  const KeyCombinationWidget({
    required this.currentKey,
    required this.defaultKey,
    required this.onChanged,
    this.mainKey,
    this.spareKey,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final combo = currentKey ?? defaultKey;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        KeyListenerWidget(
          key: mainKey,
          currentKey: combo,
          onChanged: (value) =>
              onChanged(combo.setKeys(value?.key, modifier: value?.modifier)),
        ),
        if (combo.key != null)
          KeyListenerWidget(
            key: spareKey,
            currentKey: combo.altSet,
            hiddenWhenEmpty: true,
            onChanged: (value) => onChanged(combo.setKeys(value?.key,
                modifier: value?.modifier, alt: true)),
          ),
      ],
    );
  }
}

/// Une touche affichée ; au clic ou par [KeyListenerWidgetState.listen], la
/// prochaine touche pressée la remplace.
class KeyListenerWidget extends ConsumerStatefulWidget {
  final KeyCombination? currentKey;
  final ValueChanged<KeyCombination?> onChanged;

  /// Sans touche, rien ne s'affiche tant que l'écoute n'est pas demandée.
  final bool hiddenWhenEmpty;

  const KeyListenerWidget({
    required this.currentKey,
    required this.onChanged,
    this.hiddenWhenEmpty = false,
    super.key,
  });

  @override
  KeyListenerWidgetState createState() => KeyListenerWidgetState();
}

class KeyListenerWidgetState extends ConsumerState<KeyListenerWidget> {
  final _node = FocusNode(skipTraversal: true);
  FocusNode? _returnTo;
  bool _listening = false;
  LogicalKeyboardKey? _modifier;

  @override
  void dispose() {
    if (_listening) changingShortCut = false;
    _node.dispose();
    super.dispose();
  }

  void listen() {
    if (changingShortCut) return;
    _returnTo = FocusManager.instance.primaryFocus;
    setState(() {
      changingShortCut = _listening = true;
      _modifier = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _listening) _node.requestFocus();
    });
  }

  void _stop() {
    if (!_listening) return;
    setState(() {
      changingShortCut = _listening = false;
      _modifier = null;
    });
    final back = _returnTo;
    _returnTo = null;
    if (_node.hasFocus && back != null && back.canRequestFocus) {
      back.requestFocus();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_listening) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final isModifier = KeyCombination.modifierKeys.contains(key);
    if (event is KeyUpEvent) {
      if (isModifier && _modifier == key) setState(() => _modifier = null);
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent) return KeyEventResult.handled;
    if (isModifier) {
      setState(() => _modifier = key);
      return KeyEventResult.handled;
    }
    final pressed = KeyCombination(key: key, modifier: _modifier);
    final taken = [
      ...ref.read(videoPlayerSettingsProvider).currentShortcuts.values,
      ...ref.read(clientSettingsProvider).currentShortcuts.values,
    ].any((other) =>
        other.containsSameSet(pressed) && pressed != widget.currentKey);
    _stop();
    if (taken) {
      KinosSnack.show(context.localized.shortCutAlreadyAssigned(pressed.label),
          context: context);
    } else {
      widget.onChanged(pressed);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final combo = widget.currentKey;
    final empty = combo?.key == null;
    if (empty && widget.hiddenWhenEmpty && !_listening) {
      return const SizedBox.shrink();
    }
    // Sur une ligne au clavier, blanche, la touche passe en sombre.
    final ink = IconTheme.of(context).color ?? AppColors.textPrimary;
    final dark = ink == AppSettings.focusInk;
    return Focus(
      focusNode: _node,
      onKeyEvent: _onKey,
      onFocusChange: (focused) {
        if (!focused) _stop();
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: _listening ? _stop : listen,
          onSecondaryTap: () {
            _stop();
            widget.onChanged(null);
          },
          child: Container(
            margin: widget.hiddenWhenEmpty
                ? const EdgeInsets.only(left: AppSpacing.xs)
                : null,
            constraints:
                const BoxConstraints(minWidth: AppSettings.keyMinWidth),
            padding: AppSettings.keyPadding,
            decoration: BoxDecoration(
              borderRadius: AppMaterial.pill,
              color: _listening
                  ? AppColors.focus
                  : dark
                      ? AppSettings.keyFillFocused
                      : AppSettings.keyFill,
            ),
            child: Text(
              _listening
                  ? (_modifier == null
                      ? 'Appuyez sur une touche'
                      : '${KeyCombination(key: _modifier).label} + …')
                  : empty
                      ? '—'
                      : combo!.label,
              textAlign: TextAlign.center,
              style: AppTypography.button
                  .copyWith(color: _listening ? AppSettings.focusInk : ink),
            ),
          ),
        ),
      ),
    );
  }
}
