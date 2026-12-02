import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'package:kinos/theme/app_theme.dart';

import 'wrapped_motion.dart';

/// La toile fixe d'une diapo (ou d'une story), mise à l'échelle de la
/// place disponible : tout se compose en pixels de la toile, comme sur la
/// maquette, et rien ne déborde quelle que soit la fenêtre.
class WrappedCanvas extends StatelessWidget {
  const WrappedCanvas(
      {required this.child, this.size = AppWrappedCanvas.slide, super.key});
  final Widget child;
  final Size size;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.contain,
        child: SizedBox.fromSize(size: size, child: child),
      );
}

// ---------------------------------------------------------------------------
// Les traits partagés
// ---------------------------------------------------------------------------

/// Un trait de la toile : une tige, une barre d'histogramme, un épisode.
/// Il part de [base] (le milieu de son pied) et monte de [length] dans la
/// direction [angle] (0 vers le haut, en radians, sens horaire).
///
/// Une diapo pose ses traits ; la suivante pose les siens, et chaque trait
/// glisse de l'un à l'autre au lieu de disparaître : les tiges des mois
/// deviennent l'histogramme des notes, les épisodes d'une série se posent
/// sur l'horloge du marathon.
@immutable
class WrappedMark {
  const WrappedMark(
      {required this.base,
      required this.length,
      this.width = 6,
      this.angle = 0,
      this.opacity = 1,
      this.glow = 0,
      this.radius,
      this.footRadius,
      this.sway = false});

  final Offset base;
  final double length;
  final double width;
  final double angle;
  final double opacity;

  /// Halo de lumière autour du trait, de 0 à 1.
  final double glow;

  /// Rayon du haut du trait (la moitié de sa largeur par défaut), et de
  /// son pied.
  final double? radius;
  final double? footRadius;

  /// Le trait se balance doucement (les tiges des mois).
  final bool sway;

  double get _top => radius ?? width / 2;
  double get _foot => footRadius ?? _top;

  /// Le même trait, rentré dans son pied.
  WrappedMark folded() => WrappedMark(
      base: base,
      length: 0,
      width: width,
      angle: angle,
      opacity: opacity,
      radius: radius,
      footRadius: footRadius);

  static WrappedMark lerp(WrappedMark a, WrappedMark b, double t) {
    double l(double x, double y) => x + (y - x) * t;
    return WrappedMark(
        base: Offset.lerp(a.base, b.base, t)!,
        length: l(a.length, b.length),
        width: l(a.width, b.width),
        angle: l(a.angle, b.angle),
        opacity: l(a.opacity, b.opacity),
        glow: l(a.glow, b.glow),
        radius: l(a._top, b._top),
        footRadius: l(a._foot, b._foot),
        sway: t < .5 ? a.sway : b.sway);
  }

  @override
  bool operator ==(Object other) =>
      other is WrappedMark &&
      other.base == base &&
      other.length == length &&
      other.width == width &&
      other.angle == angle &&
      other.opacity == opacity &&
      other.glow == glow &&
      other._top == _top &&
      other._foot == _foot &&
      other.sway == sway;

  @override
  int get hashCode =>
      Object.hash(base, length, width, angle, opacity, glow, _top, _foot, sway);
}

/// Peint des traits ; [sway] (en secondes) les fait se balancer.
class WrappedMarksPainter extends CustomPainter {
  WrappedMarksPainter(this.marks, {this.sway = 0, super.repaint});
  final List<WrappedMark> marks;
  final double sway;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = AppColors.textPrimary;
    final halo = Paint()
      ..maskFilter = const MaskFilter.blur(
          BlurStyle.normal, AppWrappedCanvas.markGlow / 2);
    for (final (i, m) in marks.indexed) {
      if (m.opacity <= 0 || m.length <= 0 || m.width <= 0) continue;
      var length = m.length;
      if (m.sway && sway > 0) {
        final period = 2.2 + (i % 5) * .37;
        final wave = .5 + .5 * math.sin(sway * 2 * math.pi / period + i);
        length *= 1 - AppWrappedCanvas.swayDepth * wave;
      }
      final top = math.min(m._top, math.min(m.width / 2, length / 2));
      final foot = math.min(m._foot, math.min(m.width / 2, length / 2));
      final shape = RRect.fromLTRBAndCorners(
          -m.width / 2, -length, m.width / 2, 0,
          topLeft: Radius.circular(top),
          topRight: Radius.circular(top),
          bottomLeft: Radius.circular(foot),
          bottomRight: Radius.circular(foot));
      canvas
        ..save()
        ..translate(m.base.dx, m.base.dy)
        ..rotate(m.angle);
      if (m.glow > 0) {
        halo.color =
            AppColors.textPrimary.withValues(alpha: .5 * m.glow * m.opacity);
        canvas.drawRRect(shape.inflate(2), halo);
      }
      fill.color = AppColors.textPrimary.withValues(alpha: m.opacity);
      canvas
        ..drawRRect(shape, fill)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(WrappedMarksPainter old) =>
      old.sway != sway || !listEquals(old.marks, marks);
}

/// Les traits d'une diapo, posés (export, image fixe).
class WrappedMarksStill extends StatelessWidget {
  const WrappedMarksStill(this.marks, {super.key});
  final List<WrappedMark> marks;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: WrappedMarksPainter(marks), size: Size.infinite);
}

