import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:kinos/screens/shared/kinos_mark_geometry.dart';
import 'package:kinos/screens/shared/wordmark_letters.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/update_intro/update_intro_films.dart';
import 'package:kinos/update_intro/update_intro_shaders.dart';
import 'package:kinos/update_intro/update_intro_timeline.dart';

/// « KINOS » dans les lettres du logotype. Repère de 256 unités, bord gauche
/// à 0.
abstract final class UpdateWord {
  static const _left = 20.0;

  static final Path path = Path()
    ..addPath(KinosMarkGeometry.signature, const Offset(-_left, 0))
    ..addPath(
        Path()
          ..fillType = PathFillType.nonZero
          ..addPath(wordmarkLetters[0], Offset.zero)
          ..addPath(wordmarkLetters[1], Offset.zero)
          ..addPath(wordmarkLetters[2], Offset.zero)
          ..addPath(wordmarkLetters[3], Offset.zero),
        const Offset(-_left, 0));

  static final double width = path.getBounds().right;

  /// La même forme, floue de [sigma], réduite [reduced] fois : ses lueurs et la
  /// taille de son verre, calculées une fois.
  static ui.Image glow(double height,
      {required double sigma, double reduced = glowScale}) {
    final scale = height / 256 / reduced;
    final blur = sigma / reduced;
    final margin = blur * 3;
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..translate(margin, margin)
      ..scale(scale)
      ..drawPath(
          path,
          Paint()
            ..color = AppColors.textPrimary
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur));
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
        (width * scale + margin * 2).ceil(), (256 * scale + margin * 2).ceil());
    picture.dispose();
    return image;
  }

  /// Le mot à la taille exacte des pixels de l'écran ([height] pixels),
  /// lissé : Flutter dessine les tracés sans lissage sous Linux. Tracé plus
  /// grand, puis réduit de moitié en moitié. Un pixel de marge autour.
  static ui.Image mask(double height) {
    final scale = height / 256;
    final columns = (width * scale).ceil() + 2, rows = height.ceil() + 2;
    var factor = columns * 4 <= _maxTexture ? 4 : 2;
    var image = _record(columns * factor, rows * factor, (canvas) {
      canvas
        ..scale(factor.toDouble())
        ..translate(1, 1)
        ..scale(scale)
        ..drawPath(path, Paint()..color = AppColors.textPrimary);
    });
    for (; factor > 1; factor ~/= 2) {
      final large = image;
      final columnsNow = large.width ~/ 2, rowsNow = large.height ~/ 2;
      image = _record(
          columnsNow,
          rowsNow,
          (canvas) => canvas.drawImageRect(
              large,
              Offset.zero &
                  Size(large.width.toDouble(), large.height.toDouble()),
              Offset.zero & Size(columnsNow.toDouble(), rowsNow.toDouble()),
              // Moitié exacte : la moyenne de quatre pixels.
              Paint()..filterQuality = FilterQuality.low));
      large.dispose();
    }
    return image;
  }

  static const _maxTexture = 8192;

  static ui.Image _record(int width, int height, void Function(Canvas) draw) {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    return image;
  }

  static const glowScale = 4.0;
  static const glowWide = 46.0;
  static const glowTight = 14.0;

  /// Le bord taillé des lettres, lu en relief par le shader.
  static const bevel = 4.2;
  static const bevelScale = 1.0;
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

typedef IntroText = ({TextPainter title, TextPainter? date});

/// Ce que la scène garde d'une image à l'autre : couleurs, textes, lueurs,
/// et la mémoire du maillage.
class UpdateIntroScene {
  UpdateIntroScene(
      {required this.films,
      required this.timeline,
      required this.titles,
      this.filmTitles = const [],
      this.openColours = const [],
      Color? tint}) {
    final known = [
      for (final film in films)
        if (film?.color case final color?) color
    ];
    coloured = known.isNotEmpty;
    colorFrom(tint);
    for (var i = 0; i < films.length; i++) {
      final color = films[i]?.color ??
          (known.isEmpty ? glow : known[(i * 31) % known.length]);
      base.add(lineLight(color, .58).toARGB32() & 0xFFFFFF);
      hot.add(lineLight(color, .80).toARGB32() & 0xFFFFFF);
    }
    final count = films.length;
    // Une ligne : trois sommets par palier ; deux fois pour les plus larges
    // (leur halo), plus les éclats qui la remontent.
    final sections = math.max(
        64, count * (AppUpdateIntro.curveSteps + 1) * 3 ~/ 2 + count * 4);
    _positions = Float32List(sections * 6);
    _colors = Int32List(sections * 3);
    _indices = Uint16List(sections * 12);
  }

  /// Un film par ligne ; null pour une ligne neutre.
  final List<IntroFilm?> films;
  final UpdateIntroTimeline timeline;

  /// Titre et date des premières lignes.
  final List<IntroText> titles;

