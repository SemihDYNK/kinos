import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:kinos/screens/shared/kinos_mark_geometry.dart';
import 'package:kinos/screens/shared/wordmark_letters.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/update_intro/update_intro_films.dart';
import 'package:kinos/update_intro/update_intro_timeline.dart';

/// « KINOS 1.0 » dans les lettres du logotype : le 1 est dessiné pour lui, le
/// 0 est son O. Repère de 256 unités, bord gauche à 0.
abstract final class UpdateWord {
  static const _left = 20.0;

  static final Path path = () {
    final one = Path()
      ..moveTo(96, 26)
      ..lineTo(44, 26)
      ..lineTo(0, 62)
      ..lineTo(0, 116)
      ..lineTo(38, 90)
      ..lineTo(38, 230)
      ..lineTo(96, 230)
      ..close()
      ..addRect(const Rect.fromLTRB(122, 178, 174, 230));
    final zero = wordmarkLetters[2];
    final at = wordmarkRight - _left + AppUpdateIntro.wordGap;
    return Path()
      ..addPath(KinosMarkGeometry.signature, const Offset(-_left, 0))
      ..addPath(
          Path()
            ..fillType = PathFillType.nonZero
            ..addPath(wordmarkLetters[0], Offset.zero)
            ..addPath(wordmarkLetters[1], Offset.zero)
            ..addPath(wordmarkLetters[2], Offset.zero)
            ..addPath(wordmarkLetters[3], Offset.zero),
          const Offset(-_left, 0))
      ..addPath(one, Offset(at, 0))
      ..addPath(zero, Offset(at + 200 - zero.getBounds().left, 0));
  }();

  static final double width = path.getBounds().right;

  /// La même forme, floue, au quart de sa taille : sa lueur, calculée une
  /// fois. Large ([wide]) ou serrée.
  static ui.Image glow(double height, {required bool wide}) {
    final scale = height / 256 / glowScale;
    final sigma = (wide ? glowWide : glowTight) / glowScale;
    final margin = sigma * 3;
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..translate(margin, margin)
      ..scale(scale)
      ..drawPath(
          path,
          Paint()
            ..color = AppColors.textPrimary
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma));
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
        (width * scale + margin * 2).ceil(), (256 * scale + margin * 2).ceil());
    picture.dispose();
    return image;
  }

  static const glowScale = 4.0;
  static const glowWide = 46.0;
  static const glowTight = 14.0;
}

/// La couleur d'un film, relevée en lumière : sa teinte, plus claire. Un gris
/// reste un gris.
Color lineLight(Color color, double lightness) {
  final hsl = HSLColor.fromColor(color);
  final saturation = hsl.saturation < .07
      ? hsl.saturation
      : (hsl.saturation * 1.15 + .12).clamp(.5, .88);
  return hsl.withSaturation(saturation).withLightness(lightness).toColor();
}

/// Ce que la scène garde d'une image à l'autre : couleurs, textes, lueurs,
/// et la mémoire du maillage.
class UpdateIntroScene {
  UpdateIntroScene(
      {required this.films,
      required this.timeline,
      required this.titles,
      required this.tint}) {
    final known = [
      for (final film in films)
        if (film?.color case final color?) color
    ];
    final light = tint == null ? null : HSLColor.fromColor(tint!);
    glow = light == null || light.saturation < .07
        ? AppColors.textPrimary
        : HSLColor.fromAHSL(1, light.hue, .62, .74).toColor();
    for (var i = 0; i < films.length; i++) {
      final color = films[i]?.color ??
          (known.isEmpty ? glow : known[(i * 31) % known.length]);
      base.add(lineLight(color, .58).toARGB32() & 0xFFFFFF);
      hot.add(lineLight(color, .80).toARGB32() & 0xFFFFFF);
    }
    final count = films.length;
    // Une ligne : trois sommets par palier ; deux fois pour les plus larges
    // (leur halo), plus les éclats qui la remontent.
    final sections =
        count * (AppUpdateIntro.curveSteps + 1) * 3 ~/ 2 + count * 4;
    _positions = Float32List(sections * 6);
    _colors = Int32List(sections * 3);
    _indices = Uint16List(sections * 12);
  }

