part of 'wrapped_slides.dart';

// ---------------------------------------------------------------------------
// Le kit des diapos graphiques : l'encre, les styles, les briques
// ---------------------------------------------------------------------------

const _ink = AppColors.textPrimary;
const _canvas = AppWrappedCanvas.slide;

Color _inkAt(double alpha) => _ink.withValues(alpha: alpha);

/// Le chiffre-image et les grands titres : la police condensée.
TextStyle _display(double size, {Color color = _ink}) =>
    AppTypography.heroEditorial.copyWith(
        fontSize: size,
        height: AppWrappedCanvas.displayHeight,
        letterSpacing: -size * .02,
        color: color);

/// Le corps du texte : [alpha] du blanc (le secondaire par défaut).
TextStyle _text(double size,
        {double alpha = AppWrappedCanvas.dim,
        FontWeight weight = FontWeight.w400}) =>
    AppTypography.body.copyWith(
        fontSize: size,
        height: 1.4,
        fontWeight: weight,
        fontVariations: [FontVariation('wght', weight.value.toDouble())],
        color: _inkAt(alpha));

final _eyebrowStyle = AppTypography.body.copyWith(
    fontSize: AppWrappedCanvas.eyebrow,
    height: 1.2,
    fontWeight: FontWeight.w500,
    fontVariations: const [FontVariation('wght', 500)],
    letterSpacing: AppWrappedCanvas.eyebrow * AppWrappedCanvas.eyebrowTracking,
    color: _inkAt(AppWrappedCanvas.dim));

/// Les petites capitales au-dessus d'un titre.
class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text, {this.at = 0, this.textAlign});
  final String text;
  final double at;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => WrappedRise(
      at: at,
      child:
          Text(text.toUpperCase(), textAlign: textAlign, style: _eyebrowStyle));
}

/// Une diapo : une pile transparente sur toute la toile (l'aura est
/// derrière, à l'écran comme à l'export).
class _Scene extends StatelessWidget {
  const _Scene({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
      size: _canvas, child: Stack(clipBehavior: Clip.none, children: children));
}

/// Un bloc centré sur toute la toile ; il rétrécit plutôt que de
/// déborder (un titre long, une phrase de plus).
class _Centered extends StatelessWidget {
  const _Centered({required this.children, this.top = 0});
  final List<Widget> children;
  final double top;

  @override
  Widget build(BuildContext context) => Positioned.fill(
        top: top,
        child: Padding(
          padding: const EdgeInsets.all(AppWrappedCanvas.gutter * 2),
          child: _Block(
            width: _canvas.width - 2 * AppWrappedCanvas.inset,
            alignment: Alignment.center,
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      );
}

/// Un bloc de largeur fixe qui tient dans sa place : s'il est trop haut,
/// il rétrécit d'un bloc au lieu de déborder.
class _Block extends StatelessWidget {
  const _Block(
      {required this.width,
      required this.child,
      this.alignment = Alignment.centerLeft});
  final double width;
  final Widget child;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: SizedBox(width: width, child: child),
      );
}

/// Une affiche brute, ombrée ; un aplat titré faute d'image.
class _Poster extends StatelessWidget {
  const _Poster({required this.image, required this.width, this.title});
  final ImageData? image;
  final double width;
  final String? title;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        height: width / AppMedia.posterAspectRatio,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppWrappedCanvas.posterRadius),
          boxShadow: [
            BoxShadow(
                color: AppColors.scrim.withValues(alpha: .55),
                blurRadius: AppWrappedCanvas.posterShadow,
                offset: const Offset(0, AppWrappedCanvas.posterShadow / 2)),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppWrappedCanvas.posterRadius)),
        child: image == null
            ? ColoredBox(
                color: AppColors.surface,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(width * .08),
                    child: Text(title ?? '',
                        textAlign: TextAlign.center,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: _display(width * .16)),
                  ),
                ),
              )
            : ClipRRect(
                borderRadius:
                    BorderRadius.circular(AppWrappedCanvas.posterRadius),
                child: KinosImage(image: image, disableBlur: true)),
      );
}

