import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/glass_button.dart';

/// Les boutons du lecteur, validés le 12 décembre 2026 (planche
/// `docs/superpowers/specs/references/kinos-lecteur-boutons.html`). Chacun a
/// son mouvement au clic, joué aussi par son raccourci clavier.
enum PlayerGlyph {
  play(220),
  back10(300),
  forward10(300),
  chapterPrevious(280),
  chapterNext(280),
  episodePrevious(280),
  episodeNext(280),
  subtitles(300),
  audio(360),
  more(350),
  volume(260),
  fullscreen(240),
  minimize(260),
  close(240);

  const PlayerGlyph(this.milliseconds);
  final int milliseconds;
}

/// Déclenche le mouvement d'une icône depuis le clic ou le raccourci.
class PlayerGlyphPulse extends ChangeNotifier {
  /// Les secondes du saut, pour les icônes qui les additionnent.
  int amount = 0;

  void fire([int amount = 0]) {
    this.amount = amount;
    notifyListeners();
  }
}

/// Une icône du lecteur dessinée dans une grille de 24. [active] est son
/// état (en lecture, son coupé, sous-titres affichés, plein écran) : le
/// changer joue le mouvement, comme [pulse].
class PlayerGlyphIcon extends StatefulWidget {
  const PlayerGlyphIcon(this.glyph,
      {this.active = false,
      this.level = 1,
      this.label,
      this.pulse,
      this.size = AppPlayerStyle.iconSize,
      super.key});

  final PlayerGlyph glyph;
  final bool active;

  /// Le volume (0 à 1) : une seule onde sous la moitié.
  final double level;

  /// Un texte à la place du dessin (la vitesse, quand elle n'est pas 1×).
  final String? label;
  final PlayerGlyphPulse? pulse;
  final double size;

  @override
  State<PlayerGlyphIcon> createState() => _PlayerGlyphIconState();
}

class _PlayerGlyphIconState extends State<PlayerGlyphIcon>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
      vsync: this,
      value: 1,
      duration: Duration(milliseconds: widget.glyph.milliseconds));
  Timer? _sumTimer;
  int _sum = 0;

  bool get _seeks =>
      widget.glyph == PlayerGlyph.back10 ||
      widget.glyph == PlayerGlyph.forward10;

  @override
  void initState() {
    super.initState();
    widget.pulse?.addListener(_onPulse);
  }

  @override
  void didUpdateWidget(covariant PlayerGlyphIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pulse != widget.pulse) {
      oldWidget.pulse?.removeListener(_onPulse);
      widget.pulse?.addListener(_onPulse);
    }
    if (oldWidget.active != widget.active) _play();
  }

  @override
  void dispose() {
    widget.pulse?.removeListener(_onPulse);
    _sumTimer?.cancel();
    _motion.dispose();
    super.dispose();
  }

  void _onPulse() {
    if (_seeks) {
      setState(() => _sum += widget.pulse!.amount);
      _sumTimer?.cancel();
      _sumTimer = Timer(AppPlayerStyle.seekSumReset, () {
        if (mounted) setState(() => _sum = 0);
      });
    }
    _play();
  }

  void _play() {
    if (AppMotion.enabled(context)) {
      _motion.forward(from: 0);
    } else {
      _motion.value = 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = IconTheme.of(context).color ?? AppColors.textPrimary;
    final text = _seeks ? '${_sum == 0 ? 10 : _sum}' : widget.label;
    return AnimatedBuilder(
      animation: _motion,
      builder: (context, _) {
        // L'enfoncement du clic : 90 % en 80 ms, retour en 160 ms.
        final elapsed = _motion.value * widget.glyph.milliseconds;
        final press = _bump((elapsed / AppPlayerStyle.pressMs).clamp(0.0, 1.0),
            AppPlayerStyle.pressPeak);
        return Transform.scale(
          scale: 1 - (1 - AppPlayerStyle.pressScale) * press,
          child: CustomPaint(
            size: Size.square(widget.size),
            painter: PlayerGlyphPainter(
              glyph: widget.glyph,
              active: widget.active,
              t: _motion.value,
              color: color,
              level: widget.level,
              text: text,
              slideText: _seeks && _sum > 10,
              fontFamily: DefaultTextStyle.of(context).style.fontFamily,
              devicePixelRatio:
                  MediaQuery.maybeDevicePixelRatioOf(context) ?? 1,
            ),
          ),
        );
      },
    );
  }
}

