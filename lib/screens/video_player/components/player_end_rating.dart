import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/ratings/end_rating.dart';
import 'package:kinos/ratings/kinos_rating_button.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/theme/app_theme.dart';

/// Noter le titre qui se termine, sur une ligne : cinq étoiles, par
/// demi-étoile. Un clic enregistre ; au clavier, gauche et droite puis Entrée.
class PlayerEndRating extends ConsumerStatefulWidget {
  const PlayerEndRating(
      {required this.item,
      required this.onHold,
      this.autofocus = false,
      super.key});

  final ItemBaseModel item;

  /// Vrai tant qu'on choisit sa note : le compte à rebours attend.
  final ValueChanged<bool> onHold;
  final bool autofocus;

  @override
  ConsumerState<PlayerEndRating> createState() => _PlayerEndRatingState();
}

class _PlayerEndRatingState extends ConsumerState<PlayerEndRating> {
  /// La note en cours de choix au clavier, pas encore gardée.
  int? _draft;
  bool _saved = false;

  void _save(int value) {
    unawaited(ref.read(endRatingsProvider).rate(widget.item, value));
    setState(() {
      _draft = null;
      _saved = true;
    });
    widget.onHold(false);
  }

  KeyEventResult _onKey(int? current, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final by = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      _ => 0,
    };
    if (by == 0) return KeyEventResult.ignored;
    widget.onHold(true);
    final from = _draft ?? current;
    setState(() => _draft = from == null ? 6 : (from + by).clamp(1, 10));
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final identity =
        playedRatingIdentity(widget.item, ref.watch(activeServerKeyProvider));
    final current =
        ref.watch(kinosRatingsProvider.select((r) => r[identity]?.value));
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) => _onKey(current, event),
      onFocusChange: (focused) {
        // Partir sans valider ne garde rien.
        if (!focused && _draft != null) {
          setState(() => _draft = null);
          widget.onHold(false);
        }
      },
      child: Semantics(
        label: 'Votre note',
        value: current == null ? 'Aucune' : '${current / 2} sur 5',
        child: FocusRing(
          borderRadius: AppMaterial.pill,
          hoverOutline: false,
          autofocus: widget.autofocus,
          onActivate: () {
            if (_draft case final draft?) _save(draft);
          },
          child: MouseRegion(
            onEnter: (_) => widget.onHold(true),
            onExit: (_) => widget.onHold(false),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
              child: Row(children: [
                Expanded(
                  child: Text(_saved ? 'Noté, et marqué vu' : 'Votre note',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.meta
                          .copyWith(color: AppColors.textPrimary)),
                ),
                StarInput(
                    value: _draft ?? current ?? 0,
                    size: AppPlayerLayout.endStarSize,
                    onPick: _save),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