/// Un visage rond : l'avatar, ou l'initiale sur un dégradé.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, this.url, required this.size});
  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) => ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: url == null
              ? DecoratedBox(
                  decoration: const BoxDecoration(
                      gradient: RadialGradient(
                          center: Alignment(-.3, -.4),
                          colors: [AppColors.surfaceHover, AppColors.surface])),
                  child: Center(
                      child: Text(
                          name.isEmpty
                              ? ''
                              : name.characters.first.toUpperCase(),
                          style: _display(size * .48))))
              : KinosImage(
                  image: ImageData(path: url!, key: 'avatar:$url'),
                  disableBlur: true),
        ),
      );
}

/// Un texte qui tient dans sa largeur : il rétrécit plutôt que de
/// déborder (un long titre de film, un nom de chaîne).
class _Fit extends StatelessWidget {
  const _Fit(this.text,
      {required this.style, required this.width, this.align, super.key});
  final String text;
  final TextStyle style;
  final double width;
  final Alignment? align;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: align ?? Alignment.centerLeft,
          child: Text(text, maxLines: 1, style: style),
        ),
      );
}

// ---------------------------------------------------------------------------
// Les cartons d'acte
// ---------------------------------------------------------------------------

/// Le carton d'un acte : son numéro immense en filigrane, qui grossit
/// lentement puis se laisse traverser à la sortie.
class _ActScene extends StatelessWidget {
  const _ActScene({required this.numeral, required this.title});
  final String numeral;
  final String title;

  @override
  Widget build(BuildContext context) {
    final exit = WrappedExit.of(context);
    final drift = WrappedClock.at(context, 0,
        length: AppWrapped.act, curve: Curves.linear);
    final shown =
        WrappedClock.at(context, 0, length: .8, curve: Curves.easeOut);
    final zoom =
        1 + (AppWrappedCanvas.actZoom - 1) * Curves.easeIn.transform(exit);
    final words = (1 - exit * 3).clamp(0.0, 1.0);
    return _Scene(children: [
      Positioned.fill(
        child: Center(
          child: Opacity(
            opacity: shown * (1 - exit),
            child: Transform.scale(
              scale: (.85 + .21 * drift) * zoom,
              child: Text(numeral,
                  style: _display(AppWrappedCanvas.hero * 1.5,
                      color: _inkAt(AppWrappedCanvas.ghost))),
            ),
          ),
        ),
      ),
      _Centered(children: [
        Opacity(opacity: words, child: _Eyebrow('Acte $numeral', at: .15)),
        const SizedBox(height: AppWrappedCanvas.gutter),
        Opacity(
          opacity: words,
          child: WrappedRise(
              at: .3,
              child: Text(title, style: _display(AppWrappedCanvas.title))),
        ),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Le face-à-face : deux notes en très grand autour d'une affiche
// ---------------------------------------------------------------------------

/// Un côté du face-à-face : un visage (ou un nom), la note en très grand,
/// les étoiles dessous.
class _FaceSide extends StatelessWidget {
  const _FaceSide(
      {required this.label,
      required this.value,
      this.glyphs,
      this.avatar,
      this.rolling});
  final String label;
  final String value;

  /// Une note sur 10 qui roule d'une valeur à l'autre, par demi-étoiles,
  /// au lieu de [value] (le face-à-face de l'âme sœur).
  final int? rolling;
  final String? glyphs;
  final Widget? avatar;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (avatar != null) ...[
              avatar!,
              const SizedBox(width: AppWrappedCanvas.gutter / 2),
            ],
            Text(label,
                style: _text(AppWrappedCanvas.body,
                    alpha: 1, weight: FontWeight.w600)),
          ]),
          const SizedBox(height: AppWrappedCanvas.gutter),
          // La note change avec le carrousel : l'ancienne monte et
          // s'efface, puis la nouvelle arrive par le bas.
          if (rolling case final target?)
            AnimatedSwitcher(
              duration: WrappedClock.motionOf(context)
                  ? AppWrappedCanvas.exit + const Duration(milliseconds: 240)
                  : Duration.zero,
              switchInCurve: AppMotion.swapIn,
              switchOutCurve: AppMotion.swapOut,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: animation.drive(Tween(
                      begin: child.key == ValueKey(target)
                          ? const Offset(0, .15)
                          : const Offset(0, -.15),
                      end: Offset.zero)),
                  child: child,
                ),
              ),
              child: Column(key: ValueKey(target), children: [
                Text(_stars(target),
                    style: _display(AppWrappedCanvas.huge * .85).copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(height: AppWrappedCanvas.gutter),
                Text(_starGlyphs(target),
                    style: _text(AppWrappedCanvas.lead,
                        alpha: AppWrappedCanvas.dim)),
              ]),
            )
          else
            Text(value,
                style: _display(AppWrappedCanvas.huge * .85).copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()])),
          if (glyphs != null && rolling == null) ...[
            const SizedBox(height: AppWrappedCanvas.gutter),
            Text(glyphs!,
                style:
                    _text(AppWrappedCanvas.lead, alpha: AppWrappedCanvas.dim)),
          ],
        ]),
      );
}

