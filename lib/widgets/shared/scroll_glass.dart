import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/glass_filter.dart';
import 'package:kinos/theme/light_mode.dart';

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
    if (!opaque && LightModeScope.of(context).flatGlass) {
      // Mode léger fort : le voile s'allume à la place du flou.
      return ClipRRect(
        borderRadius: borderRadius,
        child: ColoredBox(
          color:
              AppGlass.flatVeil.withValues(alpha: AppGlass.flatVeil.a * level),
          child: Material(type: MaterialType.transparency, child: child),
        ),
      );
    }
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

/// Vrai quand la page à barre du haut a défilé : l'image n'est plus à l'écran,
/// la navigation ne garde pas sa couleur.
final pageScrolledProvider = StateProvider<bool>((ref) => false);

/// La force du voile du haut, 0 sans lui. Le voile de gauche lui cède le coin :
/// additionnés, ils y feraient une tache sombre.
final topVeilProvider = StateProvider<double>((ref) => 0);

/// La page ouverte, dans la navigation : une nappe de lumière dans la couleur
/// du film, sans forme ni bord. Elle déborde de sa commande et s'éteint toute
/// seule : rien ne doit la couper ([GlowRoom] dans une zone qui défile).
class NavGlow extends StatelessWidget {
  const NavGlow({required this.color, this.amount = 1, super.key});
  final Color color;
  final double amount;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: color),
          duration: AppMotion.enabled(context)
              ? AppDurations.heroTint
              : Duration.zero,
          builder: (_, color, __) => CustomPaint(
              painter: _GlowPainter(
                  color!, AppNavigation.glow * amount.clamp(0.0, 1.0)),
              child: const SizedBox.expand()),
        ),
      );
}

class _GlowPainter extends CustomPainter {
  const _GlowPainter(this.color, this.alpha);
  final Color color;
  final double alpha;

  static const _steps = 8;

  @override
  void paint(Canvas canvas, Size size) {
    if (alpha <= 0 || size.isEmpty) return;
    final rx = size.width / 2 + AppNavigation.glowReach;
    final ry = size.height / 2 + AppNavigation.glowReach;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(rx, ry)
      ..drawCircle(
          Offset.zero,
          1,
          Paint()
            ..shader = RadialGradient(colors: [
              for (var i = 0; i <= _steps; i++)
                color.withValues(
                    alpha: color.a *
                        alpha *
                        (1 - Curves.easeInOut.transform(i / _steps))),
            ]).createShader(Rect.fromCircle(center: Offset.zero, radius: 1)))
      ..restore();
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.color != color || old.alpha != alpha;
}

/// Coupe une zone qui défile, mais laisse autour la place d'une nappe.
class GlowRoom extends StatelessWidget {
  const GlowRoom({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ClipRect(clipper: const _GlowClip(), child: child);
}

class _GlowClip extends CustomClipper<Rect> {
  const _GlowClip();
  @override
  Rect getClip(Size size) =>
      (Offset.zero & size).inflate(AppNavigation.glowReach);
  @override
  bool shouldReclip(_GlowClip old) => false;
}

/// Ce qui reste du voile de gauche à la hauteur [y] : il s'efface à mesure que
/// celui du haut ([top]) prend le relais, et s'éteint avec l'image.
double sideVeilShare(double y, double height,
    {required double top, required double side}) {
  final above = lerpDouble(
      top,
      0,
      AppMotion.veil
          .transform((y / AppNavigation.topVeilExtent).clamp(0.0, 1.0)))!;
  final corner = side <= 0 ? 1.0 : 1 - (above / side).clamp(0.0, 1.0);
  final [from, to] = AppNavigation.sideVeilFade;
  final below = 1 - ((y / height - from) / (to - from)).clamp(0.0, 1.0);
  return corner * below;
}

/// Le voile sombre qui garde la navigation lisible sur une image claire, tant
/// qu'elle n'a pas de verre. Il part du bord [from] et s'éteint tout seul en
/// courbe : aucune arête.
class NavigationVeil extends StatelessWidget {
  const NavigationVeil(
      {required this.from,
      required this.strength,
      this.curve = AppMotion.veil,
      super.key});
  final Curve curve;
  final AlignmentGeometry from;
  final double strength;

  static const _steps = 16;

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
                      alpha:
                          lerpDouble(strength, 0, curve.transform(i / _steps))),
              ],
            ),
          ),
          child: const SizedBox.expand(),
        ),
      );
}
