import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart' show MeshZone, TintLimits;

import 'awards.dart';

/// Les dessins sont cotés sur ce ticket, puis mis à l'échelle.
const _design = Size(232, 464);

/// Le prix dessiné dans le grain du 5/5 : un semis de points, plus dense là
/// où le dessin est clair. Blanc : la couleur vient de l'encre posée dessus.
class PrizeGrain extends CustomPainter {
  const PrizeGrain(this.prize, {this.color});
  final SeancePrize prize;
  final Color? color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final image = _imageOf(prize, size);
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if (color case final color?) {
      paint.colorFilter = ColorFilter.mode(color, BlendMode.srcIn);
    }
    canvas.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        paint);
  }

  @override
  bool shouldRepaint(PrizeGrain old) =>
      old.prize != prize || old.color != color;
}

/// Les dessins déjà faits : les mêmes pour tous les tickets d'un prix.
final _images = <(SeancePrize, int, int), ui.Image>{};

ui.Image _imageOf(SeancePrize prize, Size size) {
  const density = AppHistoryLayout.prizeDensity;
  final key =
      (prize, (size.width * density).ceil(), (size.height * density).ceil());
  // Le plus récent à la fin ; le plus ancien part.
  final kept = _images.remove(key);
  if (kept != null) return _images[key] = kept;
  if (_images.length >= AppHistoryLayout.prizeImages) {
    _images.remove(_images.keys.first);
  }
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(density);
  final zone = Offset.zero & size;
  canvas.saveLayer(zone, Paint());
  final random = math.Random(prize.index);
  const step = AppHistoryLayout.perfectGrainStep;
  canvas.drawPoints(
      ui.PointMode.points,
      [
        for (var y = 0.0; y < size.height; y += step)
          for (var x = 0.0; x < size.width; x += step)
            if (random.nextDouble() < AppHistoryLayout.prizeFill)
              Offset(x + random.nextDouble() * step,
                  y + random.nextDouble() * step)
      ],
      Paint()
        ..color = AppColors.textPrimary
        ..strokeWidth = AppHistoryLayout.prizeGrainWidth);
  // Le clair du dessin devient l'opacité des points.
  canvas.saveLayer(
      zone,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..colorFilter = const ColorFilter.matrix([
          0,
          0,
          0,
          0,
          255,
          0,
          0,
          0,
          0,
          255,
          0,
          0,
          0,
          0,
          255,
          1,
          0,
          0,
          0,
          0
        ]));
  final scale =
      math.min(size.width / _design.width, size.height / _design.height);
  canvas
    ..translate((size.width - _design.width * scale) / 2,
        (size.height - _design.height * scale) / 2)
    ..scale(scale);
  switch (prize) {
    case SeancePrize.oscar:
      _figure(canvas);
    case SeancePrize.palme:
      _palm(canvas);
    case SeancePrize.cesar:
      _block(canvas);
    case SeancePrize.emmy:
      _wings(canvas);
  }
  canvas
    ..restore()
    ..restore();
  final picture = recorder.endRecording();
  final image = picture.toImageSync(key.$2, key.$3);
  picture.dispose();
  return _images[key] = image;
}

Color _grey(int v) => Color.fromARGB(255, v, v, v);

/// Le modelé d'un volume rond, éclairé de la gauche.
Paint _metal(double w) => Paint()
  ..shader = ui.Gradient.linear(Offset(-w, 0), Offset(w, 0), [
    _grey(170),
    _grey(255),
    _grey(136),
    _grey(102),
    _grey(255),
  ], const [
    0,
    .3,
    .62,
    .85,
    1
  ]);

Paint _stroke(int v, double width) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeWidth = width
  ..color = _grey(v);

void _mirror(Canvas canvas, VoidCallback draw) {
  draw();
  canvas
    ..save()
    ..scale(-1, 1);
  draw();
  canvas.restore();
}