  /// Ceux des films ouverts, dans l'ordre des images. Celui de la première
  /// ligne n'y est pas répété.
  final List<IntroText> filmTitles;

  /// La couleur des images ouvertes, dans l'ordre ; null en noir et blanc.
  final List<Color?> openColours;

  /// La lueur du faisceau et des lettres : blanche, à peine teintée par le
  /// film de l'accueil.
  late Color glow;

  /// La couleur du film de l'accueil, franche : le fond brillant des lettres.
  late Color rich;

  /// Prend la teinte du bandeau, qui peut arriver une fois l'intro partie.
  void colorFrom(Color? tint) {
    final light = tint == null ? null : HSLColor.fromColor(tint);
    glow = light == null || light.saturation < .07
        ? AppColors.textPrimary
        : HSLColor.fromAHSL(1, light.hue, .62, .74).toColor();
    rich = light == null || light.saturation < .07
        ? Color.lerp(AppColors.textPrimary, AppColors.scrim, .3)!
        : HSLColor.fromAHSL(1, light.hue, .7, .62).toColor();
  }

  final base = <int>[], hot = <int>[];

  late final Float32List _positions;
  late final Int32List _colors;
  late final Uint16List _indices;
  int _vertices = 0, _triangles = 0;

  ui.Image? _tight, _wide, _bevel, _films;
  double _glowHeight = 0;

  ({ui.Image tight, ui.Image wide, ui.Image bevel}) wordGlow(double height) {
    if (_glowHeight != height) {
      _tight?.dispose();
      _wide?.dispose();
      _bevel?.dispose();
      _tight = _wide = _bevel = null;
      _glowHeight = height;
    }
    return (
      tight: _tight ??= UpdateWord.glow(height, sigma: UpdateWord.glowTight),
      wide: _wide ??= UpdateWord.glow(height, sigma: UpdateWord.glowWide),
      bevel: _bevel ??= UpdateWord.glow(height,
          sigma: UpdateWord.bevel, reduced: UpdateWord.bevelScale),
    );
  }

  /// Secondes passées sur le mot, tant que l'accueil n'est pas prêt : la
  /// lumière continue de tourner.
  final waited = ValueNotifier<double>(0);

  /// La carte ne suit pas : le dessin simple, sans shader.
  bool plain = false;
  late final ui.FragmentShader? light =
      UpdateIntroShaders.light?.fragmentShader();
  late final ui.FragmentShader? word =
      UpdateIntroShaders.word?.fragmentShader();

  /// Des films ont une couleur : le faisceau et les lettres les prennent.
  late final bool coloured;

  /// La dernière ligne et la lumière des lettres : la couleur du dernier film
  /// ouvert, et quelques reflets des autres. En une bande.
  ui.Image get filmColours => _films ??= _strip();

  /// Les teintes de cette bande : celle qui mène, puis ses reflets.
  @visibleForTesting
  List<double> get endHues {
    List<double> of(Iterable<Color?> colours) => [
          for (final colour in colours)
            if (colour case final color?)
              if (HSLColor.fromColor(color) case final hsl
                  when hsl.saturation > .16 &&
                      hsl.lightness > .06 &&
                      hsl.lightness < .94)
                hsl.hue
        ];
    // L'image qu'on vient de voir ; à défaut, son affiche.
    var hues = of(openColours.reversed);
    if (hues.isEmpty) {
      hues =
          of([for (final w in timeline.windows.reversed) films[w.line]?.color]);
    }
    if (hues.isEmpty) hues = of(films.take(24).map((film) => film?.color));
    if (hues.isEmpty) return const [];
    double away(double hue) {
      final d = (hue - hues.first).abs();
      return math.min(d, 360 - d);
    }

    // Les plus proches seulement : jamais tout l'arc-en-ciel.
    final others = hues.skip(1).where((hue) => away(hue) <= 60).toList()
      ..sort((a, b) => away(a).compareTo(away(b)));
    return [hues.first, ...others.take(2)];
  }

