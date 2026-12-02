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

/// Les tailles de texte d'une diapo, proportionnelles à sa hauteur, et
/// bornées par sa largeur : en vertical (story), le texte garde des
/// proportions lisibles au lieu de suivre la grande hauteur.
class WrappedType {
  WrappedType(Size size)
      : big = AppTypography.heroEditorial.copyWith(
            fontSize: _fit(size, AppWrapped.bigFraction),
            height: 1,
            color: AppColors.textPrimary),
        mid = AppTypography.display.copyWith(
            fontSize: _fit(size, AppWrapped.midFraction),
            height: 1.15,
            color: AppColors.textPrimary),
        small = AppTypography.body.copyWith(
            fontSize: math.max(
                AppWrapped.minSmall, _fit(size, AppWrapped.smallFraction)),
            height: 1.5,
            color: AppColors.textPrimary.withValues(alpha: .75)),
        cap = AppTypography.overline.copyWith(
            fontSize:
                math.max(AppWrapped.minCap, _fit(size, AppWrapped.capFraction)),
            color: AppColors.textPrimary.withValues(alpha: .75));

  /// Une fraction de la hauteur, sans dépasser la même proportion d'une
  /// largeur au format 16:9.
  static double _fit(Size size, double fraction) =>
      math.min(size.height, size.width * 9 / 16 * AppWrapped.storyTextScale) *
      fraction;

  final TextStyle big;
  final TextStyle mid;
  final TextStyle small;
  final TextStyle cap;
}

/// Un texte qui entre comme au générique : fondu, légère montée, et ses
/// lettres qui se resserrent. Les petites capitales gardent leur grand
/// espacement.
class WrappedText extends StatelessWidget {
  const WrappedText(this.text,
      {required this.style,
      required this.at,
      this.caps = false,
      this.textAlign,
      this.maxLines,
      super.key});
  final String text;
  final TextStyle style;
  final double at;
  final bool caps;
  final TextAlign? textAlign;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final p = WrappedClock.at(context, at);
    final tracking = WrappedClock.at(context, at,
        length: AppWrapped.tracking, curve: Curves.easeOutCubic);
    final size = style.fontSize ?? 14;
    final spacing = caps
        ? size * AppWrapped.capTracking
        : (style.letterSpacing ?? 0) +
            size * AppWrapped.trackingFrom * (1 - tracking);
    final shown = caps ? text.toUpperCase() : text;
    final moving = style.copyWith(letterSpacing: spacing);
    Widget plain() => Text(shown,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: moving);
    return Opacity(
      opacity: p,
      child: Transform.translate(
        offset: Offset(0, (1 - p) * size * .2),
        // Les capitales gardent leur espacement : rien ne bouge. Le reste
        // est coupé en lignes une fois, à l'espacement final ; les lettres
        // se resserrent ensuite dans chaque ligne sans la faire changer.
        child: caps || tracking >= 1
            ? plain()
            : LayoutBuilder(builder: (context, box) {
                if (!box.hasBoundedWidth) return plain();
                final lines = _lines(context, shown, box.maxWidth);
                final align = switch (textAlign) {
                  TextAlign.center => CrossAxisAlignment.center,
                  TextAlign.right || TextAlign.end => CrossAxisAlignment.end,
                  _ => CrossAxisAlignment.start,
                };
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: align,
                  children: [
                    for (final (i, line) in lines.indexed)
                      Text(line.text,
                          maxLines: 1,
                          softWrap: false,
                          overflow: line.cut && i == lines.length - 1
                              ? TextOverflow.ellipsis
                              : TextOverflow.visible,
                          textAlign: textAlign,
                          style: moving),
                  ],
                );
              }),
      ),
    );
  }

  /// Les lignes du texte posé à son espacement final, dans [width] ; la
  /// dernière garde la suite du texte quand [maxLines] le coupe.
  List<({String text, bool cut})> _lines(
      BuildContext context, String shown, double width) {
    final painter = TextPainter(
      text: TextSpan(
          text: shown, style: DefaultTextStyle.of(context).style.merge(style)),
      textAlign: textAlign ?? TextAlign.start,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: maxLines,
    )..layout(maxWidth: width);
    final cut = painter.didExceedMaxLines;
    final lines = <({String text, bool cut})>[];
    var offset = 0;
    while (offset < shown.length) {
      final range = painter.getLineBoundary(TextPosition(offset: offset));
      if (range.end <= offset) break;
      final last = maxLines != null && lines.length == maxLines! - 1;
      lines.add((
        text: (last
                ? shown.substring(range.start)
                : shown.substring(range.start, range.end))
            .trimRight(),
        cut: cut && last,
      ));
      if (last) break;
      offset = range.end;
      while (offset < shown.length && shown[offset] == ' ') {
        offset++;
      }
    }
    painter.dispose();
    return lines.isEmpty ? [(text: shown, cut: false)] : lines;
  }
}

/// L'image avance lentement sur toute la diapo, comme une caméra.
class KenBurns extends StatelessWidget {
  const KenBurns(
      {required this.child,
      this.from = 0,
      this.length,
      this.amount = AppWrapped.kenBurns,
      super.key});
  final Widget child;

  /// Début et durée du mouvement (secondes) ; toute la diapo par défaut.
  final double from;
  final double? length;
  final double amount;

  @override
  Widget build(BuildContext context) {
    final clock = context.dependOnInheritedWidgetOfExactType<WrappedClock>()!;
    final p = WrappedClock.at(context, from,
        length: length ?? clock.duration, curve: Curves.linear);
    return ClipRect(
        child: Transform.scale(scale: 1 + amount * p, child: child));
  }
}