  /// Un film par ligne ; null pour une ligne neutre.
  final List<IntroFilm?> films;
  final UpdateIntroTimeline timeline;

  /// Titre et date des premières lignes.
  final List<({TextPainter title, TextPainter? date})> titles;
  final Color? tint;

  /// La lueur du faisceau et des lettres : blanche, à peine teintée par le
  /// film de l'accueil.
  late final Color glow;
  final base = <int>[], hot = <int>[];

  late final Float32List _positions;
  late final Int32List _colors;
  late final Uint16List _indices;
  int _vertices = 0, _triangles = 0;

  ui.Image? _tight, _wide;
  double _glowHeight = 0;

  (ui.Image, ui.Image) wordGlow(double height) {
    if (_glowHeight != height) {
      _tight?.dispose();
      _wide?.dispose();
      _tight = _wide = null;
      _glowHeight = height;
    }
    return (
      _tight ??= UpdateWord.glow(height, wide: false),
      _wide ??= UpdateWord.glow(height, wide: true),
    );
  }

  void dispose() {
    _tight?.dispose();
    _wide?.dispose();
    for (final text in titles) {
      text.title.dispose();
      text.date?.dispose();
    }
  }
}

/// La scène entière, du noir derrière la lame jusqu'à l'accueil ouvert.
/// [time] : secondes depuis la sortie de la lame.
class UpdateIntroPainter extends CustomPainter {
  UpdateIntroPainter(
      {required this.scene, required this.images, required this.time})
      : super(repaint: time);

  final UpdateIntroScene scene;
  final List<IntroImage> images;
  final ValueListenable<double> time;

  static const _h = AppUpdateIntro.height;
  static const _lean = AppUpdateIntro.lean;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale = size.height / _h;
    final width = size.width / scale;
    final axis = width * AppUpdateIntro.axis;
    final t = time.value;
    final line = scene.timeline;
    canvas.save();
    canvas.scale(scale);
    canvas.clipRect(Rect.fromLTWH(0, 0, width, _h));

    final open = smooth(unit(t, line.opening, line.end));
    final left = axis - open * (axis + 640);
    final right = axis + open * (width - axis + 760);
    if (open > 0) {
      // L'accueil est derrière : on ne peint que les deux côtés.
      final black = Paint()..color = AppColors.scrim;
      canvas.drawPath(_side(-width, left), black);
      canvas.drawPath(_side(right, width * 2), black);
    } else {
      canvas.drawRect(
          Rect.fromLTWH(0, 0, width, _h), Paint()..color = AppColors.scrim);
    }
    if (t < 0) {
      canvas.restore();
      return;
    }

