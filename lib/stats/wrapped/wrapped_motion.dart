import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/kinos_image.dart';

/// L'horloge d'une diapo : ses secondes écoulées, et sa durée. Tout le
/// mouvement d'une diapo s'écrit en secondes depuis son début, comme un
/// générique minuté.
class WrappedClock extends InheritedNotifier<Animation<double>> {
  const WrappedClock(
      {required this.duration,
      required this.motion,
      required Animation<double> progress,
      required super.child,
      super.key})
      : super(notifier: progress);

  /// Durée de la diapo, en secondes.
  final double duration;

  /// Faux quand le système demande moins de mouvement : tout est posé.
  final bool motion;

  static WrappedClock _of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WrappedClock>()!;

  /// Secondes écoulées depuis le début de la diapo.
  static double seconds(BuildContext context) {
    final clock = _of(context);
    return (clock.notifier?.value ?? 1) * clock.duration;
  }

  static bool motionOf(BuildContext context) => _of(context).motion;

  /// Avancement de 0 à 1 d'un mouvement qui commence à [at] et dure
  /// [length] secondes. 1 sans mouvement.
  static double at(BuildContext context, double at,
      {double length = AppWrapped.reveal, Curve curve = AppMotion.easeOut}) {
    final clock = _of(context);
    if (!clock.motion) return 1;
    final t = ((clock.notifier?.value ?? 1) * clock.duration - at) / length;
    return curve.transform(t.clamp(0.0, 1.0));
  }
}

/// Le grain de pellicule : une texture de bruit générée une fois, répétée
/// sur toute la diapo et décalée à chaque image (24 fois par seconde),
/// fondue en incrustation. [opacity] règle sa présence.
class WrappedGrain extends StatefulWidget {
  const WrappedGrain({required this.opacity, super.key});
  final double opacity;

  @override
  State<WrappedGrain> createState() => _WrappedGrainState();
}

class _WrappedGrainState extends State<WrappedGrain> {
  static const _size = 128;
  static ui.Image? _noise;
  static Future<ui.Image>? _loading;

  static Future<ui.Image> _load() {
    final random = math.Random(7);
    final pixels = Uint8List(_size * _size * 4);
    for (var i = 0; i < pixels.length; i += 4) {
      final v = random.nextInt(256);
      pixels[i] = v;
      pixels[i + 1] = v;
      pixels[i + 2] = v;
      pixels[i + 3] = 255;
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
        pixels, _size, _size, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }

  @override
  void initState() {
    super.initState();
    if (_noise == null) {
      (_loading ??= _load()).then((image) {
        _noise = image;
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final noise = _noise;
    if (noise == null || widget.opacity <= 0) return const SizedBox.shrink();
    // Dans une diapo, le grain avance avec son horloge ; sous l'aura de
    // l'écran, hors de toute diapo, il reste posé.
    final clock = context.dependOnInheritedWidgetOfExactType<WrappedClock>();
    final frame = clock != null && clock.motion
        ? (WrappedClock.seconds(context) * 24).floor()
        : 0;
    return IgnorePointer(
      child: CustomPaint(
          size: Size.infinite,
          painter: _GrainPainter(noise, widget.opacity, frame)),
    );
  }
}

class _GrainPainter extends CustomPainter {
  _GrainPainter(this.noise, this.opacity, this.frame);
  final ui.Image noise;
  final double opacity;
  final int frame;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(frame);
    final shift = Matrix4.identity()
      ..translateByDouble(
          random.nextDouble() * 128, random.nextDouble() * 128, 0, 1)
      ..scaleByDouble(1.6, 1.6, 1, 1);
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ImageShader(
              noise, TileMode.repeated, TileMode.repeated, shift.storage)
          ..color = Color.fromRGBO(255, 255, 255, opacity)
          ..blendMode = BlendMode.overlay);
  }

  @override
  bool shouldRepaint(_GrainPainter old) =>
      old.frame != frame || old.opacity != opacity || old.noise != noise;
}

/// D'où l'on arrive sur une diapo : la diapo précédente (en avançant) et
/// l'avancée de son horloge au moment de la quitter. Une diapo peut ainsi
/// prolonger la précédente au lieu de repartir de zéro.
class WrappedEntry extends InheritedWidget {
  const WrappedEntry(
      {required this.from,
      required this.progress,
      required super.child,
      super.key});
  final String? from;
  final double progress;

  static WrappedEntry? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WrappedEntry>();

  @override
  bool updateShouldNotify(WrappedEntry old) =>
      old.from != from || old.progress != progress;
}