/// Le calque des traits du Wrapped : il reste à l'écran d'une diapo à
/// l'autre et fait glisser chaque trait de sa place dans l'ancienne diapo
/// à sa place dans la nouvelle, en cascade.
class WrappedMarksLayer extends StatefulWidget {
  const WrappedMarksLayer(
      {required this.marks, required this.motion, super.key});
  final List<WrappedMark> marks;
  final bool motion;

  @override
  State<WrappedMarksLayer> createState() => _WrappedMarksLayerState();
}

class _WrappedMarksLayerState extends State<WrappedMarksLayer>
    with TickerProviderStateMixin {
  var _from = const <WrappedMark>[];
  var _to = const <WrappedMark>[];
  late final _morph = AnimationController(vsync: this);
  late final Ticker _swayTicker = createTicker((elapsed) {
    _swaySeconds.value = elapsed.inMicroseconds / 1e6;
  });
  final _swaySeconds = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    _retarget(widget.marks, fromNothing: true);
  }

  @override
  void didUpdateWidget(WrappedMarksLayer old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.marks, widget.marks)) _retarget(widget.marks);
  }

  Duration get _stagger {
    final n = math.max(_from.length, _to.length);
    if (n <= 1) return Duration.zero;
    final step = AppWrappedCanvas.markStaggerSpan.inMicroseconds ~/ n;
    return Duration(
        microseconds:
            math.min(step, AppWrappedCanvas.markStagger.inMicroseconds));
  }

  /// Les traits tels qu'à l'écran en ce moment.
  List<WrappedMark> _now() {
    final n = math.max(_from.length, _to.length);
    return [for (var i = 0; i < n; i++) _at(i)];
  }

  WrappedMark _at(int i) {
    final to = i < _to.length ? _to[i] : _from[i].folded();
    final from = i < _from.length ? _from[i] : to.folded();
    if (!widget.motion) return to;
    final total = _morph.duration?.inMicroseconds ?? 1;
    final elapsed = _morph.value * total;
    final t = ((elapsed - _stagger.inMicroseconds * i) /
            AppWrappedCanvas.markMorph.inMicroseconds)
        .clamp(0.0, 1.0);
    return WrappedMark.lerp(from, to, AppWrappedCanvas.riseCurve.transform(t));
  }

  void _retarget(List<WrappedMark> next, {bool fromNothing = false}) {
    _from = fromNothing ? const [] : _now();
    _to = next;
    final n = math.max(_from.length, _to.length);
    _morph.duration =
        AppWrappedCanvas.markMorph + _stagger * math.max(0, n - 1);
    _morph.forward(from: 0);
    final swaying = widget.motion && next.any((m) => m.sway);
    if (swaying && !_swayTicker.isActive) _swayTicker.start();
    if (!swaying && _swayTicker.isActive) _swayTicker.stop();
  }

  @override
  void dispose() {
    _morph.dispose();
    _swayTicker.dispose();
    _swaySeconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedBuilder(
          animation: Listenable.merge([_morph, _swaySeconds]),
          builder: (context, _) => CustomPaint(
            size: Size.infinite,
            painter: WrappedMarksPainter(_now(), sway: _swaySeconds.value),
          ),
        ),
      );
}

// ---------------------------------------------------------------------------
// L'aura
// ---------------------------------------------------------------------------

/// Le fond du Wrapped : des nappes de lumière qui dérivent lentement dans
/// la teinte de l'acte, peu saturées, assombries sur les bords, sous un
/// grain fin. Elle ne bat pas la mesure : c'est une ambiance.
class WrappedAura extends StatefulWidget {
  const WrappedAura(
      {required this.tint, this.animate = true, this.seed = 7, super.key});
  final Color tint;

  /// Faux à l'export : l'aura est figée.
  final bool animate;
  final int seed;

  @override
  State<WrappedAura> createState() => _WrappedAuraState();
}