/// Oscar : une figure debout, l'épée tenue devant elle, sur un socle.
void _figure(Canvas canvas) {
  canvas
    ..translate(116, 34)
    ..scale(1.16);
  final body = _metal(30);
  canvas
    ..drawOval(
        Rect.fromCenter(center: const Offset(0, 14), width: 21, height: 28),
        body)
    ..drawRect(const Rect.fromLTWH(-4.5, 25, 9, 10), body)
    ..drawPath(
        Path()
          ..moveTo(-5, 33)
          ..cubicTo(-16, 37, -31, 37, -33, 50)
          ..cubicTo(-35, 68, -30, 82, -22, 96)
          ..lineTo(-17, 104)
          ..cubicTo(-21, 122, -20, 140, -16, 164)
          ..cubicTo(-13, 190, -13, 214, -11, 240)
          ..lineTo(11, 240)
          ..cubicTo(13, 214, 13, 190, 16, 164)
          ..cubicTo(20, 140, 21, 122, 17, 104)
          ..lineTo(22, 96)
          ..cubicTo(30, 82, 35, 68, 33, 50)
          ..cubicTo(31, 37, 16, 37, 5, 33)
          ..close(),
        body);
  final cut = _stroke(0, 1.6);
  _mirror(
      canvas,
      () => canvas
        ..drawPath(
            Path()
              ..moveTo(21, 56)
              ..cubicTo(20, 72, 14, 82, 4, 88),
            cut)
        ..drawPath(
            Path()
              ..moveTo(3, 54)
              ..quadraticBezierTo(12, 62, 20, 54),
            cut));
  final light = Paint()..color = _grey(255);
  canvas
    ..drawRect(const Rect.fromLTWH(-1.6, 82, 3.2, 150), light)
    ..drawRect(const Rect.fromLTWH(-9, 92, 18, 3), light)
    ..drawOval(
        Rect.fromCenter(center: const Offset(0, 246), width: 50, height: 12),
        _metal(34))
    ..drawRect(const Rect.fromLTWH(-25, 246, 50, 9), _metal(34))
    ..drawRect(const Rect.fromLTWH(-32, 258, 64, 24), _metal(42))
    ..drawRect(const Rect.fromLTWH(-37, 284, 74, 7), _metal(42));
}

/// Palme d'or : une palme courbe, ses folioles de part et d'autre.
void _palm(Canvas canvas) {
  canvas
    ..translate(112, 44)
    ..scale(1.08);
  Offset at(double t) {
    final u = 1 - t;
    return const Offset(-34, 300) * (u * u * u) +
        const Offset(-30, 170) * (3 * u * u * t) +
        const Offset(34, 110) * (3 * u * t * t) +
        const Offset(30, 2) * (t * t * t);
  }

  const leaves = 26;
  for (var i = 0; i < leaves; i++) {
    final k = i / (leaves - 1);
    final t = .2 + .8 * k;
    final p = at(t);
    final dir = (at(math.min(1, t + .01)) - at(t - .01)).direction;
    final swell = math.sin(math.pi * math.min(1, (t - .1) * 1.02));
    final length = 26.0 + 62 * math.pow(math.max(0.0, swell), .8);
    for (final side in const [-1, 1]) {
      final angle = dir + side * (1.02 - .62 * k);
      final tip =
          p + Offset.fromDirection(angle, length) + Offset(0, length * .12);
      final mid = p + Offset.fromDirection(angle - side * .2, length * .5);
      final wide = Offset.fromDirection(angle + math.pi / 2, 4.4);
      canvas.drawPath(
          Path()
            ..moveTo(p.dx, p.dy)
            ..quadraticBezierTo(
                mid.dx + wide.dx, mid.dy + wide.dy, tip.dx, tip.dy)
            ..quadraticBezierTo(mid.dx - wide.dx, mid.dy - wide.dy, p.dx, p.dy),
          Paint()
            ..shader = ui.Gradient.linear(
                p,
                tip,
                side > 0
                    ? [_grey(150), _grey(230)]
                    : [_grey(255), _grey(160)]));
    }
  }
  for (var i = 0; i < 60; i++) {
    canvas.drawLine(
        at(i / 60), at((i + 1) / 60), _stroke(255, 5 - 3.6 * i / 60));
  }
}

