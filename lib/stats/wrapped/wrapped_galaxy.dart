import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';

import 'wrapped_motion.dart';

/// La galerie de verre de l'intro Galaxie, en décor de diapo : des lames
/// dont les arêtes s'allument dans la teinte des films, une brume autour du
/// point de fuite, un lent travelling vers le fond, le grain par-dessus.
///
/// Tout se calcule depuis les secondes de la diapo : la même seconde donne
/// la même image, à l'écran comme à l'export.
class GalaxyBackdrop extends StatelessWidget {
  const GalaxyBackdrop(
      {required this.tints,
      this.focus = const Offset(.5, .47),
      this.veil,
      this.lit = false,
      this.corridor = .3,
      this.blades = AppWrapped.galaxyBlades,
      this.seed = 5,
      super.key});

  /// Les teintes des films (la première domine : 60-30-10 sur trois).
  final List<Color> tints;

  /// Le point de fuite, en fraction de la diapo.
  final Offset focus;

  /// Le voile sombre sous le texte : centre (fraction de la diapo) et
  /// rayon (fraction de la largeur).
  final ({Offset center, double radius})? veil;

  /// Les arêtes s'allument une à une à l'entrée de la diapo.
  final bool lit;

  /// La demi-largeur du couloir libre au centre (unités de la scène).
  final double corridor;
  final int blades;
  final int seed;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        CustomPaint(
          painter: GalaxyPainter(
            tints: tints,
            seconds: WrappedClock.seconds(context),
            motion: WrappedClock.motionOf(context),
            focus: focus,
            veil: veil,
            lit: lit,
            corridor: corridor,
            blades: blades,
            seed: seed,
          ),
        ),
        const WrappedGrain(opacity: AppWrapped.storyGrain),
      ]);
}

class GalaxyPainter extends CustomPainter {
  GalaxyPainter(
      {required this.tints,
      required this.seconds,
      this.motion = true,
      this.focus = const Offset(.5, .47),
      this.veil,
      this.lit = false,
      this.corridor = .3,
      this.blades = AppWrapped.galaxyBlades,
      this.dim = 1,
      this.slabs,
      this.seed = 5});

  final List<Color> tints;
  final double seconds;

  /// La force des arêtes : moins de lumière quand beaucoup de texte se
  /// pose dessus (stories).
  final double dim;

  /// Pour une image figée chargée de contenu (stories) : quelques grandes
  /// lames bien espacées, à plat, au lieu du couloir de fines arêtes, qui
  /// rayaient les affiches.
  final int? slabs;
  final bool motion;
  final Offset focus;
  final ({Offset center, double radius})? veil;
  final bool lit;
  final double corridor;
  final int blades;
  final int seed;

  // Les lames naissent au fond ([_far]) et passent la caméra ([_near]).
  static const _far = 1.65, _near = .24;

  /// Teinte et saturation d'une couleur de film, bridées.
  static (double, double) _hs(Color c) {
    final hsl = HSLColor.fromColor(c);
    return (
      hsl.hue,
      math.min(hsl.saturation, AppWrapped.galaxyMaxSaturation).toDouble()
    );
  }

  static Color _hsla(double h, double s, double l, double a) =>
      HSLColor.fromAHSL(a.clamp(0.0, 1.0), h % 360, s.clamp(0.0, 1.0), l)
          .toColor();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final t = motion ? seconds : 8.0;
    final colors = tints.isEmpty ? const [AppColors.textPrimary] : tints;
    final (hue, sat) = _hs(colors.first);
    final f = Offset(focus.dx * w, focus.dy * h);
    final all = Offset.zero & size;

    canvas.drawRect(all, Paint()..color = AppWrapped.galaxyGround);
    // La brume autour du point de fuite.
    canvas.drawRect(
        all,
        Paint()
          ..shader = ui.Gradient.radial(f, w * .75, [
            _hsla(hue, sat, .38, .7),
            _hsla(hue, sat, .18, .4),
            _hsla(hue, sat, .1, 0),
          ], const [
            0,
            .45,
            1
          ]));
    if (colors.length > 1) {
      final (h2, s2) = _hs(colors[1]);
      final c = Offset(w * .78, h * .3);
      canvas.drawRect(
          all,
          Paint()
            ..shader = ui.Gradient.radial(
                c, w * .5, [_hsla(h2, s2, .3, .28), _hsla(h2, s2, .1, 0)]));
    }