/// Le face-à-face : vous à gauche, l'autre à droite, l'affiche au milieu,
/// une légende dessous.
class _FaceOff extends StatelessWidget {
  const _FaceOff(
      {required this.eyebrow,
      required this.left,
      required this.right,
      required this.poster,
      required this.title,
      this.caption});
  final String eyebrow;
  final _FaceSide left;
  final _FaceSide right;
  final ImageData? poster;
  final String title;
  final Widget? caption;

  @override
  Widget build(BuildContext context) => _Scene(children: [
        Positioned(
            left: 0,
            right: 0,
            top: 80,
            child: _Eyebrow(eyebrow, textAlign: TextAlign.center)),
        Positioned(
            left: 140, top: 250, child: WrappedRise(at: .3, child: left)),
        Positioned(
            right: 140, top: 250, child: WrappedRise(at: .45, child: right)),
        Positioned(
          left: 0,
          right: 0,
          top: 190,
          child: WrappedRise(
            at: .1,
            child: Column(children: [
              _Poster(image: poster, width: 280, title: title),
              const SizedBox(height: AppWrappedCanvas.gutter),
              _Fit(title,
                  width: 420,
                  align: Alignment.center,
                  style: _text(AppWrappedCanvas.body,
                      alpha: 1, weight: FontWeight.w600)),
            ]),
          ),
        ),
        if (caption != null)
          Positioned(
              left: 0,
              right: 0,
              bottom: 110,
              child: WrappedRise(at: 1.2, child: Center(child: caption!))),
      ]);
}

// ---------------------------------------------------------------------------
// Les carrés : un par film, un par épisode, un pour cent
// ---------------------------------------------------------------------------

/// Une colonne de carrés qui se remplit de bas en haut, à partir de [at]
/// secondes, un carré après l'autre.
class _SquaresPainter extends CustomPainter {
  _SquaresPainter(
      {required this.count,
      required this.perRow,
      required this.square,
      required this.gap,
      required this.alpha,
      required this.shown});
  final int count;
  final int perRow;
  final double square;
  final double gap;
  final double alpha;

  /// Le nombre de carrés déjà apparus (fractionnaire : le dernier grandit).
  final double shown;

  static Size sizeFor(int count, int perRow, double square, double gap) {
    final rows = (count / perRow).ceil();
    return Size(perRow * (square + gap) - gap,
        math.max(0, rows * (square + gap) - gap));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = _inkAt(alpha);
    for (var i = 0; i < count; i++) {
      final grow = (shown - i).clamp(0.0, 1.0);
      if (grow <= 0) break;
      final row = i ~/ perRow, col = i % perRow;
      final center = Offset(col * (square + gap) + square / 2,
          size.height - row * (square + gap) - square / 2);
      final s = square * (.3 + .7 * grow);
      paint.color = _inkAt(alpha * grow);
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: center, width: s, height: s),
              Radius.circular(square * .2)),
          paint);
    }
  }

  @override
  bool shouldRepaint(_SquaresPainter old) =>
      old.shown != shown || old.alpha != alpha || old.count != count;
}

/// Les carrés d'une colonne, qui apparaissent à partir de [at] secondes, à
/// raison de [rate] par seconde.
class _Squares extends StatelessWidget {
  const _Squares(
      {required this.count,
      required this.at,
      this.perRow = 8,
      this.square = 14,
      this.alpha = .28});
  final int count;
  final double at;
  final int perRow;
  final double square;
  final double alpha;

  double get gap => square * .28;

  /// Carrés apparus par seconde.
  static const rate = 160.0;

