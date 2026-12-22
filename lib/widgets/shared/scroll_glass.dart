import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/glass_filter.dart';

/// Le verre nu de la navigation : ni voile, ni ombre, ni contour. Il se
/// devine à peine sur un fond uni, et n'apparaît vraiment que lorsque des
/// affiches ou du texte passent dessous. [amount] va de 0 (rien) à 1.
///
/// Il s'allume par [amount], jamais par une `Opacity` autour : Flutter n'y
/// voit plus le fond, et le verre deviendrait noir.
class BareGlass extends StatelessWidget {
  const BareGlass(
      {required this.amount,
      required this.borderRadius,
      required this.child,
      super.key});
  final double amount;
  final BorderRadius borderRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final opaque = MediaQuery.highContrastOf(context);
    final level = amount.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        enabled: !opaque && level > 0,
        filter: glassFilter(amount: level),
        child: ColoredBox(
          color: opaque ? AppColors.surfaceHigh : Colors.transparent,
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    );
  }
}

/// Le verre des commandes posées en haut de la page : absent en haut de page,
/// il se pose dès qu'elle défile ([visible]).
class ScrollGlass extends StatelessWidget {
  const ScrollGlass(
      {required this.visible,
      required this.borderRadius,
      required this.child,
      super.key});
  final bool visible;
  final BorderRadius borderRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: visible ? 1 : 0),
        duration: AppMotion.enabled(context)
            ? AppDurations.scrollGlass
            : Duration.zero,
        curve: AppMotion.easeOut,
        builder: (_, amount, child) => BareGlass(
            amount: amount, borderRadius: borderRadius, child: child!),
        child: child,
      );
}

/// La page ouverte, dans la navigation : la couleur qui passe dessous, à
/// peine éclaircie. Jamais un gris posé par-dessus, qui l'éteindrait.
class LitPill extends StatelessWidget {
  const LitPill({required this.borderRadius, this.amount = 1, super.key});
  final BorderRadius borderRadius;
  final double amount;

  @override
  Widget build(BuildContext context) {
    final opaque = MediaQuery.highContrastOf(context);
    final level = amount.clamp(0.0, 1.0);
    final veil = opaque ? AppMaterial.activeFill : AppGlass.litVeil;
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        enabled: !opaque && level > 0,
        filter: litFilter(amount: level),
        child: ColoredBox(
            color: veil.withValues(alpha: veil.a * level),
            child: const SizedBox.expand()),
      ),
    );
  }
}

/// Le voile sombre qui garde la navigation lisible sur une image claire, tant
/// qu'elle n'a pas de verre. Il part du bord [from] et s'éteint tout seul en
/// courbe : aucune arête.
class NavigationVeil extends StatelessWidget {
  const NavigationVeil({required this.from, required this.strength, super.key});
  final AlignmentGeometry from;
  final double strength;

  static const _steps = 8;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
      tween: Tween(end: strength),
      duration:
          AppMotion.enabled(context) ? AppDurations.heroTint : Duration.zero,
      builder: (context, strength, _) => _paint(strength));

  Widget _paint(double strength) => IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: from,
              end: from * -1,
              colors: [
                for (var i = 0; i <= _steps; i++)
                  AppColors.background.withValues(
                      alpha: lerpDouble(
                          strength, 0, AppMotion.veil.transform(i / _steps))),
              ],
            ),
          ),
          child: const SizedBox.expand(),
        ),
      );
}