    final scale = w / 1600;
    if (slabs case final n?) {
      _paintSlabs(canvas, size, n, colors, scale);
    }
    // Les lames, du fond vers la caméra.
    final count = slabs == null ? blades : 0;
    final list = [
      for (var i = 0; i < count; i++) _blade(i, t, colors.length),
    ]..sort((a, b) => b.z.compareTo(a.z));
    for (final b in list) {
      final fog = ((_far - b.z) / 1.15).clamp(0.0, 1.0);
      final k = w * .15;
      final x1 = f.dx + (b.x / b.z) * k;
      final x2 = f.dx + ((b.x + b.x.sign * b.w) / b.z) * k;
      if (math.max(x1, x2) < -w * .2 || math.min(x1, x2) > w * 1.2) continue;
      final lean = b.lean * h;
      final (bh, bs) = _hs(colors[b.tint]);
      final edgeHue = bh + b.hueOff;

      // La vitre.
      final pane = Path()
        ..moveTo(x1 + lean, 0)
        ..lineTo(x2 + lean, 0)
        ..lineTo(x2 - lean, h)
        ..lineTo(x1 - lean, h)
        ..close();
      canvas.drawPath(
          pane,
          Paint()
            ..shader = ui.Gradient.linear(Offset(x1, 0), Offset(x2, 0), [
              _hsla(edgeHue, bs, .7, .06 * fog),
              _hsla(edgeHue, bs, .6, .015 * fog),
            ]));

      // Les arêtes : l'intérieure franche, l'extérieure fine.
      final shimmer = .6 + .4 * math.sin(t * .8 + b.phase);
      final entry = lit ? (t * .9 - b.lit * 1.4).clamp(0.0, 1.0) : 1.0;
      final light = (fog * shimmer * entry * dim).clamp(0.0, 1.0);
      if (light <= 0) continue;
      final edgeSat = colors.length > 1 ? .6 : math.min(.6, bs + .15);
      final lightness = colors.length > 1 && b.tint > 0 ? .72 : .84;
      for (final (x, width, alpha) in [
        (x1, 1.6 / b.z, 1.0),
        (x2, .7 / b.z, .45),
      ]) {
        final a = alpha * light;
        final shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [
          _hsla(edgeHue, edgeSat, lightness, 0),
          _hsla(edgeHue, edgeSat, lightness, a),
          _hsla(edgeHue, edgeSat, lightness, a),
          _hsla(edgeHue, edgeSat, lightness, 0),
        ], const [
          0,
          .18,
          .82,
          1
        ]);
        final from = Offset(x + lean, 0), to = Offset(x - lean, h);
        canvas.drawLine(
            from,
            to,
            Paint()
              ..shader = shader
              ..blendMode = BlendMode.plus
              ..strokeWidth = width * scale * 4
              ..color = AppColors.textPrimary.withValues(alpha: .2));
        canvas.drawLine(
            from,
            to,
            Paint()
              ..shader = shader
              ..blendMode = BlendMode.plus
              ..strokeWidth = math.max(1.2, width * scale * 1.3));
      }
    }

    // Le voile sous le texte : la lecture reste sûre, quelle que soit la
    // lumière derrière.
    if (veil case final v?) {
      canvas.save();
      canvas.translate(v.center.dx * w, v.center.dy * h);
      canvas.scale(1, .62);
      final r = v.radius * w;
      canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: w * 3, height: h * 4),
          Paint()
            ..shader = ui.Gradient.radial(Offset.zero, r, [
              AppColors.scrim.withValues(alpha: AppWrapped.galaxyVeil),
              AppColors.scrim.withValues(alpha: AppWrapped.galaxyVeil * .6),
              AppColors.scrim.withValues(alpha: 0),
            ], const [
              0,
              .55,
              1
            ]));
      canvas.restore();
    }

    // La vignette.
    canvas.drawRect(
        all,
        Paint()
          ..shader = ui.Gradient.radial(
              size.center(Offset.zero), size.longestSide * .75, [
            AppColors.scrim.withValues(alpha: 0),
            AppColors.scrim.withValues(alpha: .55),
          ], [
            size.shortestSide * .35 / (size.longestSide * .75),
            1
          ]));
  }

  /// Les grandes lames des stories : réparties sur la largeur avec un
  /// écart régulier, chacune une vitre large, son arête avant franche et
  /// l'arrière fine, plus ou moins proche (lumière et largeur).
  void _paintSlabs(
      Canvas canvas, Size size, int n, List<Color> colors, double scale) {
    final w = size.width, h = size.height;
    final r = math.Random(seed);
    for (var i = 0; i < n; i++) {
      final near = .55 + r.nextDouble() * .45;
      final width = w * (.18 + .1 * near);
      final center = w * ((i + .5) / n + (r.nextDouble() - .5) * .35 / n);
      final lean = (r.nextDouble() - .5) * .05 * h;
      final x1 = center - width / 2, x2 = center + width / 2;
      final tint = colors.length < 2 ? 0 : i % colors.length;
      final (bh, bs) = _hs(colors[tint]);
      final hue = bh + (r.nextDouble() - .5) * 30;
      // Les arêtes regardent le centre : la franche du côté intérieur.
      final front = center < w / 2 ? x2 : x1, back = center < w / 2 ? x1 : x2;
      final pane = Path()
        ..moveTo(x1 + lean, 0)
        ..lineTo(x2 + lean, 0)
        ..lineTo(x2 - lean, h)
        ..lineTo(x1 - lean, h)
        ..close();
      canvas.drawPath(
          pane,
          Paint()
            ..shader = ui.Gradient.linear(Offset(back, 0), Offset(front, 0), [
              _hsla(hue, bs, .7, .03 * near * dim),
              _hsla(hue, bs, .72, .13 * near * dim),
            ]));
      for (final (x, width, alpha) in [
        (front, 3.0 * near, .75),
        (back, 1.2 * near, .3),
      ]) {
        final a = alpha * near * dim;
        final shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [
          _hsla(hue, math.min(.6, bs + .15), .84, 0),
          _hsla(hue, math.min(.6, bs + .15), .84, a),
          _hsla(hue, math.min(.6, bs + .15), .84, a),
          _hsla(hue, math.min(.6, bs + .15), .84, 0),
        ], const [
          0,
          .15,
          .85,
          1
        ]);
        final from = Offset(x + lean, 0), to = Offset(x - lean, h);
        canvas.drawLine(
            from,
            to,
            Paint()
              ..shader = shader
              ..blendMode = BlendMode.plus
              ..strokeWidth = width * scale * 9
              ..color = AppColors.textPrimary.withValues(alpha: .18));
        canvas.drawLine(
            from,
            to,
            Paint()
              ..shader = shader
              ..blendMode = BlendMode.plus
              ..strokeWidth = math.max(1.2, width * scale * 1.6));
      }
    }
  }

  /// La lame [i] à l'instant [t] : sa profondeur avance avec le travelling ;
  /// à chaque passage, elle renaît au fond à une autre place.
  _Blade _blade(int i, double t, int tintCount) {
    final base = math.Random(seed * 7919 + i);
    final z0 = _near + base.nextDouble() * (_far - _near);
    final span = _far - _near;
    final u = z0 - _near - t * AppWrapped.galaxySpeed;
    final cycle = (u / span).floor();
    final z = _near + u - cycle * span;
    final r = math.Random(seed * 7919 + i * 131 + cycle * 977);
    final side = r.nextBool() ? -1.0 : 1.0;
    final roll = r.nextDouble();
    return _Blade(
      x: side * (corridor + r.nextDouble() * 1.5),
      z: z,
      w: .04 + r.nextDouble() * .14,
      lean: (r.nextDouble() - .5) * .07,
      hueOff: (r.nextDouble() - .5) * 36,
      phase: r.nextDouble() * math.pi * 2,
      lit: base.nextDouble(),
      tint: tintCount < 2
          ? 0
          : roll < .6
              ? 0
              : roll < .9 || tintCount < 3
                  ? 1
                  : 2,
    );
  }

  @override
  bool shouldRepaint(GalaxyPainter old) =>
      old.seconds != seconds ||
      old.motion != motion ||
      old.focus != focus ||
      old.lit != lit ||
      old.dim != dim ||
      old.slabs != slabs ||
      old.seed != seed ||
      !_sameColors(old.tints, tints);

  static bool _sameColors(List<Color> a, List<Color> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

class _Blade {
  const _Blade(
      {required this.x,
      required this.z,
      required this.w,
      required this.lean,
      required this.hueOff,
      required this.phase,
      required this.lit,
      required this.tint});
  final double x, z, w, lean, hueOff, phase, lit;
  final int tint;
}

/// La transition entre deux diapos : une lame de verre traverse l'écran et
/// dévoile la suivante derrière son arête arrière, comme à l'ouverture de
/// Kinos. [forward] faux : elle repart dans l'autre sens.
Widget bladeTransition(Widget child, Animation<double> animation,
        {required bool forward}) =>
    AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        // La diapo qui s'en va reste entière sous la lame. La structure ne
        // change jamais, pour que la diapo garde son état (son horloge)
        // une fois la lame passée.
        final still =
            animation.status == AnimationStatus.reverse || animation.value >= 1;
        final e = Curves.easeInOutCubic.transform(animation.value);
        final x = forward ? -.2 + 1.4 * e : 1.2 - 1.4 * e;
        return LayoutBuilder(builder: (context, box) {
          final size = box.biggest;
          return Stack(fit: StackFit.expand, children: [
            ClipPath(
                clipper: _BladeClip(x: x, forward: forward),
                clipBehavior: still ? Clip.none : Clip.antiAlias,
                child: child),
            if (!still)
              IgnorePointer(
                  child: _GlassBlade(x: x, forward: forward, size: size)),
          ]);
        });
      },
    );

