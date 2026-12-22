import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';

/// Une page d'un menu du lecteur. En changeant, l'ancienne disparaît et la
/// nouvelle glisse de quelques pixels, vers l'avant ou vers l'arrière
/// ([deeper]) ; le cadre suit sa hauteur (cf. `AnchoredPopover`).
class PlayerMenuPage extends StatelessWidget {
  const PlayerMenuPage(
      {required this.page,
      required this.deeper,
      required this.child,
      super.key});

  final Object page;
  final bool? deeper;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final from = switch (deeper) {
      null => null,
      true => AppPanel.slide,
      false => -AppPanel.slide,
    };
    if (from == null || !AppMotion.enabled(context)) {
      return KeyedSubtree(key: ValueKey(page), child: child);
    }
    return TweenAnimationBuilder<double>(
      key: ValueKey(page),
      tween: Tween(begin: 0, end: 1),
      duration: AppDurations.popover,
      curve: AppMotion.easeOut,
      child: child,
      builder: (context, shown, child) => Opacity(
        opacity: shown,
        child: Transform.translate(
            offset: Offset(from * (1 - shown), 0), child: child),
      ),
    );
  }
}

/// La première ligne d'une page : son titre, qui ramène à la précédente.
PopoverOption playerMenuBack(String title, VoidCallback onBack) =>
    PopoverOption(
      content: Row(children: [
        const Icon(Icons.chevron_left_rounded,
            size: AppDetailLayout.popoverCheckSize,
            color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.xxs),
        Flexible(
            child: Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.textSecondary))),
      ]),
      onSelect: onBack,
    );

/// Un réglage et sa valeur ; un chevron s'il ouvre une page.
class PlayerMenuLine extends StatelessWidget {
  const PlayerMenuLine(this.label, this.value, {this.opens = false, super.key});
  final String label;
  final String value;
  final bool opens;

  @override
  Widget build(BuildContext context) => Row(children: [
        if (value.isEmpty)
          Expanded(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis))
        else ...[
          Text(label),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.end,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppColors.textSecondary)),
          ),
        ],
        if (opens)
          const Icon(Icons.chevron_right_rounded,
              size: AppDetailLayout.popoverCheckSize,
              color: AppColors.textSecondary),
      ]);
}

/// Un réglage sur une ligne : « Taille   −  58  + ».
class PlayerMenuStepper extends StatelessWidget {
  const PlayerMenuStepper(
      {required this.label,
      required this.value,
      required this.less,
      required this.more,
      required this.onAdjust,
      super.key});

  final String label, value, less, more;
  final ValueChanged<int> onAdjust;

  @override
  Widget build(BuildContext context) => Row(children: [
        Text(label),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        _HoldButton(
            icon: Icons.remove_rounded,
            label: less,
            onStep: () => onAdjust(-1)),
        _HoldButton(
            icon: Icons.add_rounded, label: more, onStep: () => onAdjust(1)),
      ]);
}

/// Un pas au clic, puis en continu tant que le bouton est tenu. Hors du
/// parcours au clavier : les flèches gauche et droite de la ligne le font.
class _HoldButton extends StatefulWidget {
  const _HoldButton(
      {required this.icon, required this.label, required this.onStep});

  final IconData icon;
  final String label;
  final VoidCallback onStep;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> {
  static const _wait = Duration(milliseconds: 400);
  static const _pace = Duration(milliseconds: 60);

  Timer? _timer;

  void _start() {
    widget.onStep();
    _timer?.cancel();
    _timer = Timer(
        _wait,
        () => _timer = Timer.periodic(_pace, (_) {
              widget.onStep();
            }));
  }

  void _stop() => _timer?.cancel();

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Tooltip(
        message: widget.label,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          label: widget.label,
          onTap: widget.onStep,
          excludeSemantics: true,
          // Le pointeur nu : l'appui long de l'infobulle annulerait le clic.
          child: Listener(
            onPointerDown: (event) {
              if (event.buttons == kPrimaryButton) _start();
            },
            onPointerUp: (_) => _stop(),
            onPointerCancel: (_) => _stop(),
            child: InkResponse(
              canRequestFocus: false,
              radius: AppSpacing.md,
              onTap: () {},
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xxs),
                child:
                    Icon(widget.icon, size: AppDetailLayout.popoverCheckSize),
              ),
            ),
          ),
        ),
      );
}