/// César : un bloc de métal compressé, des tôles pliées et serrées.
void _block(Canvas canvas) {
  canvas
    ..translate(116, 48)
    ..scale(1.12);
  final random = math.Random(11);
  double r() => random.nextDouble();
  double wave(double y, double a, double b, double shift) =>
      5 * math.sin(y / a + shift) + 3 * math.sin(y / b);
  final outline = Path()..moveTo(-46 + wave(0, 19, 7, 0), 6);
  for (var x = -40.0; x <= 40; x += 10) {
    outline.lineTo(x, r() * 9);
  }
  for (var y = 8.0; y <= 280; y += 6) {
    outline.lineTo(46 + wave(y, 23, 6, 2), y);
  }
  for (var y = 280.0; y >= 8; y -= 6) {
    outline.lineTo(-46 + wave(y, 19, 7, 0), y);
  }
  outline.close();
  canvas
    ..clipPath(outline)
    ..drawRect(
        const Rect.fromLTWH(-70, -5, 140, 300), Paint()..color = _grey(119));
  for (var i = 0; i < 210; i++) {
    final x = -56 + r() * 100, y = -6 + r() * 286;
    final w = 9 + r() * 32, h = 5 + r() * 20, skew = (r() - .5) * 16;
    final light = 110 + random.nextInt(145);
    canvas.drawPath(
        Path()
          ..moveTo(x, y + r() * 5)
          ..lineTo(x + w, y + skew)
          ..lineTo(x + w - r() * 7, y + h + skew * .5)
          ..lineTo(x + w * .45, y + h + r() * 5)
          ..lineTo(x + r() * 5, y + h)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(Offset(x, y), Offset(x + w * .4, y + h),
              [_grey(light), _grey((light * .45).round())]));
  }
}

/// Emmy : une figure ailée qui lève un atome.
void _wings(Canvas canvas) {
  canvas
    ..translate(116, 40)
    ..scale(1.1);
  _mirror(canvas, () {
    for (var i = 0; i < 9; i++) {
      final k = i / 8;
      final x = 36 + 34 * math.sin(k * 2.2 + .5), y = 30 + k * 118;
      canvas.drawPath(
          Path()
            ..moveTo(5, 104 + k * 16)
            ..quadraticBezierTo(x * .45, y + 10 - k * 18, x + 6, y)
            ..quadraticBezierTo(x * .6, y + 24 - k * 12, 5, 113 + k * 17),
          Paint()
            ..shader = ui.Gradient.linear(const Offset(6, 112), Offset(x, y),
                [_grey(110), _grey(i.isOdd ? 255 : 195)]));
    }
  });
  final body = _metal(22);
  canvas
    ..drawOval(
        Rect.fromCenter(center: const Offset(0, 86), width: 14, height: 18),
        body)
    ..drawRect(const Rect.fromLTWH(-3, 93, 6, 8), body)
    ..drawPath(
        Path()
          ..moveTo(-4, 99)
          ..cubicTo(-16, 102, -15, 118, -9, 134)
          ..cubicTo(-13, 160, -19, 196, -22, 242)
          ..lineTo(22, 242)
          ..cubicTo(19, 196, 13, 160, 9, 134)
          ..cubicTo(15, 118, 16, 102, 4, 99)
          ..close(),
        body);
  for (final x in const [-9.0, -3.0, 4.0, 10.0]) {
    canvas.drawPath(
        Path()
          ..moveTo(x * .4, 140)
          ..quadraticBezierTo(x * .8, 190, x * 1.5, 240),
        _stroke(0, 1.2));
  }
  _mirror(
      canvas,
      () => canvas.drawPath(
          Path()
            ..moveTo(9, 104)
            ..quadraticBezierTo(24, 84, 14, 58),
          _stroke(225, 4.5)));
  for (var i = 0; i < 4; i++) {
    canvas
      ..save()
      ..translate(0, 30)
      ..rotate(i * math.pi / 4)
      ..drawOval(Rect.fromCenter(center: Offset.zero, width: 60, height: 20),
          _stroke(255, 1.8))
      ..restore();
  }
  canvas
    ..drawCircle(const Offset(0, 30), 5, Paint()..color = _grey(255))
    ..drawOval(
        Rect.fromCenter(center: const Offset(0, 248), width: 54, height: 14),
        _metal(34))
    ..drawRect(const Rect.fromLTWH(-27, 248, 54, 16), _metal(34))
    ..drawRect(const Rect.fromLTWH(-33, 266, 66, 18), _metal(34));
}

