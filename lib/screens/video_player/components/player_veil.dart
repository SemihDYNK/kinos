import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';

/// L'ombre sous les commandes : une descente vers le bas de l'image, une
/// lumière éteinte dans le coin du titre et une autre, plus petite, sous les
/// boutons d'en face. Chacune s'éteint en courbe avant de rencontrer les
/// autres : aucun bord, et jamais deux ombres l'une sur l'autre.
class PlayerVeil extends StatelessWidget {
  const PlayerVeil({this.top = true, this.bottom = true, super.key});
  final bool top;
  final bool bottom;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: TweenAnimationBuilder<Offset>(
          tween: Tween(end: Offset(top ? 1 : 0, bottom ? 1 : 0)),
          duration:
              AppMotion.enabled(context) ? AppDurations.popover : Duration.zero,
          curve: AppMotion.easeOut,
          builder: (context, shown, _) => CustomPaint(
              size: Size.infinite, painter: _VeilPainter(shown.dx, shown.dy)),
        ),
      );
}

class _VeilPainter extends CustomPainter {
  const _VeilPainter(this.top, this.bottom);
  final double top;
  final double bottom;

  static List<Color> _colors(List<double> alphas, double shown) =>
      [for (final a in alphas) AppColors.scrim.withValues(alpha: a * shown)];

  @override
  void paint(Canvas canvas, Size size) {
    // Une petite fenêtre garde une moitié d'image intacte.
    if (bottom > 0) {
      final height = math.min(AppPlayerVeil.bottomHeight, size.height * .45);
      final rect =
          Rect.fromLTRB(0, size.height - height, size.width, size.height);
      canvas.drawRect(
          rect,
          Paint()
            ..shader = ui.Gradient.linear(
                rect.bottomLeft,
                rect.topLeft,
                _colors(AppPlayerVeil.bottomAlphas, bottom),
                AppPlayerVeil.bottomStops));
    }
    if (top > 0) {
      _corner(canvas, size, Offset.zero, AppPlayerVeil.titleSize,
          AppPlayerVeil.titleAlphas, AppPlayerVeil.titleStops);
      _corner(canvas, size, Offset(size.width, 0), AppPlayerVeil.actionsSize,
          AppPlayerVeil.actionsAlphas, AppPlayerVeil.actionsStops);
    }
  }

  void _corner(Canvas canvas, Size size, Offset corner, Size reach,
      List<double> alphas, List<double> stops) {
    final width = math.min(reach.width,
        size.width * (reach.width > reach.height * 2.5 ? .7 : .28));
    final height = math.min(reach.height, size.height * .45);
    canvas
      ..save()
      ..translate(corner.dx, corner.dy)
      ..scale(width, height)
      ..drawRect(
          Rect.fromLTRB(corner.dx == 0 ? 0 : -1, 0, corner.dx == 0 ? 1 : 0, 1),
          Paint()
            ..shader =
                ui.Gradient.radial(Offset.zero, 1, _colors(alphas, top), stops))
      ..restore();
  }

  @override
  bool shouldRepaint(_VeilPainter old) =>
      old.top != top || old.bottom != bottom;
}