/// Une image de film en plein cadre.
class WrappedImage extends StatelessWidget {
  const WrappedImage(this.image, {this.alignment, super.key});
  final ImageData? image;
  final Alignment? alignment;

  @override
  Widget build(BuildContext context) => image == null
      ? const ColoredBox(color: AppColors.heroFallback)
      : KinosImage(
          key: ValueKey(image!.key),
          image: image,
          alignment: alignment ?? AppHeroLayout.imageAlignment,
          disableBlur: true);
}

/// Les images de plusieurs films qui se relaient en fondu, chacune avec son
/// avancée lente.
class CyclingBackdrops extends StatelessWidget {
  const CyclingBackdrops(this.images, {super.key});
  final List<ImageData> images;

  @override
  Widget build(BuildContext context) {
    if (images.isEmpty) {
      return const ColoredBox(color: AppColors.heroFallback);
    }
    final t = WrappedClock.seconds(context);
    final index = WrappedClock.motionOf(context)
        ? (t / AppWrapped.backdropCycle).floor() % images.length
        : 0;
    final start =
        (t / AppWrapped.backdropCycle).floor() * AppWrapped.backdropCycle;
    return AnimatedSwitcher(
      duration: WrappedClock.motionOf(context)
          ? const Duration(milliseconds: 1600)
          : Duration.zero,
      child: KenBurns(
          key: ValueKey(index),
          from: start,
          length: AppWrapped.backdropCycle * 1.5,
          child: WrappedImage(images[index])),
    );
  }
}

/// Le voile de lecture : uniforme, puis dégradé depuis le côté du texte
/// (gauche) et le bas. [opacity] permet de le faire entrer.
class WrappedScrim extends StatelessWidget {
  const WrappedScrim(
      {this.opacity = 1, this.veil = AppWrapped.veil, super.key});
  final double opacity;
  final double veil;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Opacity(
          opacity: opacity,
          child: Stack(fit: StackFit.expand, children: [
            ColoredBox(color: AppColors.scrim.withValues(alpha: veil * .6)),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  stops: const [0, .45, AppWrapped.scrimReach],
                  colors: [
                    AppColors.scrim.withValues(alpha: AppWrapped.scrim),
                    AppColors.scrim.withValues(alpha: AppWrapped.scrim * .7),
                    AppColors.scrim.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  stops: const [0, .45],
                  colors: [
                    AppColors.scrim.withValues(alpha: veil),
                    AppColors.scrim.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ]),
        ),
      );
}

/// Le bloc de texte d'une diapo, à gauche et centré verticalement.
class WrappedTextBlock extends StatelessWidget {
  const WrappedTextBlock(
      {required this.children,
      this.alignment = Alignment.centerLeft,
      this.crossAxisAlignment = CrossAxisAlignment.start,
      this.widthFraction = .62,
      super.key});
  final List<Widget> children;
  final Alignment alignment;
  final CrossAxisAlignment crossAxisAlignment;
  final double widthFraction;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, constraints) => Padding(
            padding: EdgeInsets.symmetric(
                horizontal: constraints.maxWidth * AppWrapped.inset),
            child: Align(
              alignment: alignment,
              child: ConstrainedBox(
                // En vertical (story), le texte prend presque toute la
                // largeur.
                constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth *
                        (constraints.maxHeight > constraints.maxWidth
                            ? .84
                            : widthFraction)),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: crossAxisAlignment,
                    children: children),
              ),
            ),
          ));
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
    final frame = WrappedClock.motionOf(context)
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

/// Un compteur qui roule : quand un caractère change, le nouveau monte
/// par le bas et pousse l'ancien vers le haut, qui s'efface en sortant.
/// Seuls les caractères qui changent bougent.
class RollingText extends StatelessWidget {
  const RollingText(this.text, {required this.style, super.key});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final digits =
        style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (final (i, char) in text.characters.indexed)
        _RollingChar(key: ValueKey(i), char: char, style: digits),
    ]);
  }
}

class _RollingChar extends StatefulWidget {
  const _RollingChar({required this.char, required this.style, super.key});
  final String char;
  final TextStyle style;

  @override
  State<_RollingChar> createState() => _RollingCharState();
}

class _RollingCharState extends State<_RollingChar>
    with SingleTickerProviderStateMixin {
  late final _roll =
      AnimationController(vsync: this, duration: AppWrapped.rollDuration)
        ..value = 1;
  late String _from = widget.char;

  @override
  void didUpdateWidget(_RollingChar old) {
    super.didUpdateWidget(old);
    if (old.char != widget.char) {
      _from = old.char;
      if (AppMotion.enabled(context)) {
        _roll.forward(from: 0);
      } else {
        _roll.value = 1;
      }
    }
  }

  @override
  void dispose() {
    _roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
        child: AnimatedBuilder(
          animation: _roll,
          builder: (context, _) {
            final t = AppMotion.easeOut.transform(_roll.value);
            if (t >= 1) return Text(widget.char, style: widget.style);
            final height =
                (widget.style.fontSize ?? 14) * (widget.style.height ?? 1.2);
            return Stack(children: [
              // L'ancien monte et s'efface…
              Transform.translate(
                offset: Offset(0, -height * t),
                child: Opacity(
                    opacity: (1 - t * 1.4).clamp(0.0, 1.0),
                    child: Text(_from, style: widget.style)),
              ),
              // …poussé par le nouveau, qui arrive par le bas.
              Transform.translate(
                offset: Offset(0, height * (1 - t)),
                child: Text(widget.char, style: widget.style),
              ),
            ]);
          },
        ),
      );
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