/// Les couleurs du film dans le cristal : celles de l'affiche, là où elles
/// s'y trouvent ([zones], cf. `pageMeshZones`), éclaircies pour que le verre
/// reste lumineux sur une image sombre. Un film sans couleur garde un cristal
/// clair.
Color crystalColor(List<MeshZone> zones, Color tint, double x, double y) {
  var r = 0.0, g = 0.0, b = 0.0, total = 0.0;
  for (final (i, z) in zones.indexed) {
    if (z.color.a == 0 || z.strength == 0) continue;
    // Les premières zones sont la moitié basse de l'image.
    final dy = (i < TintLimits.meshColumns ? .5 + z.y / 2 : z.y / 2) - y;
    final dx = (z.x - x) * .5;
    final weight = z.strength / math.pow(dx * dx + dy * dy + .004, 2);
    r += z.color.r * weight;
    g += z.color.g * weight;
    b += z.color.b * weight;
    total += weight;
  }
  final color = total == 0
      ? tint
      : Color.from(alpha: 1, red: r / total, green: g / total, blue: b / total);
  final hsl = HSLColor.fromColor(color);
  return hsl
      .withSaturation(hsl.saturation < AppHistoryLayout.crystalGrey
          ? hsl.saturation
          : (hsl.saturation * AppHistoryLayout.crystalVivid).clamp(
              AppHistoryLayout.crystalSaturationMin,
              AppHistoryLayout.crystalSaturationMax))
      .withLightness(hsl.lightness.clamp(AppHistoryLayout.crystalLightnessMin,
          AppHistoryLayout.crystalLightnessMax))
      .toColor();
}

/// La tranche de cristal (Palme d'or) : un biseau poli en longues facettes,
/// aux couleurs du film.
class CrystalEdge extends CustomPainter {
  const CrystalEdge(this.path, this.zones, this.tint);
  final Path path;
  final List<MeshZone> zones;
  final Color tint;