    if (t < line.gathered) {
      _lines(canvas, t, width, axis, 1.2 / scale);
      _windows(canvas, t, width, axis);
      _titles(canvas, t, width, axis);
      final e = unit(t, line.gather + .15, line.gathered);
      if (e > 0) {
        final y = _meeting(e);
        final w = ui.lerpDouble(3, AppUpdateIntro.beamWidth, e)!;
        _beam(canvas, axis, w, 1, bottom: math.min(_h + 20, y));
        _meetingGlow(canvas, axis + _lean * (y - _h / 2), y);
      }
    } else if (t < line.impact) {
      final thin = settle(unit(t, line.gathered, line.gathered + .22));
      _beam(
          canvas,
          axis,
          ui.lerpDouble(
              AppUpdateIntro.beamWidth, AppUpdateIntro.beamWidthThin, thin)!,
          ui.lerpDouble(1, .55, thin)!);
    } else {
      _impact(canvas, t - line.impact, open, width, axis, left, right);
    }
    canvas.restore();
  }

  /// Tout ce qui est entre deux abscisses, coupé en biais.
  Path _side(double from, double to) {
    const k = _lean * _h / 2;
    return Path()
      ..moveTo(from - k, 0)
      ..lineTo(to - k, 0)
      ..lineTo(to + k, _h)
      ..lineTo(from + k, _h)
      ..close();
  }

  /// Hauteur du point où les lignes se rejoignent : il descend l'écran.
  static double _meeting(double e) => -420 + 2100 * e * e * (2.2 - 1.2 * e);

  void _lines(Canvas canvas, double t, double width, double axis, double soft) {
    final line = scene.timeline;
    final bend = smooth(unit(t, line.gather, line.gather + 1));
    final meet = _meeting(unit(t, line.gather + .15, line.gathered));
    final stretch = width / AppUpdateIntro.referenceWidth;
    final drift = 58 - 57.6 * t;
    final dim = line.crowd
        ? ui.lerpDouble(1, AppUpdateIntro.crowdDim,
            smooth(unit(t, AppUpdateIntro.crowdFrom + 1.3, line.gather)))!
        : 1.0;
    scene._vertices = scene._triangles = 0;
    final top = bend > 0 ? math.max(-100.0, meet) : -100.0;
    const bottom = _h + 60;

    for (var i = 0; i < line.lines.length; i++) {
      final l = line.lines[i];
      final p = t - l.start;
      if (p < 0) continue;
      final rise = settle((p / (i == 0 ? .8 : .5)).clamp(0.0, 1.0));
      final flash = math.exp(-p * 3.2);
      final offset = (l.offset + (l.depth - 1) * drift) * stretch;

      double xAt(double y) {
        var o = offset;
        if (bend > 0) {
          final u = (y - meet) / 950;
          final spread = u <= 0 ? 0.0 : u * u / (u * u + .16) * 1.16;
          o *= 1 + (spread - 1) * bend;
        }
        return axis + o * (.8 + .4 * y / _h) + _lean * (y - _h / 2);
      }

      final from = bottom, to = math.max(top, bottom - (bottom + 100) * rise);
      if (to >= from) continue;
      final opacity =
          (l.opacity * (l.near ? 1 : dim) * (1 + flash)).clamp(0.0, 1.0);
      final color = _mix(scene.base[i], scene.hot[i], flash);
      final half = l.width * (1 + flash * 1.4) / 2 + soft;
      final steps = bend > 0 ? AppUpdateIntro.curveSteps : 1;
      _strip(xAt, from, to, steps, half, color, opacity);
      if (l.width > 3) {
        _strip(xAt, from, to, steps, half * 3.4, color, opacity * .2);
      }
      // L'éclat qui remonte la ligne.
      if (l.depth > .75 && l.width < 4 && rise >= 1) {
        const period = 1100.0;
        final length = 90 * l.depth;
        final travel =
            900 * l.depth * (t + bend * math.max(0, t - line.gather - .5)) +
                l.phase;
        for (var y = bottom - travel % period; y > -160; y -= period) {
          if (y - length < top) continue;
          _strip(xAt, y, y - length, 1, l.width * .62 + soft, scene.hot[i],
              opacity * .8,
              fade: true);
        }
      }
    }
    if (scene._triangles == 0) return;
    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      Float32List.sublistView(scene._positions, 0, scene._vertices * 2),
      colors: Int32List.sublistView(scene._colors, 0, scene._vertices),
      indices: Uint16List.sublistView(scene._indices, 0, scene._triangles * 3),
    );
    canvas.drawVertices(
        vertices, BlendMode.dst, Paint()..blendMode = BlendMode.plus);
    vertices.dispose();
  }

  static int _mix(int a, int b, double t) {
    int channel(int shift) {
      final x = a >> shift & 0xFF, y = b >> shift & 0xFF;
      return (x + (y - x) * t).round() << shift;
    }

    return channel(16) | channel(8) | channel(0);
  }

  /// Un ruban de [y0] à [y1] : plein au milieu, éteint sur ses bords.
  /// [fade] : éteint aussi à son départ.
  void _strip(double Function(double) xAt, double y0, double y1, int steps,
      double half, int rgb, double opacity,
      {bool fade = false}) {
    final positions = scene._positions,
        colors = scene._colors,
        indices = scene._indices;
    if (scene._vertices + (steps + 1) * 3 > 65535 ||
        (scene._vertices + (steps + 1) * 3) * 2 > positions.length ||
        (scene._triangles + steps * 4) * 3 > indices.length) {
      return;
    }
    final full = (opacity * 255).round() << 24 | rgb;
    var previous = xAt(y0);
    final step = (y1 - y0) / steps;
    for (var k = 0; k <= steps; k++) {
      final y = y0 + step * k;
      final x = k == 0 ? previous : xAt(y);
      // Couchée, la ligne garde son épaisseur.
      final slope =
          k == 0 ? (xAt(y0 + step) - x) / step : (x - previous) / step;
      previous = x;
      final reach = half * math.sqrt(1 + math.min(64, slope * slope));
      final v = scene._vertices;
      positions
        ..[v * 2] = x - reach
        ..[v * 2 + 1] = y
        ..[v * 2 + 2] = x
        ..[v * 2 + 3] = y
        ..[v * 2 + 4] = x + reach
        ..[v * 2 + 5] = y;
      colors
        ..[v] = rgb
        ..[v + 1] = fade && k == 0 ? rgb : full
        ..[v + 2] = rgb;
      scene._vertices += 3;
      if (k == 0) continue;
      var n = scene._triangles * 3;
      for (final side in const [0, 1]) {
        final a = v - 3 + side,
            b = v - 2 + side,
            c = v + side,
            d = v + 1 + side;
        indices
          ..[n++] = a
          ..[n++] = b
          ..[n++] = c
          ..[n++] = b
          ..[n++] = d
          ..[n++] = c;
      }
      scene._triangles += 4;
    }
  }

  /// Les films qui s'ouvrent entre deux arêtes, puis se referment.
  void _windows(Canvas canvas, double t, double width, double axis) {
    final line = scene.timeline;
    final stretch = width / AppUpdateIntro.referenceWidth;
    final bend = smooth(unit(t, line.gather, line.gather + .8));
    for (var i = 0; i < line.windows.length && i < images.length; i++) {
      final w = line.windows[i];
      final p = (t - w.start) / w.length;
      if (p <= 0 || p >= 1) continue;
      final open =
          smooth((p / .3).clamp(0.0, 1.0)) * (1 - smooth(unit(p, .66, 1)));
      if (open <= 0) continue;
      final slide = -46 * (p - .5);
      final x = axis + w.offset * stretch * (1 - bend * .3) + slide;
      final half = w.width * open / 2;
      final shape = _side(x - half, x + half);
      final IntroImage(:image, :focus) = images[i];
      final height = _h * (1.04 + .05 * p);
      final imageWidth = height * image.width / image.height;
      // L'image couvre toujours la bande, même penchée jusqu'aux coins.
      final reach = w.width / 2 + _lean * _h / 2;
      final at = (x - imageWidth * focus - slide * .6).clamp(
          x + reach - imageWidth, math.max(x - reach, x + reach - imageWidth));
      final opacity =
          smooth((open * 1.25).clamp(0.0, 1.0)) * AppUpdateIntro.filmOpacity;
      canvas.save();
      canvas.clipPath(shape);
      canvas.drawPaint(
          Paint()..color = AppColors.scrim.withValues(alpha: opacity));
      canvas.drawImageRect(
          image,
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
          Rect.fromLTWH(at.toDouble(), (_h - height) / 2, imageWidth, height),
          Paint()
            ..filterQuality = FilterQuality.medium
            ..color = AppColors.scrim.withValues(alpha: opacity));
      canvas.drawPaint(Paint()
        ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, _h), [
          AppColors.scrim.withValues(alpha: .7),
          AppColors.scrim.withValues(alpha: 0),
          AppColors.scrim.withValues(alpha: 0),
          AppColors.scrim.withValues(alpha: .75),
        ], const [
          0,
          .3,
          .7,
          1
        ]));
      canvas.restore();
      final edge = (open * 3).clamp(0.0, 1.0);
      for (final side in [x - half, x + half]) {
        for (final (stroke, alpha) in const [
          (9.0, .1),
          (4.0, .2),
          (1.7, .95)
        ]) {
          canvas.drawLine(
              Offset(side - _lean * (_h / 2 + 20), -20),
              Offset(side + _lean * (_h / 2 + 20), _h + 20),
              Paint()
                ..blendMode = BlendMode.plus
                ..strokeWidth = stroke
                ..color = Color.lerp(AppColors.textPrimary, scene.glow, .2)!
                    .withValues(alpha: alpha * edge));
        }
      }
    }
  }

  void _titles(Canvas canvas, double t, double width, double axis) {
    final line = scene.timeline;
    final stretch = width / AppUpdateIntro.referenceWidth;
    for (var i = 0; i < scene.titles.length && i < line.lines.length; i++) {
      final l = line.lines[i];
      final p = t - l.start;
      final opacity = i == 0
          ? unit(p, .5, .9) * (1 - unit(p, 2.35, 2.55))
          : unit(p, .2, .45) * (1 - unit(p, 1.15, 1.35));
      if (opacity <= 0) continue;
      final y = AppUpdateIntro.titleHeights[i];
      final x = axis +
          l.offset * stretch * (.8 + .4 * y / _h) +
          _lean * (y - _h / 2) +
          (i == 0 ? AppUpdateIntro.firstTitleGap : AppUpdateIntro.titleGap);
      final (:title, :date) = scene.titles[i];
      final top = y - title.height * .8;
      final bounds = Rect.fromLTWH(
          x,
          top,
          math.max(title.width, date?.width ?? 0) + 4,
          title.height + (date?.height ?? 0) + 8);
      if (opacity < 1) {
        canvas.saveLayer(bounds,
            Paint()..color = AppColors.scrim.withValues(alpha: opacity));
      }
      title.paint(canvas, Offset(x, top));
      date?.paint(canvas, Offset(x, top + title.height + 4));
      if (opacity < 1) canvas.restore();
    }
  }

  /// Le faisceau : un cœur blanc, une lueur qui s'éteint toute seule.
  void _beam(Canvas canvas, double x, double width, double opacity,
      {double bottom = _h + 20}) {
    if (opacity <= 0 || bottom <= -20) return;
    canvas.save();
    canvas.transform((Matrix4.identity()
          ..setEntry(0, 1, _lean)
          ..setEntry(0, 3, -_lean * _h / 2))
        .storage);
    for (final (reach, color, alpha) in [
      (9.0, scene.glow, .2),
      (3.4, Color.lerp(scene.glow, AppColors.textPrimary, .45)!, .36),
      (1.5, AppColors.textPrimary, .95),
    ]) {
      final half = width * reach;
      canvas.drawRect(
          Rect.fromLTRB(x - half, -20, x + half, bottom),
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.linear(
                Offset(x - half, 0),
                Offset(x + half, 0),
                [
                  for (final fall in _falloff)
                    color.withValues(alpha: alpha * opacity * fall)
                ],
                _stops));
    }
    canvas.restore();
  }

  static final _stops = [for (var i = 0; i <= 12; i++) i / 12];
  static final _falloff = [
    for (var i = 0; i <= 12; i++)
      math.pow(math.cos((i / 6 - 1) * math.pi) * .5 + .5, 1.6).toDouble()
  ];

  void _meetingGlow(Canvas canvas, double x, double y) {
    if (y < -AppUpdateIntro.meetingGlow ||
        y > _h + AppUpdateIntro.meetingGlow) {
      return;
    }
    final centre = Offset(x, y);
    canvas.drawCircle(
        centre,
        AppUpdateIntro.meetingGlow,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(centre, AppUpdateIntro.meetingGlow, [
            AppColors.textPrimary.withValues(alpha: .95),
            Color.lerp(scene.glow, AppColors.textPrimary, .5)!
                .withValues(alpha: .55),
            scene.glow.withValues(alpha: .14),
            scene.glow.withValues(alpha: 0),
          ], const [
            0,
            .08,
            .35,
            1
          ]));
  }

  void _impact(Canvas canvas, double since, double open, double width,
      double axis, double left, double right) {
    final flash = math.exp(-since * 3);
    // Des lignes repartent du choc, dans les couleurs des films.
    if (flash > .03) {
      for (var i = 0; i < 22; i++) {
        final side = i.isOdd ? 1 : -1;
        final reach =
            (60 + (i * 173) % 900) * settle((since / 1.1).clamp(0.0, 1.0));
        final rgb = scene.base[(i * 23) % scene.base.length];
        final x = axis + reach * side;
        canvas.drawLine(
            Offset(x - _lean * (_h / 2 + 20), -20),
            Offset(x + _lean * (_h / 2 + 20), _h + 20),
            Paint()
              ..blendMode = BlendMode.plus
              ..strokeWidth = 1.6
              ..color = Color(0xFF000000 | rgb)
                  .withValues(alpha: .34 * flash * (.4 + (i * 37) % 10 / 16)));
      }
    }
    final from = axis + AppUpdateIntro.wordFromAxis;
    final room = width - from - AppUpdateIntro.wordMargin;
    final height =
        math.min(AppUpdateIntro.wordHeight, room * 256 / UpdateWord.width);
    if (open < 1 && height > 0) {
      canvas.save();
      if (open > 0) canvas.clipPath(_side(right, width * 2));
      paintWord(canvas, scene, Offset(from, _h / 2), height,
          lit: unit(since, .02, .8), flash: flash);
      canvas.restore();
    }
    final beam = ui.lerpDouble(15, AppUpdateIntro.beamWidthImpact, flash)! *
        (since / .05).clamp(0.0, 1.0);
    if (open <= 0) {
      _beam(canvas, axis, beam, .86 + .14 * flash);
    } else {
      final fade =
          1 - unit(time.value, scene.timeline.end - .3, scene.timeline.end);
      _beam(canvas, left, beam * .8, fade);
      _beam(canvas, right, beam * .8, fade);
    }
  }

  /// « KINOS 1.0 », son bord gauche au milieu en [at], éclairé depuis la
  /// gauche jusqu'à [lit] (0 à 1).
  static void paintWord(
      Canvas canvas, UpdateIntroScene scene, Offset at, double height,
      {required double lit, double flash = 0}) {
    if (lit <= 0) return;
    final unitSize = height / 256;
    final length = UpdateWord.width * unitSize;
    final (tight, wide) = scene.wordGlow(height);
    for (final (image, sigma, alpha) in [
      (tight, UpdateWord.glowTight, .3 + .25 * flash),
      (wide, UpdateWord.glowWide, .34 + .3 * flash),
    ]) {
      const scale = UpdateWord.glowScale;
      canvas.drawImageRect(
          image,
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
          Rect.fromLTWH(at.dx - sigma * 3, at.dy - height / 2 - sigma * 3,
              image.width * scale, image.height * scale),
          Paint()
            ..filterQuality = FilterQuality.medium
            ..blendMode = BlendMode.plus
            ..colorFilter = ColorFilter.mode(scene.glow, BlendMode.srcIn)
            ..color = AppColors.scrim.withValues(alpha: alpha * lit));
    }
    // La lumière avance : pleine derrière elle, éteinte devant.
    final front = lit * 1.45, back = front - .45;
    double shade(double x) => 1 - unit(x, back, front);
    const stops = [0.0, .125, .25, .375, .5, .625, .75, .875, 1.0];
    canvas.save();
    canvas.translate(at.dx, at.dy - height / 2);
    canvas.scale(unitSize);
    canvas.drawPath(
        UpdateWord.path,
        Paint()
          ..shader = ui.Gradient.linear(
              Offset.zero,
              Offset(length / unitSize, 0),
              [
                for (final x in stops)
                  Color.lerp(AppColors.textPrimary, scene.glow, x * .5)!
                      .withValues(alpha: shade(x))
              ],
              stops));
    canvas.restore();
  }

  @override
  bool shouldRepaint(UpdateIntroPainter old) =>
      old.scene != scene || old.images != images || old.time != time;
}