  ui.Image _strip() {
    const width = 128, height = 4;
    final hues = endHues;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final bounds = Offset.zero & Size(width.toDouble(), height.toDouble());
    if (hues.isEmpty) {
      canvas.drawRect(bounds, Paint()..color = rich);
    } else {
      Color light(double hue, [double lightness = .62]) =>
          HSLColor.fromAHSL(1, hue, .62, lightness).toColor();
      final lead = hues.first;
      canvas.drawRect(
          bounds,
          Paint()
            ..shader =
                ui.Gradient.linear(Offset.zero, Offset(bounds.width, 0), [
              light(lead),
              light(lead, .68),
              light(hues.length > 1 ? hues[1] : lead),
              light(lead),
              light(lead, .56),
              light(hues.length > 2 ? hues[2] : lead),
              light(lead),
            ], const [
              0,
              .24,
              .36,
              .48,
              .72,
              .84,
              1
            ]));
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    return image;
  }

  ui.Image? _mask;
  double _maskHeight = 0;

  /// Pixels de l'écran par unité de la scène.
  double resolution = 1;

  /// Le mot haut de [height], aux pixels près de l'écran.
  ui.Image wordMask(double height) {
    final pixels = height * resolution;
    if (_maskHeight != pixels) {
      _mask?.dispose();
      _mask = null;
      _maskHeight = pixels;
    }
    return _mask ??= UpdateWord.mask(pixels);
  }

  void dispose() {
    _mask?.dispose();
    _tight?.dispose();
    _wide?.dispose();
    _bevel?.dispose();
    _films?.dispose();
    waited.dispose();
    light?.dispose();
    word?.dispose();
    for (final text in [...titles, ...filmTitles]) {
      text.title.dispose();
      text.date?.dispose();
    }
  }
}

/// La scène entière, du noir jusqu'à l'accueil ouvert.
/// [time] : secondes depuis la première ligne.
class UpdateIntroPainter extends CustomPainter {
  UpdateIntroPainter(
      {required this.scene,
      required this.images,
      required this.time,
      this.pixelRatio = 1})
      : super(repaint: Listenable.merge([time, scene.waited]));