  /// La taille d'un carré selon la plus haute colonne : gros quand il y
  /// en a peu, fins quand il y en a beaucoup.
  static double sizeFor(int most) => most <= 20
      ? 30
      : most <= 60
          ? 22
          : most <= 150
              ? 16
              : 12;

  /// Les carrés par rangée dans une colonne de [width].
  static int perRowIn(double width, double square) =>
      math.max(2, ((width + square * .28) / (square * 1.28)).floor());

  @override
  Widget build(BuildContext context) {
    final motion = WrappedClock.motionOf(context);
    final elapsed = WrappedClock.seconds(context) - at;
    final shown = motion ? math.max(0.0, elapsed * rate) : count.toDouble();
    return CustomPaint(
      size: _SquaresPainter.sizeFor(count, perRow, square, gap),
      painter: _SquaresPainter(
          count: count,
          perRow: perRow,
          square: square,
          gap: gap,
          alpha: alpha,
          shown: shown),
    );
  }
}

// ---------------------------------------------------------------------------
// Les bandeaux qui défilent
// ---------------------------------------------------------------------------

/// Un mot répété qui défile en continu sur toute la largeur.
class _Marquee extends StatelessWidget {
  const _Marquee(
      {required this.text,
      required this.style,
      required this.speed,
      this.reverse = false});
  final String text;
  final TextStyle style;

  /// Pixels de toile par seconde.
  final double speed;
  final bool reverse;

  @override
  Widget build(BuildContext context) {
    final unit = '$text  ·  ';
    // Une ligne assez haute pour les accents des capitales (É, À) : le
    // bandeau est rogné à sa hauteur.
    final style = this.style.copyWith(height: 1.12);
    final painter = TextPainter(
        text: TextSpan(text: unit, style: style),
        textDirection: ui.TextDirection.ltr,
        maxLines: 1)
      ..layout();
    final width = painter.width;
    final height = painter.height;
    painter.dispose();
    if (width <= 0) return const SizedBox();
    final repeat = (_canvas.width / width).ceil() + 2;
    final travelled = (WrappedClock.seconds(context) * speed) % width;
    final dx = reverse ? travelled - width : -travelled;
    return SizedBox(
      width: _canvas.width,
      height: height,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.centerLeft,
          maxWidth: double.infinity,
          child: Transform.translate(
            offset: Offset(dx, 0),
            child:
                Text(unit * repeat, maxLines: 1, softWrap: false, style: style),
          ),
        ),
      ),
    );
  }
}

/// Des affiches en rangée, qui entrent l'une après l'autre : la matière
/// d'une diapo, à côté du chiffre.
class _PosterStrip extends StatelessWidget {
  const _PosterStrip(
      {required this.films,
      required this.inputs,
      required this.at,
      this.width = 110,
      this.tilt = false});
  final List<ViewingEvent> films;
  final WrappedInputs inputs;
  final double at;
  final double width;

  /// Les affiches se chevauchent un peu, en éventail.
  final bool tilt;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, e) in films.indexed)
            Padding(
              padding: EdgeInsets.only(
                  left: i == 0 ? 0 : AppWrappedCanvas.gutter * .75),
              child: WrappedRise(
                at: at + i * .08,
                child: Transform.rotate(
                  angle: tilt
                      ? (i - (films.length - 1) / 2) * 4 * math.pi / 180
                      : 0,
                  child: _Poster(
                      image: inputs.poster(e), width: width, title: e.title),
                ),
              ),
            ),
        ],
      );
}

/// Une colonne d'affiches inclinées en alternance, le long d'un bord de
/// la toile.
class _PosterColumn extends StatelessWidget {
  const _PosterColumn(
      {required this.films, required this.inputs, required this.at});
  final List<ViewingEvent> films;
  final WrappedInputs inputs;
  final double at;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, e) in films.indexed)
            Transform.translate(
              offset: Offset(i.isOdd ? 50 : 0, -i * 60.0),
              child: WrappedRise(
                at: at + i * .1,
                child: Transform.rotate(
                  angle: (i.isOdd ? 5 : -4) * math.pi / 180,
                  child: _Poster(
                      image: inputs.poster(e), width: 150, title: e.title),
                ),
              ),
            ),
        ],
      );
}