/// Un aller-retour : 0, 1 à [peak], 0.
double _bump(double t, double peak) {
  if (t <= 0 || t >= 1) return 0;
  return t < peak
      ? AppMotion.easeOut.transform(t / peak)
      : 1 - AppMotion.easeOut.transform((t - peak) / (1 - peak));
}

/// La part de [t] entre [from] et [to], adoucie.
double _part(double t, double from, double to) =>
    AppMotion.easeOut.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

class PlayerGlyphPainter extends CustomPainter {
  const PlayerGlyphPainter({
    required this.glyph,
    required this.active,
    required this.t,
    required this.color,
    this.level = 1,
    this.text,
    this.slideText = false,
    this.fontFamily,
    this.devicePixelRatio = 1,
  });

  final PlayerGlyph glyph;
  final bool active;

  /// L'avancée du mouvement ; 1 au repos.
  final double t;
  final Color color;
  final double level;
  final String? text;
  final bool slideText;
  final String? fontFamily;

  /// Pixels de l'écran par point : l'agrandissement suit l'écran.
  final double devicePixelRatio;

  Paint get _pen => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = AppPlayerStyle.glyphStroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Paint _faded(double opacity) =>
      _pen..color = color.withValues(alpha: color.a * opacity);

  @override
  void paint(Canvas canvas, Size size) {
    // Dessinée plus grande puis réduite : sans quoi Impeller sur OpenGL
    // (Linux) rend les cercles et les diagonales en escalier.
    final scale = devicePixelRatio * AppPlayerStyle.glyphSupersample;
    final bleed = size.width * AppPlayerStyle.glyphBleed;
    final area = (Offset.zero & size).inflate(bleed);
    final recorder = ui.PictureRecorder();
    final large = Canvas(recorder)
      ..scale(scale)
      ..translate(bleed, bleed);
    _paintGlyph(large, size);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
        (area.width * scale).ceil(), (area.height * scale).ceil());
    picture.dispose();
    canvas.drawImageRect(
      image,
      Offset.zero & Size(area.width * scale, area.height * scale),
      area,
      Paint()..filterQuality = FilterQuality.low,
    );
    image.dispose();
  }

  void _paintGlyph(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / AppMotion.iconGrid);
    switch (glyph) {
      case PlayerGlyph.play:
        _paintPlay(canvas);
      case PlayerGlyph.back10:
        _paintSeek(canvas, forward: false);
      case PlayerGlyph.forward10:
        _paintSeek(canvas, forward: true);
      case PlayerGlyph.chapterPrevious:
        _mirror(canvas, _paintChapter);
      case PlayerGlyph.chapterNext:
        _paintChapter(canvas);
      case PlayerGlyph.episodePrevious:
        _mirror(canvas, _paintEpisode);
      case PlayerGlyph.episodeNext:
        _paintEpisode(canvas);
      case PlayerGlyph.subtitles:
        _paintSubtitles(canvas);
      case PlayerGlyph.audio:
        _paintAudio(canvas);
      case PlayerGlyph.more:
        _paintMore(canvas);
      case PlayerGlyph.volume:
        _paintVolume(canvas);
      case PlayerGlyph.fullscreen:
        _paintFullscreen(canvas);
      case PlayerGlyph.minimize:
        canvas.translate(0, 4 * _bump(t, .4));
        canvas.drawPath(
            Path()
              ..moveTo(12, 4.5)
              ..lineTo(12, 19.5)
              ..moveTo(6, 13.5)
              ..lineTo(12, 19.5)
              ..lineTo(18, 13.5),
            _pen);
      case PlayerGlyph.close:
        _rotate(canvas, math.pi / 2 * _part(t, 0, 1));
        canvas.drawLine(const Offset(6, 6), const Offset(18, 18), _pen);
        canvas.drawLine(const Offset(18, 6), const Offset(6, 18), _pen);
    }
    canvas.restore();
  }

  static void _mirror(Canvas canvas, void Function(Canvas) draw) {
    canvas.translate(AppMotion.iconGrid, 0);
    canvas.scale(-1, 1);
    draw(canvas);
  }

  static void _rotate(Canvas canvas, double angle, [double y = 12]) {
    canvas.translate(12, y);
    canvas.rotate(angle);
    canvas.translate(-12, -y);
  }

  /// Le triangle est fait de deux moitiés, qui deviennent les deux barres.
  static const _triangle = [
    [Offset(6.5, 4.5), Offset(13, 8.2), Offset(13, 15.8), Offset(6.5, 19.5)],
    [Offset(13, 8.2), Offset(19.5, 12), Offset(19.5, 12), Offset(13, 15.8)],
  ];
  static const _bars = [
    [Offset(6.5, 5), Offset(9.5, 5), Offset(9.5, 19), Offset(6.5, 19)],
    [Offset(14.5, 5), Offset(17.5, 5), Offset(17.5, 19), Offset(14.5, 19)],
  ];

  void _paintPlay(Canvas canvas) {
    final moved = _part(t, 0, 1);
    final bars = active ? moved : 1 - moved;
    final path = Path();
    for (var half = 0; half < 2; half++) {
      path.addPolygon([
        for (var i = 0; i < 4; i++)
          Offset.lerp(_triangle[half][i], _bars[half][i], bars)!,
      ], true);
    }
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(path, _pen..strokeWidth = 1);
  }

  void _paintSeek(Canvas canvas, {required bool forward}) {
    const center = Offset(12, 12.2);
    canvas.save();
    if (forward) {
      canvas.translate(AppMotion.iconGrid, 0);
      canvas.scale(-1, 1);
    }
    _rotate(canvas, -math.pi / 4 * _bump(t, .4), center.dy);
    canvas.drawArc(Rect.fromCircle(center: center, radius: 8),
        -118.5 * math.pi / 180, 311 * math.pi / 180, false, _pen);
    canvas.drawPath(
        Path()
          ..moveTo(8.9, 2.2)
          ..lineTo(8.2, 5.2)
          ..lineTo(11.2, 6),
        _pen);
    canvas.restore();
    final moved = slideText ? _part(t, 0, .6) : 1.0;
    _paintText(canvas, center + Offset((forward ? 3 : -3) * (1 - moved), 0),
        (text?.length ?? 0) > 2 ? 5.8 : 7.2, .2 + .8 * moved);
  }

  void _paintText(Canvas canvas, Offset center, double size, double opacity) {
    final painter = TextPainter(
      text: TextSpan(
          text: text,
          style: TextStyle(
              fontFamily: fontFamily,
              fontSize: size,
              height: 1,
              fontWeight: FontWeight.w600,
              color: color.withValues(alpha: color.a * opacity))),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
        canvas, center - Offset(painter.width / 2, painter.height / 2));
    painter.dispose();
  }

  void _paintChapter(Canvas canvas) {
    // Deux triangles sortent vers la droite, deux autres entrent.
    final leaving = t < .4;
    final moved = leaving ? _part(t, 0, .4) : _part(t, .4, 1);
    canvas.translate(leaving ? 7 * moved : -7 * (1 - moved), 0);
    final pen = _faded(leaving ? 1 - moved : moved);
    for (final x in const [4.2, 12.8]) {
      canvas.drawPath(
          Path()
            ..moveTo(x, 6.5)
            ..lineTo(x + 7, 12)
            ..lineTo(x, 17.5)
            ..close(),
          pen);
    }
  }

  void _paintEpisode(Canvas canvas) {
    final push = 2.6 * _bump(t, .4);
    canvas.drawPath(
        Path()
          ..moveTo(6 + push, 5.5)
          ..lineTo(15.5 + push, 12)
          ..lineTo(6 + push, 18.5)
          ..close(),
        _pen);
    final x = 19 + 1.4 * _bump(((t - .3) / .7).clamp(0.0, 1.0), .3);
    canvas.drawLine(Offset(x, 5.5), Offset(x, 18.5), _pen);
  }

  void _paintSubtitles(Canvas canvas) {
    final pen = _faded(active ? 1 : .5);
    const r = Radius.circular(3);
    canvas.drawPath(
        Path()
          ..moveTo(6, 4.5)
          ..lineTo(18, 4.5)
          ..arcToPoint(const Offset(21, 7.5), radius: r)
          ..lineTo(21, 14)
          ..arcToPoint(const Offset(18, 17), radius: r)
          ..lineTo(12, 17)
          ..lineTo(8, 20.5)
          ..lineTo(8, 17)
          ..lineTo(6, 17)
          ..arcToPoint(const Offset(3, 14), radius: r)
          ..lineTo(3, 7.5)
          ..arcToPoint(const Offset(6, 4.5), radius: r),
        pen);
    final first = active ? _part(t, 0, .73) : 1.0;
    final second = active ? _part(t, .27, 1) : 1.0;
    _stroke(canvas, const Offset(7, 9), const Offset(17, 9), first, pen);
    _stroke(canvas, const Offset(7, 12.8), const Offset(13, 12.8), second, pen);
    if (!active) {
      _stroke(canvas, const Offset(4, 3), const Offset(20, 21),
          _part(t, 0, .67), _pen);
    }
  }

  static void _stroke(
      Canvas canvas, Offset from, Offset to, double drawn, Paint pen) {
    if (drawn > 0) canvas.drawLine(from, Offset.lerp(from, to, drawn)!, pen);
  }

  void _paintAudio(Canvas canvas) {
    final angle = t < .3
        ? -9 * _part(t, 0, .3)
        : t < .65
            ? -9 + 14 * _part(t, .3, .65)
            : 5 * (1 - _part(t, .65, 1));
    _rotate(canvas, angle * math.pi / 180);
    canvas.drawPath(
        Path()
          ..moveTo(9, 17.5)
          ..lineTo(9, 5.5)
          ..lineTo(19, 3.5)
          ..lineTo(19, 15.5)
          ..moveTo(9, 9)
          ..lineTo(19, 7),
        _pen);
    canvas.drawCircle(const Offset(6.6, 17.5), 2.4, _pen);
    canvas.drawCircle(const Offset(16.6, 15.5), 2.4, _pen);
  }

  void _paintMore(Canvas canvas) {
    if (text case final text?) {
      canvas.translate(0, -1.5 * _bump(t, .4));
      _paintText(canvas, const Offset(12, 12), text.length > 4 ? 7.4 : 8.6, 1);
      return;
    }
    for (final (i, x) in const [5.5, 12.0, 18.5].indexed) {
      final dot = ((t - i * .13) / .74).clamp(0.0, 1.0);
      canvas.drawCircle(
          Offset(x, 12 - 3.2 * _bump(dot, .4)), 1.9, Paint()..color = color);
    }
  }

  void _paintVolume(Canvas canvas) {
    canvas.drawPath(
        Path()
          ..moveTo(3.5, 9.5)
          ..lineTo(3.5, 14.5)
          ..lineTo(7, 14.5)
          ..lineTo(11.5, 18.5)
          ..lineTo(11.5, 5.5)
          ..lineTo(7, 9.5)
          ..close(),
        _pen);
    if (active) {
      _stroke(canvas, const Offset(15, 9.5), const Offset(20, 14.5),
          _part(t, 0, .6), _pen);
      _stroke(canvas, const Offset(20, 9.5), const Offset(15, 14.5),
          _part(t, .3, .9), _pen);
      return;
    }
    void wave(double shown, Path path) {
      canvas.save();
      canvas.translate(-3 * (1 - shown), 0);
      canvas.drawPath(path, _faded(shown));
      canvas.restore();
    }

    wave(
        _part(t, 0, .77),
        Path()
          ..moveTo(14.5, 9.5)
          ..cubicTo(15.8, 11, 15.8, 13, 14.5, 14.5));
    if (level >= .5) {
      wave(
          _part(t, .23, 1),
          Path()
            ..moveTo(17.2, 7.2)
            ..cubicTo(19.9, 10, 19.9, 14, 17.2, 16.8));
    }
  }

  void _paintFullscreen(Canvas canvas) {
    final travel = 3 * (1 - _part(t, 0, 1)) * (active ? -1 : 1);
    void arrow(double direction) {
      canvas.save();
      if (direction < 0) _rotate(canvas, math.pi);
      canvas.translate(travel, travel);
      canvas.drawPath(
          active
              ? (Path()
                ..moveTo(5, 5)
                ..lineTo(10.5, 10.5)
                ..moveTo(10.5, 6)
                ..lineTo(10.5, 10.5)
                ..lineTo(6, 10.5))
              : (Path()
                ..moveTo(10.5, 10.5)
                ..lineTo(5, 5)
                ..moveTo(5, 9.5)
                ..lineTo(5, 5)
                ..lineTo(9.5, 5)),
          _pen);
      canvas.restore();
    }

    arrow(1);
    arrow(-1);
  }

  @override
  bool shouldRepaint(PlayerGlyphPainter old) =>
      old.t != t ||
      old.active != active ||
      old.color != color ||
      old.level != level ||
      old.text != text ||
      old.slideText != slideText ||
      old.glyph != glyph ||
      old.devicePixelRatio != devicePixelRatio;
}