  @override
  void paint(Canvas canvas, Size size) {
    const outer = AppHistoryLayout.crystalWidth * 2;
    const inner = AppHistoryLayout.crystalWidth * .92;
    Paint stroke(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color;
    final white = AppColors.textPrimary;
    canvas
      ..save()
      ..clipPath(path)
      // L'arête intérieure, que le verre recouvre à moitié.
      ..drawPath(path, stroke(white.withValues(alpha: .6), outer + 1.2));
    final contours = path.computeMetrics().toList();
    void film(double width) {
      for (final metric in contours) {
        const step = 5.0;
        for (var u = 0.0; u < metric.length; u += step) {
          final p = metric
              .getTangentForOffset(math.min(metric.length, u + step / 2))!
              .position;
          canvas.drawPath(
              metric.extractPath(u, u + step + .6),
              stroke(
                  crystalColor(
                      zones, tint, p.dx / size.width, p.dy / size.height),
                  width));
        }
      }
    }

    void facets(int seed, double width, double shade) {
      final random = math.Random(seed);
      for (final metric in contours) {
        for (var u = 0.0; u < metric.length;) {
          final end = u + 26 + random.nextDouble() * 58;
          final light = random.nextDouble() >= shade;
          canvas.drawPath(
              metric.extractPath(u, end),
              stroke(
                  (light ? white : AppColors.scrim).withValues(
                      alpha: (light ? .08 : .1) + random.nextDouble() * .2),
                  width));
          u = end;
        }
      }
    }

    film(outer);
    facets(21, outer, .5);
    canvas.drawPath(path, stroke(white.withValues(alpha: .5), inner + 1));
    film(inner);
    facets(4, inner, 0);
    canvas.restore();
  }

  @override
  bool shouldRepaint(CrystalEdge old) =>
      old.path != path || old.zones != zones || old.tint != tint;
}

/// La tranche de bronze (César) : des tôles froissées qui se recouvrent.
class BronzeEdge extends CustomPainter {
  const BronzeEdge(this.path);
  final Path path;

  @override
  void paint(Canvas canvas, Size size) {
    const base = AppHistoryLayout.bronzeEdge;
    Color lit(double v) => Color.from(
        alpha: 1,
        red: math.min(1, base.r * v),
        green: math.min(1, base.g * v),
        blue: math.min(1, base.b * v));
    canvas
      ..save()
      ..clipPath(path)
      ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = AppHistoryLayout.bronzeWidth * 1.4
            ..color = lit(.55));
    final random = math.Random(8);
    double r() => random.nextDouble();
    for (final metric in path.computeMetrics()) {
      // De quel côté du trait est le ticket.
      final start = metric.getTangentForOffset(metric.length / 2)!;
      Offset normal(ui.Tangent t) => Offset(-t.vector.dy, t.vector.dx);
      final side = path.contains(start.position + normal(start) * 2) ? 1 : -1;
      final strips = (metric.length / AppHistoryLayout.bronzeStrip).round();
      for (var i = 0; i < strips; i++) {
        final u = r() * metric.length, length = 6 + r() * 30;
        final d = r() * 2.6, tilt = (r() - .5) * 2.4;
        final from = d + .7 + r() * 1.9, to = d + .7 + r() * 2.4;
        final near = <Offset>[], far = <Offset>[];
        for (var k = 0.0; k <= 1; k += .125) {
          final t =
              metric.getTangentForOffset((u + length * k) % metric.length)!;
          final n = normal(t) * side.toDouble();
          near.add(t.position + n * math.max(0, d + tilt * k));
          far.add(t.position + n * (from + (to - from) * k));
        }
        canvas.drawPath(Path()..addPolygon([...near, ...far.reversed], true),
            Paint()..color = lit(.4 + r()));
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(BronzeEdge old) => old.path != path;
}

/// Le reflet qui court sur une tranche, avec la souris.
class EdgeSheen extends CustomPainter {
  EdgeSheen(this.path, this.width, this.sheen) : super(repaint: sheen);
  final Path path;
  final double width;
  final ValueNotifier<double> sheen;

  @override
  void paint(Canvas canvas, Size size) {
    const reach = AppHistoryLayout.edgeSheenReach;
    final light = AppColors.textPrimary;
    canvas
      ..save()
      ..clipPath(path)
      ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = width * 2
            ..shader = LinearGradient(colors: [
              light.withValues(alpha: 0),
              light.withValues(alpha: AppHistoryLayout.edgeSheen),
              light.withValues(alpha: 0),
            ]).createShader(Rect.fromCenter(
                center: Offset(size.width * sheen.value, size.height / 2),
                width: size.width * reach,
                height: size.height)))
      ..restore();
  }

  @override
  bool shouldRepaint(EdgeSheen old) =>
      old.path != path || old.width != width || old.sheen != sheen;
}
