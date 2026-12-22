import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';
import 'package:kinos/widgets/shared/glass_button.dart';

/// La face d'une commande de Kinos : une seule forme, la gélule, en verre
/// dépoli au grain fin, sans contour ni reflet. Son état se lit au remplissage (le premier vrai gagne) :
///
/// - focus clavier : blanc plein, texte et icônes noirs, anneau net et halo ;
/// - action principale ([primary]) : un verre coloré, dans la teinte profonde
///   de l'image ([deepOf]), ou un verre blanc ;
/// - choix actif ([selected]) : un voile de cette teinte ;
/// - survol : le même voile, un peu plus fort ;
/// - repos : un voile léger, ou rien pour un choix d'un groupe
///   (`idleFill: false`).
class PillFace extends StatelessWidget {
  const PillFace({
    this.hovered = false,
    this.focused = false,
    this.pressed = false,
    this.selected = false,
    this.primary = false,
    this.idleFill = true,
    required this.child,
    super.key,
  });

  final bool hovered;

  /// Le focus du bouton lui-même. Celui d'un [FocusRing] en gélule autour de
  /// lui compte aussi, sans second anneau.
  final bool focused;
  final bool pressed;
  final bool selected;
  final bool primary;
  final bool idleFill;
  final Widget? child;

  /// Vrai sous une commande focalisée : son contenu passe au noir.
  static bool focusedOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PillFocus>()?.focused ??
      false;

  @override
  Widget build(BuildContext context) {
    final focused = this.focused || FocusRing.focusedOf(context);
    final light = GlassTint.lightOf(context) ?? AppColors.textPrimary;
    final tinted = light != AppColors.textPrimary;
    final lifted = hovered || pressed || focused;
    final fill = focused
        ? AppColors.focus
        : primary
            ? tinted
                ? deepOf(light).withValues(
                    alpha:
                        lifted ? AppPill.deepHoverOpacity : AppPill.deepOpacity)
                : lifted
                    ? AppPill.clearHover
                    : AppPill.clear
            : selected
                ? activePillFill(context)
                : hovered || pressed
                    ? light.withValues(alpha: AppPill.hoverTint)
                    : idleFill
                        ? AppPill.idle
                        : AppPill.idle.withValues(alpha: 0);
    // Un halo court, dehors seulement : sous un voile, il l'éclaircirait. Pour
    // Lire et le focus seuls : autour de chaque choix, il brouillait la page.
    final glow = focused
        ? AppPill.focusGlow
        : primary && (tinted || lifted)
            ? AppPill.glow
            : 0.0;
    final duration =
        AppMotion.enabled(context) ? AppDurations.hover : Duration.zero;
    final content = child ?? const SizedBox();
    return AnimatedScale(
      scale: pressed
          ? AppMaterial.pressScale
          : lifted && !selected
              ? AppMaterial.primaryHoverScale
              : 1,
      duration: duration,
      curve: AppMotion.easeOut,
      child: CustomPaint(
        foregroundPainter: this.focused ? const _FocusRingPainter() : null,
        child: AnimatedContainer(
          duration: duration,
          curve: AppMotion.easeOut,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: AppMaterial.pill,
            boxShadow: [
              BoxShadow(
                  color: (focused ? AppColors.focus : light)
                      .withValues(alpha: glow),
                  blurRadius:
                      focused ? AppPill.focusGlowBlur : AppPill.glowBlur,
                  blurStyle: BlurStyle.outer),
            ],
          ),
          child: _PillFocus(
            focused: focused,
            child: CustomPaint(
              // Au focus, le blanc reste pur.
              painter: focused || fill.a == 0
                  ? null
                  : _GrainPainter(
                      pool: primary && tinted ? light : null,
                      strength: primary ? AppPill.grainPrimary : AppPill.grain),
              child: DefaultTextStyle.merge(
                style: focused
                    ? const TextStyle(color: AppColors.background)
                    : null,
                child: IconTheme.merge(
                  data: IconThemeData(
                      color: focused ? AppColors.background : null),
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Le remplissage d'un choix actif : la teinte claire sur une fiche, un blanc
/// léger ailleurs.
Color activePillFill(BuildContext context) =>
    GlassTint.lightOf(context)?.withValues(alpha: AppPill.selectedTint) ??
    AppPill.selectedNeutral;

class _PillFocus extends InheritedWidget {
  const _PillFocus({required this.focused, required super.child});
  final bool focused;

  @override
  bool updateShouldNotify(_PillFocus oldWidget) => focused != oldWidget.focused;
}

/// La couleur d'un verre teinté sous un texte blanc : [light], plus saturée et
/// assombrie jusqu'à 4,5:1.
Color deepOf(Color light) {
  final hsl = HSLColor.fromColor(light);
  final deep = hsl.withSaturation((hsl.saturation * AppPill.deepSaturation)
      .clamp(0.0, AppPill.deepMaxSaturation));
  var lightness = AppPill.deepLightness;
  while (contrastRatio(
          AppColors.textPrimary, deep.withLightness(lightness).toColor()) <
      TintLimits.minContrast) {
    lightness -= .01;
  }
  return deep.withLightness(lightness).toColor();
}

/// Le grain du verre dépoli, toujours le même, et la lumière de la teinte
/// posée au fond du bouton principal ([pool]).
class _GrainPainter extends CustomPainter {
  const _GrainPainter({required this.strength, this.pool});
  final double strength;
  final Color? pool;

  static final _points = <Size, (Float32List, Float32List)>{};

  static (Float32List, Float32List) _grain(Size size) {
    if (_points.length > 64) _points.clear();
    return _points.putIfAbsent(size, () {
      final random = math.Random(7);
      final count = (size.width * size.height / AppPill.grainArea / 2).ceil();
      Float32List half() {
        final points = Float32List(count * 2);
        for (var i = 0; i < count; i++) {
          points[i * 2] = random.nextDouble() * size.width;
          points[i * 2 + 1] = random.nextDouble() * size.height;
        }
        return points;
      }

      return (half(), half());
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    canvas
      ..save()
      ..clipRRect(AppMaterial.pill.toRRect(rect));
    if (pool case final light?) {
      canvas.drawRect(
          rect,
          Paint()
            ..shader = ui.Gradient.radial(
                Offset(size.width * .5, size.height * 1.25), size.width * .62, [
              light.withValues(alpha: AppPill.pool),
              light.withValues(alpha: 0)
            ]));
    }
    final (bright, dark) = _grain(size);
    final paint = Paint()..strokeWidth = 1;
    canvas
      ..drawRawPoints(ui.PointMode.points, bright,
          paint..color = Colors.white.withValues(alpha: strength))
      ..drawRawPoints(ui.PointMode.points, dark,
          paint..color = Colors.black.withValues(alpha: strength))
      ..restore();
  }

  @override
  bool shouldRepaint(_GrainPainter oldDelegate) =>
      strength != oldDelegate.strength || pool != oldDelegate.pool;
}

/// L'anneau net d'un bouton focalisé, à quelques pixels de lui.
class _FocusRingPainter extends CustomPainter {
  const _FocusRingPainter();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
      AppMaterial.pill.toRRect((Offset.zero & size).inflate(AppPill.focusGap)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = AppPill.focusStroke
        ..color = AppColors.focus);

  @override
  bool shouldRepaint(_FocusRingPainter oldDelegate) => false;
}