/// Un bouton rond du lecteur, autour de son icône animée. Au survol, un rond
/// de la teinte du film et son halo (cf. `PlayerHalo`) ; au clavier, un rond
/// blanc dans le même halo, plus vif.
class PlayerGlyphButton extends StatelessWidget {
  const PlayerGlyphButton(
      {required this.icon, required this.tooltip, this.onPressed, super.key});

  final PlayerGlyphIcon icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          enabled: onPressed != null,
          label: tooltip,
          child: FocusRing(
            borderRadius: AppMaterial.pill,
            hoverOutline: false,
            onActivate: onPressed,
            child: _GlyphFace(enabled: onPressed != null, icon: icon),
          ),
        ),
      );
}

class _GlyphFace extends StatefulWidget {
  const _GlyphFace({required this.enabled, required this.icon});
  final bool enabled;
  final PlayerGlyphIcon icon;

  @override
  State<_GlyphFace> createState() => _GlyphFaceState();
}

class _GlyphFaceState extends State<_GlyphFace> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final focused = FocusRing.focusedOf(context);
    final lit = widget.enabled && (_hovered || focused);
    final light = GlassTint.lightOf(context) ?? AppColors.textPrimary;
    final halo = focused ? AppPlayerStyle.focusHalo : AppPlayerStyle.hoverHalo;
    final size = widget.icon.size > AppPlayerStyle.iconSize
        ? AppPlayerStyle.playButtonSize
        : AppPlayerStyle.buttonSize;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration:
            AppMotion.enabled(context) ? AppDurations.hover : Duration.zero,
        curve: AppMotion.easeOut,
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: AppMaterial.pill,
          color: focused
              ? AppColors.focus
              : light.withValues(alpha: lit ? AppPlayerStyle.hoverTint : 0),
          boxShadow: [
            BoxShadow(
              color: light.withValues(
                  alpha: !lit
                      ? 0
                      : focused
                          ? AppPlayerStyle.focusHaloOpacity
                          : AppPlayerStyle.hoverHaloOpacity),
              blurRadius: halo.blurRadius,
              spreadRadius: halo.spreadRadius,
              // Dehors seulement : dessous, il éclaircirait le rond.
              blurStyle: BlurStyle.outer,
            ),
          ],
        ),
        child: IconTheme.merge(
          data: IconThemeData(
              color: focused ? AppColors.background : AppColors.textPrimary),
          child: Opacity(
              opacity: widget.enabled ? 1 : AppPlayerStyle.disabledOpacity,
              child: widget.icon),
        ),
      ),
    );
  }
}