/// L'arête arrière de la lame à la fraction [x] de la largeur (à
/// mi-hauteur), penchée de [AppWrapped.bladeLean].
({Offset top, Offset bottom}) _edge(double x, bool forward, Size size) {
  final lean = AppWrapped.bladeLean / 2 * (forward ? 1 : -1);
  return (
    top: Offset((x + lean) * size.width, 0),
    bottom: Offset((x - lean) * size.width, size.height),
  );
}

class _BladeClip extends CustomClipper<Path> {
  _BladeClip({required this.x, required this.forward});
  final double x;
  final bool forward;

  @override
  Path getClip(Size size) {
    final edge = _edge(x, forward, size);
    final outer = forward ? -size.width * .05 : size.width * 1.05;
    return Path()
      ..moveTo(outer, 0)
      ..lineTo(edge.top.dx, 0)
      ..lineTo(edge.bottom.dx, size.height)
      ..lineTo(outer, size.height)
      ..close();
  }

  @override
  bool shouldReclip(_BladeClip old) => old.x != x || old.forward != forward;
}

/// La lame elle-même : un verre épais qui floute et éclaire ce qu'il
/// traverse, son arête avant franche, l'arrière fine, une traînée de
/// lumière derrière elle.
class _GlassBlade extends StatelessWidget {
  const _GlassBlade(
      {required this.x, required this.forward, required this.size});
  final double x;
  final bool forward;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final dir = forward ? 1.0 : -1.0;
    final back = _edge(x, forward, size);
    final shift = Offset(AppWrapped.bladeWidth * size.width * dir, 0);
    final band = Path()
      ..moveTo(back.top.dx, 0)
      ..lineTo(back.top.dx + shift.dx, 0)
      ..lineTo(back.bottom.dx + shift.dx, size.height)
      ..lineTo(back.bottom.dx, size.height)
      ..close();
    return Stack(fit: StackFit.expand, children: [
      ClipPath(
        clipper: _PathClip(band),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: const SizedBox.expand(),
        ),
      ),
      CustomPaint(
          painter: _BladeLight(
              back: back, shift: shift, band: band, forward: forward)),
    ]);
  }
}

