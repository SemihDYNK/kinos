import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';
import 'package:kinos/widgets/shared/glass_button.dart';
import 'package:kinos/widgets/shared/pill_face.dart';

import 'kinos_ratings.dart';

/// Le bouton « Votre note » d'une fiche, dans la rangée des actions : vide
/// tant qu'on n'a pas noté, puis la note en étoiles. Il ouvre la saisie.
class KinosRatingButton extends ConsumerStatefulWidget {
  const KinosRatingButton(
      {required this.identity, required this.title, super.key});
  final String identity;
  final String title;

  @override
  ConsumerState<KinosRatingButton> createState() => _RatingButtonState();
}

class _RatingButtonState extends ConsumerState<KinosRatingButton> {
  final _popover = AnchoredPopoverController();
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final rating =
        ref.watch(kinosRatingsProvider.select((r) => r[widget.identity]));
    final text = Theme.of(context).textTheme;
    // Le même menu déroulant que les pistes et sous-titres de la fiche.
    return AnchoredPopover(
      controller: _popover,
      preferredDirection: AxisDirection.down,
      popoverBuilder: (context, close) => KinosRatingPicker(
          initial: rating?.value,
          onDone: (value, {clear = false}) {
            if (clear || value != null) {
              ref
                  .read(kinosRatingsProvider.notifier)
                  .set(widget.identity, clear ? null : value);
            }
            close();
          }),
      child: Tooltip(
        message: rating == null
            ? 'Noter ${widget.title}'
            : 'Votre note : ${formatStars(rating.value)} · modifier',
        child: FocusRing(
          borderRadius: AppMaterial.pill,
          hoverOutline: false,
          onActivate: _popover.toggle,
          // Le verre des boutons de la fiche, teinté avec eux.
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: glassButtonBackground(
                context,
                {if (_hovered) WidgetState.hovered},
                SizedBox(
                  height: AppDetailLayout.ratingButtonHeight,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                    child: Builder(builder: (context) {
                      final ink = PillFace.focusedOf(context)
                          ? AppColors.background
                          : AppColors.textPrimary;
                      return Row(mainAxisSize: MainAxisSize.min, children: [
                        if (rating == null) ...[
                          // L'étoile dans la teinte de la fiche, le libellé en
                          // blanc.
                          const GlassInk(
                              child: Icon(Icons.star_outline_rounded)),
                          const SizedBox(width: AppSpacing.xxs),
                          Text('Noter',
                              style: text.labelLarge?.copyWith(color: ink)),
                        ] else
                          StarRow(
                              value: rating.value, colors: List.filled(5, ink)),
                      ]);
                    }),
                  ),
                )),
          ),
        ),
      ),
    );
  }
}

/// « ★★★★½ ».
String formatStars(int value) =>
    '${'★' * (value ~/ 2)}${value.isOdd ? '½' : ''}';

/// Cinq étoiles, pleines, demies ou vides, de la même taille.
class StarRow extends StatelessWidget {
  const StarRow(
      {required this.value,
      this.size = AppDetailLayout.ratingStarSize,
      this.colors,
      super.key});

  /// Sur 10 ; 0 pour aucune.
  final int value;
  final double size;

  /// Une couleur par étoile (les tickets : celles de l'affiche) ; blanc
  /// sinon. Une étoile vide garde un contour blanc pâle, lisible sur toute
  /// couleur.
  final List<Color>? colors;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 5; i++)
            Icon(
                value >= i * 2
                    ? Icons.star_rounded
                    : value == i * 2 - 1
                        ? Icons.star_half_rounded
                        : Icons.star_outline_rounded,
                size: size,
                color: switch (colors) {
                  final c? when c.length >= 5 => value >= i * 2 - 1
                      ? c[i - 1].withValues(alpha: 1)
                      : AppColors.textPrimary.withValues(alpha: .38),
                  _ => value >= i * 2 - 1
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
                }),
        ],
      );
}