class _WrappedAuraState extends State<WrappedAura>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((elapsed) {
    _seconds.value = elapsed.inMicroseconds / 1e6;
  });
  final _seconds = ValueNotifier<double>(0);

  @override
  void initState() {
    super.initState();
    if (widget.animate) _ticker.start();
  }

  @override
  void didUpdateWidget(WrappedAura old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_ticker.isActive) _ticker.start();
    if (!widget.animate && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: widget.tint),
        duration: widget.animate ? AppWrappedCanvas.auraShift : Duration.zero,
        curve: Curves.easeInOut,
        builder: (context, tint, _) => Stack(fit: StackFit.expand, children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _AuraPainter(
                  tint: tint ?? widget.tint,
                  seconds: _seconds,
                  seed: widget.seed),
            ),
          ),
          const IgnorePointer(
              child: WrappedGrain(opacity: AppWrappedCanvas.auraGrain)),
        ]),
      );
}

class _AuraPainter extends CustomPainter {
  _AuraPainter({required this.tint, required this.seconds, required this.seed})
      : super(repaint: seconds);
  final Color tint;
  final ValueNotifier<double> seconds;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final hsl = HSLColor.fromColor(tint);
    // Une teinte grise donne une aura grise : la saturation suit celle du
    // film, sans jamais dépasser la borne.
    final saturation =
        math.min(AppWrappedCanvas.auraSaturation, hsl.saturation * 1.2);
    final ground = HSLColor.fromAHSL(
            1,
            hsl.hue,
            math.min(AppWrappedCanvas.auraGroundSaturation, saturation),
            AppWrappedCanvas.auraGroundLightness)
        .toColor();
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = ground);
    final random = math.Random(seed);
    final t = seconds.value * AppWrappedCanvas.auraDrift;
    final span = math.max(size.width, size.height);
    for (var i = 0; i < 5; i++) {
      final x = random.nextDouble(), y = random.nextDouble();
      final r = .35 + random.nextDouble() * .3;
      final o = i * 1.3;
      final center = Offset((x + math.sin(t + o) * .18) * size.width,
          (y + math.cos(t * .87 + o) * .16) * size.height);
      final radius = (r + math.sin(t * 3 + o) * .03) * span;
      final hue = (hsl.hue + (i.isOdd ? 16 : -12)) % 360;
      final color =
          HSLColor.fromAHSL(1, hue, saturation, AppWrappedCanvas.auraLightness)
              .toColor();
      canvas.drawRect(
          rect,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.radial(center, radius, [
              color.withValues(alpha: AppWrappedCanvas.auraAlpha),
              color.withValues(alpha: 0),
            ]));
    }
    canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(size.center(Offset.zero), span * .6, [
            Colors.transparent,
            Colors.black.withValues(alpha: AppWrappedCanvas.auraVignette),
          ], [
            .45,
            1
          ]));
  }

  @override
  bool shouldRepaint(_AuraPainter old) => old.tint != tint;
}

// ---------------------------------------------------------------------------
// Entrées, sorties
// ---------------------------------------------------------------------------

/// La sortie d'une diapo : de 0 (à l'écran) à 1 (partie). Un carton d'acte
/// s'en sert pour se laisser traverser ; les autres diapos sortent d'un
/// bloc.
class WrappedExit extends InheritedNotifier<Animation<double>> {
  const WrappedExit(
      {required Animation<double> progress, required super.child, super.key})
      : super(notifier: progress);

  static double of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<WrappedExit>()
          ?.notifier
          ?.value ??
      0;
}

/// L'avancée de 0 à 1 d'une entrée qui commence à [at] secondes.
double wrappedRise(BuildContext context, double at,
        {double length = AppWrappedCanvas.rise}) =>
    WrappedClock.at(context, at,
        length: length, curve: AppWrappedCanvas.riseCurve);

/// Un élément qui entre en montant, à [at] secondes.
class WrappedRise extends StatelessWidget {
  const WrappedRise({required this.at, required this.child, super.key});
  final double at;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = wrappedRise(context, at);
    return Opacity(
      opacity: p,
      child: Transform.translate(
          offset: Offset(0, (1 - p) * AppWrappedCanvas.riseDistance),
          child: child),
    );
  }
}

/// Un chiffre qui se compte jusqu'à [value], à partir de [at] secondes.
class WrappedCount extends StatelessWidget {
  const WrappedCount(
      {required this.value,
      required this.at,
      required this.style,
      this.format,
      super.key});
  final num value;
  final double at;
  final TextStyle style;
  final String Function(num value)? format;

  @override
  Widget build(BuildContext context) {
    final p = WrappedClock.at(context, at,
        length: AppWrappedCanvas.count, curve: Curves.easeOutCubic);
    final shown = value is int ? (value * p).round() : value * p;
    return Text(format?.call(p >= 1 ? value : shown) ?? '$shown',
        maxLines: 1,
        softWrap: false,
        style:
            style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]));
  }
}