class _PathClip extends CustomClipper<Path> {
  _PathClip(this.path);
  final Path path;
  @override
  Path getClip(Size size) => path;
  @override
  bool shouldReclip(_PathClip old) => old.path != path;
}

class _BladeLight extends CustomPainter {
  _BladeLight(
      {required this.back,
      required this.shift,
      required this.band,
      required this.forward});
  final ({Offset top, Offset bottom}) back;
  final Offset shift;
  final Path band;
  final bool forward;

  @override
  void paint(Canvas canvas, Size size) {
    const light = AppColors.textPrimary;
    // La traînée derrière l'arête arrière.
    final trail =
        Offset(-AppWrapped.bladeTrail * size.width * (forward ? 1 : -1), 0);
    final mid = Offset((back.top.dx + back.bottom.dx) / 2, size.height / 2);
    canvas.drawPath(
        Path()
          ..moveTo(back.top.dx + trail.dx, 0)
          ..lineTo(back.top.dx, 0)
          ..lineTo(back.bottom.dx, size.height)
          ..lineTo(back.bottom.dx + trail.dx, size.height)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(mid + trail, mid,
              [light.withValues(alpha: 0), light.withValues(alpha: .1)]));
    // Le verre : un voile clair, plus vif contre l'arête avant.
    canvas.drawPath(
        band,
        Paint()
          ..shader = ui.Gradient.linear(mid, mid + shift, [
            light.withValues(alpha: .1),
            light.withValues(alpha: .03),
            light.withValues(alpha: .16),
          ], const [
            0,
            .55,
            1
          ]));
    // Les arêtes.
    canvas.drawLine(
        back.top,
        back.bottom,
        Paint()
          ..color = light.withValues(alpha: .55)
          ..strokeWidth = 1);
    final front = (top: back.top + shift, bottom: back.bottom + shift);
    canvas.drawLine(
        front.top,
        front.bottom,
        Paint()
          ..color = light.withValues(alpha: .35)
          ..strokeWidth = 10
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
    canvas.drawLine(
        front.top,
        front.bottom,
        Paint()
          ..color = light.withValues(alpha: .95)
          ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_BladeLight old) =>
      old.back != back || old.shift != shift || old.forward != forward;
}