  final UpdateIntroScene scene;
  final List<IntroImage> images;
  final ValueListenable<double> time;
  final double pixelRatio;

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
    scene.resolution = scale * pixelRatio;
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
      final e = unit(t, line.gather + .15, line.gathered);
      final y = _meeting(e);
      _air(canvas, t, width, axis);
      _spill(canvas, t, width, axis);
      _lines(canvas, t, width, axis, 1.2 / scale);
      _windows(canvas, t, width, axis);
      _titles(canvas, t, width, axis);
      if (e > 0) {
        final w = ui.lerpDouble(3, AppUpdateIntro.beamWidth, e)!;
        if (_lit) {
          _light(canvas, width, axis,
              beam: w,
              power: e,
              air: .3 * e,
              tip: y,
              burst: smooth(unit(e, 0, .3)));
        } else {
          _plainBeam(canvas, axis, w, y);
          _meetingGlow(canvas, axis + _lean * (y - _h / 2), y);
        }
      }
    } else if (t < line.impact) {
      // Le mot se prépare dans le silence, pas à l'impact.
      final height = _wordHeight(width, axis);
      if (height > 0) {
        scene
          ..wordMask(height)
          ..wordGlow(height);
      }
      final thin = settle(unit(t, line.gathered, line.gathered + .22));
      final beam = ui.lerpDouble(
          AppUpdateIntro.beamWidth, AppUpdateIntro.beamWidthThin, thin)!;
      if (_lit) {
        _light(canvas, width, axis,
            beam: beam,
            power: ui.lerpDouble(1, .6, thin)!,
            air: ui.lerpDouble(.3, .05, thin)!);
      } else {
        _beam(canvas, axis, beam, ui.lerpDouble(1, .55, thin)!);
      }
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

  bool get _lit => !scene.plain && scene.light != null;

  /// Le faisceau en [x], ses couleurs et la brume qu'il éclaire.
  void _light(Canvas canvas, double width, double x,
      {required double beam,
      double power = 0,
      double air = 0,
      double tip = _h * 3,
      double burst = 0}) {
    if (power <= 0 && air <= 0 && burst <= 0) return;
    final glow = scene.glow;
    var i = 0;
    final shader = scene.light!;
    for (final value in [
      x, _h / 2, _lean, math.max(1.2, beam * .62), power, air, tip, burst, //
      time.value + scene.waited.value,
      scene.coloured ? 1.0 : 0.0, glow.r, glow.g, glow.b,
    ]) {
      shader.setFloat(i++, value);
    }
    shader.setImageSampler(0, scene.filmColours,
        filterQuality: FilterQuality.low);
    canvas.drawRect(
        Rect.fromLTWH(0, 0, width, _h),
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = shader);
  }

  /// La brume que la première ligne éclaire, puis presque rien.
  void _air(Canvas canvas, double t, double width, double axis) {
    if (!_lit) return;
    final line = scene.timeline;
    final air = AppUpdateIntro.airFirst *
        smooth(unit(t, 0, 1.1)) *
        ui.lerpDouble(1, .4, smooth(unit(t, 3, 5)))! *
        (1 - unit(t, line.gather, line.gather + .8));
    _light(canvas, width, axis, beam: 3, air: air);
  }

  /// Hauteur du point où les lignes se rejoignent : il descend l'écran.
  static double _meeting(double e) => -420 + 2100 * e * e * (2.2 - 1.2 * e);

  void _lines(Canvas canvas, double t, double width, double axis, double soft) {
    final line = scene.timeline;
    // Finie quand le point de rencontre entre par le haut : avant, les lignes
    // y arriveraient encore écartées.
    final bend = smooth(unit(t, line.gather, line.gather + .78));
    final meet = _meeting(unit(t, line.gather + .15, line.gathered));
    final stretch = width / AppUpdateIntro.referenceWidth;
    final drift = 58 - 57.6 * t;
    final dim = line.crowd
        ? ui.lerpDouble(1, AppUpdateIntro.crowdDim,
            smooth(unit(t, AppUpdateIntro.crowdFrom + 1.3, line.gather)))!
        : 1.0;
    // La caméra avance : les proches s'écartent plus vite que les lointaines.
    final push = line.crowd
        ? AppUpdateIntro.cameraPush *
            smooth(unit(t, line.rush, line.gather + .4))
        : 0.0;
    final lights = _spills(t, width, axis);
    scene._vertices = scene._triangles = 0;
    final top = bend > 0 ? math.max(-100.0, meet) : -100.0;
    const bottom = _h + 60;

    for (var i = 0; i < line.lines.length; i++) {
      final l = line.lines[i];
      final p = t - l.start;
      if (p < 0) continue;
      final rise = settle((p / (i == 0 ? .8 : .5)).clamp(0.0, 1.0));
      final flash = math.exp(-p * 3.2);
      final offset = (l.offset + (l.depth - 1) * drift) *
          stretch *
          (1 + push * (l.near ? 1 : l.depth * l.depth));
      // Trop près pour être nette : large et légère.
      final blur = smooth(unit(l.depth, 1.25, 1.85));

      double xAt(double y) {
        var o = offset;
        if (bend > 0) {
          final u = (y - meet) / 950;
          final spread = u <= 0 ? 0.0 : u * u / (u * u + .16) * 1.16;
          o *= 1 + (spread - 1) * bend;
        }
        return axis + o * (.8 + .4 * y / _h) + _lean * (y - _h / 2);
      }

      // Serrées, elles s'ajoutent : chacune baisse, et leurs couleurs restent.
      double keep(double y) {
        if (bend <= 0) return 1;
        final u = (y - meet) / 950;
        final spread = u <= 0 ? 0.0 : u * u / (u * u + .16) * 1.16;
        // Éteintes à leur pointe même, où le faisceau les reprend.
        return (1 - bend * (1 - math.min(1, .12 + spread * 1.5))) *
            (1 - bend * (1 - smooth(unit(u, 0, .09))));
      }

      final from = bottom, to = math.max(top, bottom - (bottom + 100) * rise);
      if (to >= from) continue;
      // Un film ouvert à côté l'éclaire.
      var near = 0.0;
      for (final light in lights) {
        final away = (axis + offset - light.x).abs() - light.half;
        near = math.max(near, light.power * math.exp(-math.max(0, away) / 110));
      }
      final opacity = (l.opacity *
              (l.near ? 1 : dim) *
              (1 + flash + near * .9) *
              (1 - .62 * blur))
          .clamp(0.0, 1.0);
      final color =
          _mix(scene.base[i], scene.hot[i], math.min(1, flash + near * .45));
      final half = l.width * (1 + flash * 1.4) / 2 +
          soft +
          blur * AppUpdateIntro.nearBlur;
      final steps = bend > 0 ? AppUpdateIntro.curveSteps : 1;
      _strip(xAt, from, to, steps, half, color, opacity, keep: keep);
      if (l.width > 3) {
        _strip(xAt, from, to, steps, half * 2.6, color, opacity * .2,
            keep: keep);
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
              opacity * .8 * keep(y - length),
              fade: true);
        }
      }
    }
    _flush(canvas);
  }

  /// Dessine le maillage en lumière ajoutée.
  void _flush(Canvas canvas) {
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
      {bool fade = false, double Function(double)? keep}) {
    final positions = scene._positions,
        colors = scene._colors,
        indices = scene._indices;
    if (scene._vertices + (steps + 1) * 3 > 65535 ||
        (scene._vertices + (steps + 1) * 3) * 2 > positions.length ||
        (scene._triangles + steps * 4) * 3 > indices.length) {
      return;
    }
    var previous = xAt(y0);
    // Les paliers se resserrent vers la fin, où les lignes se rejoignent :
    // réguliers, leur pointe finissait coupée à plat.
    double yAt(double k) {
      final left = 1 - k / steps;
      return y1 - (y1 - y0) * (steps == 1 ? left : left * left);
    }

    var previousY = y0;
    for (var k = 0; k <= steps; k++) {
      final y = yAt(k.toDouble());
      final x = k == 0 ? previous : xAt(y);
      // Couchée, la ligne garde son épaisseur.
      final slope = k == 0
          ? (xAt(yAt(1)) - x) / (yAt(1) - y)
          : (x - previous) / (y - previousY);
      previousY = y;
      previous = x;
      final full = (opacity * (keep?.call(y) ?? 1) * 255).round() << 24 | rgb;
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

  /// Où en est un film ouvert : son centre à mi-hauteur, sa demi-largeur.
  /// Null s'il n'est pas à l'écran.
  ({double x, double half, double open, double p, double slide})? _opened(
      int i, double t, double width, double axis) {
    final w = scene.timeline.windows[i];
    final p = (t - w.start) / w.length;
    if (p <= 0 || p >= 1) return null;
    final first = w.line == 0;
    final open = settle(unit(p, 0, first ? .3 : .34)) *
        (1 - smooth(unit(p, first ? .8 : .68, 1)));
    if (open <= .002) return null;
    final line = scene.timeline;
    final stretch = width / AppUpdateIntro.referenceWidth;
    final bend = smooth(unit(t, line.gather, line.gather + .8));
    final slide = first ? 0.0 : -46 * (p - .5) * unit(p, 0, .3);
    return (
      x: axis + w.offset * stretch * (1 - bend * .3) + slide,
      half: w.width * math.max(.72, math.min(1, stretch)) * open / 2,
      open: open,
      p: p,
      slide: slide,
    );
  }

  /// L'abscisse, à la hauteur [y], de ce qui est en [x] à mi-hauteur : la
  /// perspective des lignes.
  static double _project(double x, double axis, double y) =>
      axis + (x - axis) * (.8 + .4 * y / _h) + _lean * (y - _h / 2);

  Color _filmLight(int i) {
    final film = scene.timeline.windows[i].line;
    return Color(0xFF000000 | scene.base[film]);
  }

  List<({double x, double half, double power})> _spills(
          double t, double width, double axis) =>
      [
        for (var i = 0; i < scene.timeline.windows.length; i++)
          if (_opened(i, t, width, axis) case final o?)
            (x: o.x, half: o.half, power: o.open)
      ];

  /// La lumière d'un film ouvert, de chaque côté de lui.
  void _spill(Canvas canvas, double t, double width, double axis) {
    for (var i = 0; i < scene.timeline.windows.length; i++) {
      final o = _opened(i, t, width, axis);
      if (o == null) continue;
      final color = _filmLight(i);
      for (final side in const [-1, 1]) {
        final edge = o.x + o.half * side;
        const steps = 6;
        final positions = <Offset>[], colors = <Color>[];
        final indices = <int>[];
        for (var k = 0; k <= steps; k++) {
          final x = edge + side * AppUpdateIntro.spillReach * k / steps;
          final fall = math.pow(1 - k / steps, 2.4).toDouble();
          for (final y in const [-20.0, _h + 20]) {
            positions.add(Offset(_project(x, axis, y), y));
            colors.add(
                color.withValues(alpha: AppUpdateIntro.spill * o.open * fall));
          }
          if (k == 0) continue;
          final v = k * 2;
          indices.addAll([v - 2, v - 1, v, v - 1, v + 1, v]);
        }
        final vertices = ui.Vertices(ui.VertexMode.triangles, positions,
            colors: colors, indices: indices);
        canvas.drawVertices(
            vertices, BlendMode.dst, Paint()..blendMode = BlendMode.plus);
        vertices.dispose();
      }
    }
  }

  /// Les films qui s'ouvrent sur leur ligne, puis se referment.
  void _windows(Canvas canvas, double t, double width, double axis) {
    final line = scene.timeline;
    for (var i = 0; i < line.windows.length && i < images.length; i++) {
      final o = _opened(i, t, width, axis);
      if (o == null) continue;
      final w = line.windows[i];
      final full = o.half / o.open;
      double at(double x, double y) => _project(x, axis, y);
      final a = o.x - o.half, b = o.x + o.half;
      final shape = Path()
        ..moveTo(at(a, 0), 0)
        ..lineTo(at(b, 0), 0)
        ..lineTo(at(b, _h), _h)
        ..lineTo(at(a, _h), _h)
        ..close();
      final IntroImage(:image, :focus) = images[i];
      // L'image couvre toujours toute l'ouverture, d'un coin à l'autre.
      final from = math.min(at(o.x - full, 0), at(o.x - full, _h));
      final to = math.max(at(o.x + full, 0), at(o.x + full, _h));
      final height = math.max(
          _h * (1.10 - .06 * o.p), (to - from) * image.height / image.width);
      final imageWidth = height * image.width / image.height;
      final x = (o.x - imageWidth * focus - o.slide * .6)
          .clamp(to - imageWidth, math.max(from, to - imageWidth));
      canvas.save();
      canvas.clipPath(shape);
      canvas.drawImageRect(
          image,
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
          Rect.fromLTWH(x.toDouble(), (_h - height) / 2, imageWidth, height),
          Paint()..filterQuality = FilterQuality.medium);
      canvas.drawPaint(Paint()
        ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, _h), [
          AppColors.scrim.withValues(alpha: .5),
          AppColors.scrim.withValues(alpha: 0),
          AppColors.scrim.withValues(alpha: 0),
          AppColors.scrim.withValues(alpha: .85),
        ], const [
          0,
          .22,
          .62,
          1
        ]));
      // Le film sort de la lumière : d'abord un éclat, puis l'image.
      final flare = math.pow(1 - unit(o.p, 0, .3), 2).toDouble();
      if (flare > 0) {
        canvas.drawPaint(Paint()
          ..blendMode = BlendMode.plus
          ..color = Color.lerp(_filmLight(i), AppColors.textPrimary, .35)!
              .withValues(alpha: .6 * flare));
      }
      if (i < scene.filmTitles.length && w.line != 0) {
        final (:title, :date) = scene.filmTitles[i];
        final shown = unit(o.p, .2, .34) * (1 - unit(o.p, .66, .78));
        final bottom = _h - AppUpdateIntro.filmTitleBottom;
        final top = bottom - title.height - (date?.height ?? 0) - 4;
        _text(canvas, (title: title, date: date),
            Offset(at(a, bottom) + AppUpdateIntro.filmTitleInset, top), shown);
      }
      canvas.restore();
      final edge = (o.open * 3).clamp(0.0, 1.0);
      final light = Color.lerp(AppColors.textPrimary, _filmLight(i), .25)!;
      scene._vertices = scene._triangles = 0;
      final rgb = light.toARGB32() & 0xFFFFFF;
      for (final side in [a, b]) {
        double xAt(double y) => at(side, y);
        _strip(xAt, _h + 20, -20, 1, 13, rgb, .2 * edge);
        _strip(xAt, _h + 20, -20, 1, 2.3, rgb, .95 * edge);
      }
      _flush(canvas);
    }
  }

  void _text(Canvas canvas, IntroText text, Offset at, double opacity) {
    if (opacity <= 0) return;
    final (:title, :date) = text;
    if (opacity < 1) {
      canvas.saveLayer(
          Rect.fromLTWH(
              at.dx - 2,
              at.dy,
              math.max(title.width, date?.width ?? 0) + 6,
              title.height + (date?.height ?? 0) + 8),
          Paint()..color = AppColors.scrim.withValues(alpha: opacity));
    }
    title.paint(canvas, at);
    date?.paint(canvas, at + Offset(0, title.height + 4));
    if (opacity < 1) canvas.restore();
  }

  void _titles(Canvas canvas, double t, double width, double axis) {
    final line = scene.timeline;
    final stretch = width / AppUpdateIntro.referenceWidth;
    for (var i = 0; i < scene.titles.length && i < line.lines.length; i++) {
      final l = line.lines[i];
      final p = t - l.start;
      final opens = i == 0 && line.firstOpens && images.isNotEmpty;
      // Il s'en va quand son film commence à se refermer.
      final away = opens
          ? line.windows.first.start + line.windows.first.length * .74
          : line.brief
              ? 1.3
              : 2.35;
      final opacity = i == 0
          ? unit(p, .5, .9) * (1 - unit(p, away, away + .25))
          : unit(p, .2, .45) * (1 - unit(p, 1.15, 1.35));
      if (opacity <= 0) continue;
      final y = AppUpdateIntro.titleHeights[i];
      // Le premier titre s'écarte avec son film.
      final edge = opens ? _opened(0, t, width, axis)?.half ?? 0 : 0.0;
      final x = _project(axis + l.offset * stretch + edge, axis, y) +
          (i == 0 ? AppUpdateIntro.firstTitleGap : AppUpdateIntro.titleGap);
      final text = scene.titles[i];
      final top = y - text.title.height * .8;
      // Les lignes s'effacent derrière le texte.
      final bounds = Rect.fromLTWH(
          x,
          top,
          math.max(text.title.width, text.date?.width ?? 0),
          text.title.height + (text.date?.height ?? 0) + 4);
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              bounds.inflate(4), Radius.circular(bounds.height / 3)),
          Paint()
            ..color = AppColors.scrim.withValues(alpha: .82 * opacity)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
      _text(canvas, text, Offset(x, top), opacity);
    }
  }

  /// Le faisceau : un cœur blanc, une lueur qui s'éteint toute seule.
  void _beam(Canvas canvas, double x, double width, double opacity,
      {double bottom = _h + 20}) {
    if (opacity <= 0 || bottom <= -20) return;
    canvas.save();
    canvas.transform(_slant);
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

  /// Le même sans shader, éteint en douceur à sa pointe [tip].
  void _plainBeam(Canvas canvas, double x, double width, double tip) {
    double xAt(double y) => x + _lean * (y - _h / 2);
    double keep(double y) => 1 - smooth(unit(y, tip - 60, tip + 110));
    final bottom = math.min(_h + 20, tip + 110);
    if (bottom <= -20) return;
    int rgb(Color color) => color.toARGB32() & 0xFFFFFF;
    scene._vertices = scene._triangles = 0;
    for (final (reach, color, alpha) in [
      (6.0, scene.glow, .22),
      (2.4, Color.lerp(scene.glow, AppColors.textPrimary, .45)!, .4),
      (1.1, AppColors.textPrimary, .95),
    ]) {
      _strip(xAt, -20, bottom, 10, width * reach, rgb(color), alpha,
          keep: keep);
    }
    _flush(canvas);
  }

  static final _stops = [for (var i = 0; i <= 12; i++) i / 12];
  static final _falloff = [
    for (var i = 0; i <= 12; i++)
      math.pow(math.cos((i / 6 - 1) * math.pi) * .5 + .5, 1.6).toDouble()
  ];

  /// Une arête penchée comme le faisceau, éteinte sur ses bords : lisse, ce
  /// qu'un trait n'est pas sous Linux.
  void _ray(Canvas canvas, double x, double half, Color color) {
    if (color.a <= 0) return;
    canvas.save();
    canvas.transform(_slant);
    canvas.drawRect(
        Rect.fromLTRB(x - half, -20, x + half, _h + 20),
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.linear(
              Offset(x - half, 0),
              Offset(x + half, 0),
              [color.withValues(alpha: 0), color, color.withValues(alpha: 0)],
              const [0, .5, 1]));
    canvas.restore();
  }

  static final _slant = (Matrix4.identity()
        ..setEntry(0, 1, _lean)
        ..setEntry(0, 3, -_lean * _h / 2))
      .storage;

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
        _ray(
            canvas,
            x,
            2,
            Color(0xFF000000 | rgb)
                .withValues(alpha: .7 * flash * (.4 + (i * 37) % 10 / 16)));
      }
    }
    final from = axis + AppUpdateIntro.wordFromAxis;
    final height = _wordHeight(width, axis);
    if (open < 1 && height > 0) {
      canvas.save();
      if (open > 0) canvas.clipPath(_side(right, width * 2));
      paintWord(canvas, scene, Offset(from, _h / 2), height,
          lit: unit(since, .02, scene.timeline.brief ? .7 : .95),
          flash: flash,
          time: time.value + scene.waited.value,
          shine: scene.timeline.brief
              ? unit(since, AppUpdateIntro.briefShineFrom,
                  AppUpdateIntro.briefShineFrom + AppUpdateIntro.briefShineTime)
              : unit(since, AppUpdateIntro.shineFrom,
                  AppUpdateIntro.shineFrom + AppUpdateIntro.shineTime));
      canvas.restore();
    }
    final beam = ui.lerpDouble(15, AppUpdateIntro.beamWidthImpact, flash)! *
        (since / .05).clamp(0.0, 1.0);
    final fade = open <= 0
        ? 1.0
        : 1 - unit(time.value, scene.timeline.end - .3, scene.timeline.end);
    if (_lit) {
      final air = AppUpdateIntro.airImpact * (.55 + .9 * flash);
      if (open <= 0) {
        _light(canvas, width, axis,
            beam: beam, power: .86 + .14 * flash, air: air);
      } else {
        // La brume reste sur le noir : l'accueil s'ouvre net.
        final dark = air * (1 - open) * fade;
        canvas.save();
        canvas.clipPath(_side(-width, left));
        _light(canvas, width, left, beam: beam * .8, air: dark);
        canvas.restore();
        canvas.save();
        canvas.clipPath(_side(right, width * 2));
        _light(canvas, width, right, beam: beam * .8, air: dark);
        canvas.restore();
        for (final x in [left, right]) {
          _light(canvas, width, x, beam: beam * .8, power: fade);
        }
      }
    } else if (open <= 0) {
      _beam(canvas, axis, beam, .86 + .14 * flash);
    } else {
      _beam(canvas, left, beam * .8, fade);
      _beam(canvas, right, beam * .8, fade);
    }
  }

  static double _wordHeight(double width, double axis) => math.min(
      AppUpdateIntro.wordHeight,
      (width - axis - AppUpdateIntro.wordFromAxis - AppUpdateIntro.wordMargin) *
          256 /
          UpdateWord.width);

  /// « KINOS », son bord gauche au milieu en [at], éclairé depuis la
  /// gauche jusqu'à [lit] (0 à 1). Les lettres sont polies, dans la couleur du
  /// film de l'accueil ; un reflet, penché comme le faisceau, les traverse
  /// ([shine], 0 à 1).
  static void paintWord(
      Canvas canvas, UpdateIntroScene scene, Offset at, double height,
      {required double lit,
      double flash = 0,
      double shine = 0,
      double time = 0}) {
    if (lit <= 0) return;
    final length = UpdateWord.width * height / 256;
    if (!scene.plain && scene.word != null) {
      _glassWord(canvas, scene, at, height, length,
          lit: lit, flash: flash, shine: shine, time: time);
      return;
    }
    // La lumière avance : pleine derrière elle, éteinte devant.
    final front = lit * 1.45, back = front - .45;
    double shade(double x) => 1 - unit(x, back, front);
    const stops = [0.0, .125, .25, .375, .5, .625, .75, .875, 1.0];
    final mask = scene.wordMask(height);
    final pixel = 1 / scene.resolution;
    // Calé sur les pixels de l'écran : un pixel de l'image, un des siens.
    final left = (at.dx / pixel).roundToDouble() * pixel;
    final top = ((at.dy - height / 2) / pixel).roundToDouble() * pixel;
    final box = Rect.fromLTWH(
        left - pixel, top - pixel, mask.width * pixel, mask.height * pixel);
    // La lueur se ravive au passage du reflet.
    final glint = math.sin(shine * math.pi);
    final (:tight, :wide, bevel: _) = scene.wordGlow(height);
    // Un seul calque : la lueur non plus ne devance pas la lumière.
    const around = UpdateWord.glowWide * 3;
    canvas.saveLayer(
        Rect.fromLTWH(at.dx - around, at.dy - height / 2 - around,
            length + around * 2, height + around * 2),
        Paint());
    for (final (image, sigma, alpha) in [
      (tight, UpdateWord.glowTight, .34 + .25 * flash + .14 * glint),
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
    canvas.saveLayer(box, Paint());
    canvas.drawImageRect(
        mask,
        Offset.zero & Size(mask.width.toDouble(), mask.height.toDouble()),
        box,
        Paint()..filterQuality = FilterQuality.low);
    canvas.drawRect(
        box,
        Paint()
          ..blendMode = BlendMode.srcIn
          ..shader =
              ui.Gradient.linear(Offset(0, top), Offset(0, top + height), [
            AppColors.textPrimary,
            Color.lerp(AppColors.textPrimary, scene.glow, .45)!,
            scene.glow,
            scene.rich,
          ], const [
            .2,
            .5,
            .7,
            .95
          ]));
    if (shine > 0 && shine < 1) {
      final reach = height * AppUpdateIntro.shineWidth;
      final middle = left - reach + (length + reach * 2) * smooth(shine);
      final from = Offset(middle - reach, top + height / 2);
      const across = 1 + _lean * _lean;
      canvas.drawRect(
          box,
          Paint()
            ..blendMode = BlendMode.srcATop
            ..shader = ui.Gradient.linear(
                from,
                from + Offset(reach * 2 / across, -_lean * reach * 2 / across),
                [
                  AppColors.textPrimary.withValues(alpha: 0),
                  AppColors.textPrimary,
                  AppColors.textPrimary.withValues(alpha: 0),
                ],
                const [
                  .3,
                  .5,
                  .7
                ]));
    }
    canvas.restore();
    if (lit < 1) {
      canvas.drawRect(
          box.inflate(around),
          Paint()
            ..blendMode = BlendMode.dstIn
            ..shader = ui.Gradient.linear(
                Offset(left, 0),
                Offset(left + length, 0),
                [
                  for (final x in stops)
                    AppColors.textPrimary.withValues(alpha: shade(x))
                ],
                stops));
    }
    canvas.restore();
  }

  static const _rays = .6;

  /// Les lettres en verre (`intro_word.frag`).
  static void _glassWord(Canvas canvas, UpdateIntroScene scene, Offset at,
      double height, double length,
      {required double lit,
      required double flash,
      required double shine,
      required double time}) {
    final (tight: _, :wide, :bevel) = scene.wordGlow(height);
    final mask = scene.wordMask(height);
    final pixel = 1 / scene.resolution;
    // Calé sur les pixels de l'écran : un pixel de l'image, un des siens.
    final left = (at.dx / pixel).roundToDouble() * pixel;
    final top = ((at.dy - height / 2) / pixel).roundToDouble() * pixel;
    Rect around(ui.Image image, double sigma, double reduced) => Rect.fromLTWH(
        left - sigma * 3,
        top - sigma * 3,
        image.width * reduced,
        image.height * reduced);
    final area = around(wide, UpdateWord.glowWide, UpdateWord.glowScale);
    final cut = around(bevel, UpdateWord.bevel, UpdateWord.bevelScale);
    final shader = scene.word!;
    final glow = scene.glow;
    var i = 0;
    for (final value in [
      left - pixel, top - pixel, mask.width * pixel, mask.height * pixel, //
      cut.left, cut.top, cut.width, cut.height,
      area.left, area.top, area.width, area.height,
      left, length, top, height, lit, flash,
      left + (length + height * 2) * smooth(shine) - height,
      math.sin(shine * math.pi), _lean, time, scene.coloured ? 1.0 : 0.0,
      glow.r, glow.g, glow.b,
    ]) {
      shader.setFloat(i++, value);
    }
    for (final (k, image) in [mask, bevel, wide, scene.filmColours].indexed) {
      shader.setImageSampler(k, image, filterQuality: FilterQuality.low);
    }
    // Les rayons dépassent la lueur : à droite, en haut et en bas.
    canvas.drawRect(
        Rect.fromLTRB(area.left, area.top - height * _rays,
            area.right + height * 1.6, area.bottom + height * _rays),
        Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(UpdateIntroPainter old) =>
      old.scene != scene ||
      old.images != images ||
      old.time != time ||
      old.pixelRatio != pixelRatio;
}