/// La saisie de la note, dans le menu déroulant du bouton : cinq étoiles
/// par demi-étoile, à la souris (moitié gauche ou droite d'une étoile,
/// un clic enregistre) ou au clavier (← →, Entrée pour garder, Retour
/// arrière pour effacer, Échap pour fermer).
class KinosRatingPicker extends StatefulWidget {
  const KinosRatingPicker(
      {required this.initial, required this.onDone, super.key});

  /// La note actuelle (sur 10), null si aucune.
  final int? initial;
  final void Function(int? value, {bool clear}) onDone;

  @override
  State<KinosRatingPicker> createState() => _RatingPickerState();
}

class _RatingPickerState extends State<KinosRatingPicker> {
  late int _value = widget.initial ?? 6;
  int? _hover;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shown = _hover ?? _value;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            setState(() => _value = (_value - 1).clamp(1, 10)),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            setState(() => _value = (_value + 1).clamp(1, 10)),
        const SingleActivator(LogicalKeyboardKey.enter): () =>
            widget.onDone(_value),
        const SingleActivator(LogicalKeyboardKey.backspace): () =>
            widget.onDone(null, clear: true),
        const SingleActivator(LogicalKeyboardKey.delete): () =>
            widget.onDone(null, clear: true),
      },
      child: Focus(
        autofocus: true,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Votre note',
                    style: text.bodySmall
                        ?.copyWith(color: AppColors.textSecondary)),
                const SizedBox(height: AppSpacing.xs),
                StarInput(
                    value: _value,
                    size: AppDetailLayout.ratingDialogStarSize,
                    onHover: (value) => setState(() => _hover = value),
                    onPick: widget.onDone),
                const SizedBox(height: AppSpacing.xs),
                Row(children: [
                  Text('${shown ~/ 2}${shown.isOdd ? ',5' : ''} / 5',
                      style: text.titleMedium
                          ?.copyWith(color: AppColors.textPrimary)),
                  const Spacer(),
                  if (widget.initial != null)
                    FocusRing(
                      borderRadius: AppRadii.controlBorder,
                      onActivate: () => widget.onDone(null, clear: true),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: AppSpacing.xxs),
                        child: Text('Effacer',
                            style: text.labelMedium
                                ?.copyWith(color: AppColors.textSecondary)),
                      ),
                    ),
                ]),
              ]),
        ),
      ),
    );
  }
}

/// Cinq étoiles à cliquer : la moitié gauche en vaut une demie, la droite une
/// entière. Le survol montre la note avant le clic.
class StarInput extends StatefulWidget {
  const StarInput(
      {required this.value,
      required this.size,
      required this.onPick,
      this.onHover,
      super.key});

  /// Sur 10 ; 0 pour aucune.
  final int value;
  final double size;
  final ValueChanged<int> onPick;
  final ValueChanged<int?>? onHover;

  @override
  State<StarInput> createState() => _StarInputState();
}

class _StarInputState extends State<StarInput> {
  int? _hover;

  void _over(int? value) {
    setState(() => _hover = value);
    widget.onHover?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final shown = _hover ?? widget.value;
    final star = widget.size;
    return MouseRegion(
      onExit: (_) => _over(null),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          SizedBox(
            width: star,
            height: star,
            child: Stack(children: [
              Positioned.fill(
                child: Icon(
                    shown >= i * 2
                        ? Icons.star_rounded
                        : shown == i * 2 - 1
                            ? Icons.star_half_rounded
                            : Icons.star_outline_rounded,
                    size: star,
                    color: AppColors.textPrimary),
              ),
              Row(children: [
                for (final half in [i * 2 - 1, i * 2])
                  Expanded(
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      onEnter: (_) => _over(half),
                      child: GestureDetector(
                          key: ValueKey('star-$half'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => widget.onPick(half)),
                    ),
                  ),
              ]),
            ]),
          ),
      ]),
    );
  }
}
