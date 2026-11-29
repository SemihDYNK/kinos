import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:kinos/screens/shared/startup_aurora.dart';
import 'package:kinos/screens/shared/wordmark_letters.dart';
import 'package:kinos/theme/app_theme.dart';

/// The signature's three original paths, assembled without changing the brand.
class StartupMark extends StatelessWidget {
  const StartupMark(
      {required this.progress,
      this.intro = false,
      this.word = true,
      super.key});

  /// Creux du K (là où plonge la caméra à la sortie), par rapport au centre
  /// d'une marque de côté [size] ; dans le mot posé de l'intro, le K est
  /// décalé vers la gauche.
  static Offset notchOffset(double size,
          {bool intro = false, bool word = true}) =>
      (AppBrand.startupMarkNotch * _StartupMarkPainter._extent -
          Offset(intro && word ? introWordShift : 0, 0)) *
      (size / _StartupMarkPainter._extent);
  final double progress;

  /// Peint la signature de l'intro (K, puis KINOS) dans un carré de côté
  /// [size] : le pochoir de la lumière du clap.
  static void paintIntro(Canvas canvas, Size size, double progress,
          {bool word = true}) =>
      _StartupIntroPainter(progress, word: word, stencil: true)
          ._draw(canvas, size);

  /// Version longue du premier lancement de la session (allumage,
  /// assemblage en profondeur, clap) ; sinon, l'assemblage court.
  final bool intro;

  /// Intro avec le mot « KINOS » après le clap (premier lancement de la
  /// session) ; sans lui (lancements suivants), elle s'arrête au K
  /// assemblé, centré.
  final bool word;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Kinos',
        image: true,
        child: CustomPaint(
          size: const Size.square(AppBrand.startupMarkSize),
          painter: intro
              ? _StartupIntroPainter(progress, word: word)
              : _StartupMarkPainter(progress),
        ),
      );
}

class _StartupMarkPainter extends CustomPainter {
  const _StartupMarkPainter(this.progress);
  final double progress;

  // Geometry is in the existing kinos_signature_final.svg viewBox, not pixels.
  static const _extent = 256.0;
  // Bord gauche de la hampe du K.
  static const _kLeft = 20.0;
  static final _parts = <Path>[
    Path()..addRect(const Rect.fromLTRB(20, 26, 80, 230)),
    Path()
      ..moveTo(80, 123)
      ..cubicTo(118, 80, 124, 15, 198, 15)
      ..lineTo(239, 15)
      ..lineTo(168, 95)
      ..cubicTo(145, 123, 113, 123, 80, 123)
      ..close(),
    Path()
      ..moveTo(80, 133)
      ..cubicTo(118, 176, 124, 241, 198, 241)
      ..lineTo(239, 241)
      ..lineTo(168, 161)
      ..cubicTo(145, 133, 113, 133, 80, 133)
      ..close(),
  ];
  static final _metrics = _parts.map((p) => p.computeMetrics().first).toList();
  static final _signature = Path()
    ..addPath(_parts[0], Offset.zero)
    ..addPath(_parts[1], Offset.zero)
    ..addPath(_parts[2], Offset.zero);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final unit = size.shortestSide / _extent;
    if (progress >= 1) {
      canvas.scale(unit);
      canvas.drawPath(_signature, Paint()..color = AppColors.textPrimary);
      return;
    }
    final camera = AppMotion.startupMarkCamera.transform(progress);
    final zoom = ui.lerpDouble(AppMotion.startupMarkCloseup, 1, camera)!;
    final fill = AppMotion.startupMarkFill.transform(progress);
    final trace = AppMotion.startupMarkTrace.transform(progress);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(unit * zoom);
    // Un vrai pivot en profondeur : sans le terme de perspective, la
    // rotation autour de l'axe vertical ne fait qu'écraser le K en largeur.
    canvas.transform((Matrix4.identity()
          ..setEntry(3, 2, AppMotion.startupMarkPerspective / _extent)
          ..rotateY(AppMotion.startupMarkTilt * (1 - camera))
          ..rotateZ(AppMotion.startupMarkAngle * (1 - camera)))
        .storage);
    canvas.translate(
        -ui.lerpDouble(176, 128, camera)!, -ui.lerpDouble(80, 128, camera)!);
    // Le blanc gagne le K de la hampe vers la pointe des branches, dans le
    // sens où les pièces se rejoignent, derrière un bord adouci.
    const edge = AppMotion.startupMarkFillEdge * _extent;
    final front = ui.lerpDouble(-edge, _extent, fill)!;
    for (var i = 0; i < _parts.length; i++) {
      final assembly = AppMotion.startupMarkAssembly[i].transform(progress);
      final offset =
          AppMotion.startupMarkOffsets[i] * (_extent * (1 - assembly));
      canvas.save();
      canvas.translate(offset.dx, offset.dy);
      final metric = _metrics[i];
      canvas.drawPath(
          metric.extractPath(0, metric.length * trace),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = AppBrand.startupGuideWidth / (unit * zoom)
            ..color = AppColors.textPrimary
                .withValues(alpha: AppBrand.startupGuideOpacity * (1 - fill)));
      if (fill > 0) {
        // Le dégradé est posé dans le repère du signe assemblé, pas dans
        // celui de la pièce qui glisse encore.
        canvas.drawPath(
            _parts[i],
            Paint()
              ..shader = ui.Gradient.linear(
                Offset(front - offset.dx, 0),
                Offset(front + edge - offset.dx, 0),
                [
                  AppColors.textPrimary,
                  AppColors.textPrimary.withValues(alpha: 0),
                ],
              ));
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_StartupMarkPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Premier lancement de la session : au fond d'une galerie de verre que la
/// caméra traverse (cf. [StartupAurora]), le K grandit à son approche et
/// s'éclaire ; la branche du haut s'ouvre puis se referme comme un clap
/// (cf. [AppMotion.startupIntroClap]).
/// Décalage du K vers la gauche, en unités du signe, pour que « KINOS »
/// soit centré là où se tenait le K seul.
final double introWordShift = (_StartupMarkPainter._kLeft + wordmarkRight) / 2 -
    _StartupMarkPainter._extent / 2;

/// Largeur du mot « KINOS », en unités du signe.
final double introWordWidth = wordmarkRight - _StartupMarkPainter._kLeft;

class _StartupIntroPainter extends CustomPainter {
  const _StartupIntroPainter(this.progress,
      {this.word = true, this.stencil = false});
  final double progress;
  final bool word;

  /// Le pochoir de la lumière (cf. [StartupMark.paintIntro]) : les pièces
  /// entières, avant qu'elles ne se solidifient.
  final bool stencil;

  static const _extent = _StartupMarkPainter._extent;
  static List<Path> get _parts => _StartupMarkPainter._parts;

  // Charnière de la branche du haut : là où elle rejoint la hampe.
  static const _hinge = Offset(80, 123);
  static const _centre = Offset(_extent / 2, _extent / 2);

  /// Angle de la branche du haut : fermée, ouverte, élan, puis fermeture.
  static double clapAngle(double progress) {
    final opening = AppMotion.startupIntroClapOpening.transform(progress);
    final windup = AppMotion.startupIntroClapWindup.transform(progress);
    final close = AppMotion.startupIntroClapClose.transform(progress);
    final lifted = AppMotion.startupIntroClapOpen * opening +
        AppMotion.startupIntroClapLift * windup;
    return lifted * (1 - close);
  }

  /// Échelle de la marque : 1, comprimée au choc, puis reposée sans rebond.
  static double impactScale(double progress) {
    final hit = AppMotion.startupIntroImpactIn.transform(progress) -
        AppMotion.startupIntroImpactOut.transform(progress);
    return 1 - AppMotion.startupIntroImpact * hit;
  }

  /// Le mot posé : K et INOS, centrés ensemble.
  void _paintWord(Canvas canvas, double word) {
    final slide = AppMotion.startupIntroWordSlide.transform(word);
    canvas.translate(-introWordShift * slide, 0);
    final paint = StartupAurora.letterPaint(1);
    for (final part in _parts) {
      canvas.drawPath(part, paint);
    }
    for (var i = 0; i < wordmarkLetters.length; i++) {
      final letter = AppMotion.startupIntroLetters[i].transform(word);
      if (letter <= 0) continue;
      // Les lettres arrivent écartées et se resserrent jusqu'au mot.
      canvas.save();
      canvas.translate(
          AppMotion.startupIntroTracking * (i + 1) * (1 - letter), 0);
      canvas.drawPath(wordmarkLetters[i], StartupAurora.letterPaint(letter));
      canvas.restore();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final progress = word
        ? this.progress
        : this.progress * AppMotion.startupIntroAssemblyEnd;
    final a = (progress / AppMotion.startupIntroAssemblyEnd).clamp(0.0, 1.0);
    // Le K posé (et le mot) : dessiné en double résolution puis réduit. Le
    // moteur de rendu n'adoucit pas toujours le bord des formes (sans
    // multi-échantillonnage) ; avant, le K s'allume dans le noir, et
    // l'escalier ne se voit pas.
    if (AppMotion.startupIntroArrivals.any((i) => i.transform(a) < 1)) {
      _draw(canvas, size);
      return;
    }
    final ratio =
        ui.PlatformDispatcher.instance.views.firstOrNull?.devicePixelRatio ?? 1;
    final factor = AppBrand.startupMarkSupersample * ratio;
    final region = Rect.fromCenter(
        center: size.center(Offset.zero),
        // Le mot entier, K décalé compris (à 3,4 fois, la barre du K
        // était coupée).
        width: size.width * 4.4,
        height: size.height * 1.6);
    final recorder = ui.PictureRecorder();
    final sharp = Canvas(recorder)
      ..scale(factor)
      ..translate(-region.left, -region.top);
    _draw(sharp, size);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
        (region.width * factor).ceil(), (region.height * factor).ceil());
    picture.dispose();
    canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        region,
        Paint()..filterQuality = FilterQuality.medium);
    image.dispose();
  }

  void _draw(Canvas canvas, Size size) {
    // Sans le mot, la même intro s'arrête à la fin de l'assemblage : son
    // avancement couvre seulement cette partie.
    final progress = this.word
        ? this.progress
        : this.progress * AppMotion.startupIntroAssemblyEnd;
    final unit = size.shortestSide / _extent;
    final word = AppMotion.startupIntroWord.transform(progress);
    if (word > 0) {
      // Assemblage fini : le K est à sa taille, sans caméra ni choc.
      canvas.translate(size.width / 2, size.height / 2);
      canvas.scale(unit);
      canvas.translate(-_centre.dx, -_centre.dy);
      _paintWord(canvas, word);
      return;
    }
    // Avancement de l'assemblage et du clap, avant le mot.
    final a = (progress / AppMotion.startupIntroAssemblyEnd).clamp(0.0, 1.0);
    final impact = impactScale(a);
    // Le K est au fond de la galerie : il grandit pendant que la caméra
    // approche (cf. StartupAurora.markScale).
    final depth = StartupAurora.markScale(
        progress * AppDurations.startupIntro.inMicroseconds / 1e6);
    final scale = unit * impact * depth;
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-_centre.dx, -_centre.dy);

    // Le K s'éclaire d'un bloc, rétroéclairé ; le pochoir de la lumière
    // l'a entier dès le début.
    for (var i = 0; i < _parts.length; i++) {
      final arrival =
          stencil ? 1.0 : AppMotion.startupIntroArrivals[i].transform(a);
      if (arrival <= 0) continue;
      canvas.save();
      if (i == 1) {
        canvas.translate(_hinge.dx, _hinge.dy);
        canvas.rotate(clapAngle(a));
        canvas.translate(-_hinge.dx, -_hinge.dy);
      }
      canvas.drawPath(_parts[i], StartupAurora.letterPaint(arrival));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_StartupIntroPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.word != word;
}

/// Ouverture après l'intro longue, peinte par-dessus l'accueil déjà en
/// place : les deux branches du K sont un projecteur. L'espace entre elles
/// (la bouche du K) s'allume sur l'accueil, puis elles pivotent autour du
/// creux du K en s'écartant ; le faisceau, aux bords adoucis, s'élargit
/// jusqu'à couvrir l'écran. On voit dans le faisceau le vrai accueil, à sa
/// vraie place.
/// Ce que [StartupIntroBeam] dessine : tout (l'intro calculée), ou,
/// sur l'intro vidéo, la lumière et le K seuls (la vidéo, découpée par
/// [StartupIntroBeam.videoClip], tient lieu de rideau).
enum StartupBeamLayer { all, light }

class StartupIntroBeam extends CustomPainter {
  StartupIntroBeam(this.progress,
      {required this.markSize,
      this.tint,
      this.word = true,
      this.layer = StartupBeamLayer.all})
      : super(repaint: StartupAurora.time);
  final double progress;

  /// La part du dessin (cf. [StartupBeamLayer]).
  final StartupBeamLayer layer;

  /// Le rideau part du mot posé (K décalé, INOS qui s'efface) ; sinon du K
  /// seul, centré.
  final bool word;

  /// Dominante du film : le rideau garde l'aurore née au clap (cf.
  /// [StartupAurora]) jusqu'à ce qu'il s'efface.
  final Color? tint;

  /// Côté de la marque à l'écran (le K seul).
  final double markSize;

  static const _extent = _StartupMarkPainter._extent;
  // Source du faisceau, reculée dans la hampe (cachée par son blanc) : la
  // bouche du K est une fente de 10 unités de haut au creux, et un
  // faisceau parti d'un point y laissait deux petits triangles noirs. D'ici,
  // il couvre toute la fente dès sa sortie.
  static const _source = Offset(62, 128);

  // Coin intérieur de la branche du haut, où la bouche du K s'évase : le
  // bord du faisceau passe par lui, et il tourne autour de la source avec
  // la branche (le volet). Celui du bas est son symétrique.
  static const _mouthCorner = Offset(168, 95);

  /// Demi-angle de départ du faisceau : celui de la bouche du K vue depuis
  /// la source.
  static final mouthAngle =
      math.atan2(_source.dy - _mouthCorner.dy, _mouthCorner.dx - _source.dx);

  double get _unit => markSize / _extent;

  /// Du repère du signe à l'écran : le mot (ou le K seul) centré.
  Offset _toScreen(Size size, Offset p) =>
      size.center(Offset.zero) +
      (p - const Offset(_extent / 2, _extent / 2)) * _unit -
      Offset(word ? introWordShift * _unit : 0, 0);

  double get _on => AppMotion.startupIntroBeamOn.transform(progress);

  double get _half => ui.lerpDouble(mouthAngle, AppMotion.startupIntroBeamTo,
      AppMotion.startupIntroBeamOpen.transform(progress))!;

  double _length(Size size) =>
      AppMotion.startupIntroBeamReach.transform(progress) *
      size.longestSide *
      1.5;

  /// Un éventail depuis le creux du K, de la longueur de la lumière.
  Path _fan(Size size, double halfAngle) {
    final notch = _toScreen(size, _source);
    final length = _length(size);
    final path = Path()..moveTo(notch.dx, notch.dy);
    const steps = 48;
    for (var i = 0; i <= steps; i++) {
      final angle = -halfAngle + 2 * halfAngle * i / steps;
      path.lineTo(notch.dx + length * math.cos(angle),
          notch.dy + length * math.sin(angle));
    }
    return path..close();
  }

  /// Sur l'intro vidéo, la part de l'écran où la vidéo reste : tout, sauf
  /// le faisceau et (dès qu'il s'allume) le K, que celui de Flutter (les
  /// volets du projecteur) remplace à la même place. `null` : toute la
  /// vidéo.
  Path? videoClip(Size size) {
    if (size.isEmpty || _on <= 0 || _length(size) <= 0) return null;
    final glyphs = Path();
    final matrix = Matrix4.identity()
      ..translateByDouble(
          _toScreen(size, Offset.zero).dx, _toScreen(size, Offset.zero).dy,
          0, 1)
      ..scaleByDouble(_unit, _unit, 1, 1);
    // Le K seul : INOS reste celui de la vidéo, que le faisceau recouvre
    // en s'élargissant (découpé, il laissait voir l'accueil à travers des
    // lettres pendant leur fondu).
    for (final part in _StartupMarkPainter._parts) {
      glyphs.addPath(part.transform(matrix.storage), Offset.zero);
    }
    return Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path.combine(PathOperation.union, _fan(size, _half), glyphs));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final centre = size.center(Offset.zero);
    final unit = _unit;
    Offset toScreen(Offset p) => _toScreen(size, p);
    final notch = toScreen(_source);

    final on = _on;
    final half = _half;

    // Le rideau, percé par le faisceau : la lumière part du creux du K et
    // s'allonge vers l'extérieur derrière un front adouci, pendant que son
    // intensité monte. Au tout premier instant, rien ne passe.
    //
    // Tout est dessiné directement, sans calque intermédiaire ni flou de
    // masque : recalculés à chaque image pendant que l'accueil décode ses
    // images, ils faisaient sauter des images. Les bords du faisceau sont
    // adoucis par un dégradé, comme ceux de l'iris.
    final length = _length(size);
    final background = Paint()..color = AppColors.background;
    // L'aurore née au clap, au même instant de son mouvement.
    // Sans dominante (pas encore calculée), l'aurore neutre en gris profonds.
    final aurora =
        tint == null ? StartupAurora.neutral : StartupAurora.colorsFor(tint!);
    // Sur l'intro vidéo, le K de Flutter prend le blanc du mot de la vidéo
    // (teinté par la lumière, pas par la dominante).
    StartupAurora.letters = tint == null || layer == StartupBeamLayer.light
        ? StartupAurora.letterNeutral
        : StartupAurora.letterColorsFor(tint!);
    const glowing = 1.0;
    // Le fond né au clap : le liquide s'il est prêt, sinon l'aurore.
    void backdrop({BlendMode blendMode = BlendMode.srcOver}) {
      if (StartupAurora.liquid) {
        // La lumière du clap, ses rayons éteints à mesure que le
        // projecteur s'allume.
        StartupAurora.paintLiquid(canvas, Offset.zero & size,
            colors: tint == null
                ? StartupAurora.liquidNeutral
                : StartupAurora.liquidColorsFor(tint!),
            wave: StartupAurora.wave,
            centre: centre,
            rays: 1 - on,
            tint: tint,
            blendMode: blendMode, paintMask: (mask) {
          mask.translate(centre.dx - markSize / 2, centre.dy - markSize / 2);
          StartupMark.paintIntro(mask, Size.square(markSize), 1, word: word);
        });
      } else {
        StartupAurora.paint(canvas, Offset.zero & size,
            colors: aurora, intensity: glowing, blendMode: blendMode);
      }
    }

    final lightOnly = layer == StartupBeamLayer.light;
    if (on <= 0 || length <= 0) {
      // Sur l'intro vidéo, le mot de la vidéo reste seul tant que le
      // faisceau ne s'allume pas.
      if (lightOnly) return;
      backdrop();
      _paintMark(canvas, toScreen, unit, half, progress);
      return;
    }

    // Bords adoucis comme ceux de l'iris : de chaque côté, une bande de
    // largeur constante où le rideau passe en dégradé de transparent à
    // opaque, perpendiculairement au bord. Les bandes restent hors du
    // faisceau (près de la source, quand il est très ouvert, elles y
    // débordaient en tache sombre).
    final beam = _fan(size, half);
    const feather = AppBrand.startupApertureFeather;
    var lit = beam;
    final edges = <(Path, Paint)>[];
    for (final side in const [-1.0, 1.0]) {
      final angle = side * half;
      final along = Offset(math.cos(angle), math.sin(angle));
      final out = Offset(-math.sin(angle), math.cos(angle)) * side;
      var band = Path.combine(
          PathOperation.difference,
          Path()
            ..moveTo(notch.dx, notch.dy)
            ..lineTo(notch.dx + along.dx * length, notch.dy + along.dy * length)
            ..lineTo(notch.dx + along.dx * length + out.dx * feather,
                notch.dy + along.dy * length + out.dy * feather)
            ..lineTo(notch.dx + out.dx * feather, notch.dy + out.dy * feather)
            ..close(),
          beam);
      // Chaque bande reste de son côté de l'axe du faisceau : très ouvert,
      // leurs dégradés se superposaient près de la source en losange sombre.
      final reach = size.longestSide * 2;
      band = Path.combine(
          PathOperation.intersect,
          band,
          Path()
            ..addRect(side < 0
                ? Rect.fromLTRB(notch.dx - reach, notch.dy - reach,
                    notch.dx + reach, notch.dy)
                : Rect.fromLTRB(notch.dx - reach, notch.dy, notch.dx + reach,
                    notch.dy + reach)));
      edges.add((
        band,
        Paint()
          ..shader = ui.Gradient.linear(notch, notch + out * feather, [
            AppColors.background.withValues(alpha: 0),
            AppColors.background,
          ])
      ));
      lit = Path.combine(PathOperation.union, lit, band);
    }

    // La lumière du projecteur : une lueur additive, plus forte près du K,
    // qui s'éteint pendant l'élargissement pour rendre à l'accueil ses
    // vraies couleurs. Sans elle, le faisceau ne montre que la partie
    // sombre du bandeau et ne se lit pas comme de la lumière. Posée avant
    // les bords adoucis, elle s'estompe avec l'image à travers eux, au lieu
    // de s'arrêter net au bord du faisceau.
    final glow = 1 - AppMotion.startupIntroBeamGlowOut.transform(progress);
    // Nulle à la source (dans la hampe), elle n'atteint son maximum qu'à la
    // sortie de la bouche du K : sinon elle débordait en tache blanche
    // dans la fente du creux, entre la hampe et les volets.
    final mouth =
        ((_mouthCorner - _source).distance * unit / length).clamp(0.0, .5);
    if (glow > 0) {
      canvas.drawPath(
          lit,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.radial(
              notch,
              length,
              [
                Colors.white.withValues(alpha: 0),
                Colors.white
                    .withValues(alpha: AppMotion.startupIntroBeamGlow * glow),
                Colors.white.withValues(
                    alpha: AppMotion.startupIntroBeamGlow * glow * .35),
                Colors.white.withValues(alpha: 0),
              ],
              [0, mouth, math.max(mouth, .55), 1],
            ));
    }
    if (lightOnly) {
      // Le K de Flutter (les volets du projecteur) remplace le mot de la
      // vidéo, découpé à la même place (cf. [videoClip]).
      _paintMark(canvas, toScreen, unit, half, progress);
      return;
    }
    // Le rideau (bords adoucis compris) est dessiné dans un calque, puis
    // recoloré par l'aurore du clap là où il couvre : sa transparence
    // dans les bords est conservée.
    canvas.saveLayer(Offset.zero & size, Paint());
    for (final (band, paint) in edges) {
      canvas.drawPath(band, paint);
    }
    canvas.drawPath(
        Path.combine(
            PathOperation.difference, Path()..addRect(Offset.zero & size), lit),
        background);
    // Dans la lumière : le rideau s'efface à l'allumage.
    if (on < 1) {
      canvas.drawPath(
          lit, Paint()..color = AppColors.background.withValues(alpha: 1 - on));
    }
    // Derrière le front de la lumière, faisceau et bords compris, le rideau
    // reste entier.
    canvas.drawPath(
        lit,
        Paint()
          ..shader = ui.Gradient.radial(
            notch,
            length,
            [
              AppColors.background.withValues(alpha: 0),
              AppColors.background.withValues(alpha: 0),
              AppColors.background,
            ],
            const [0, 1 - AppMotion.startupIntroBeamFront, 1],
          ));

    backdrop(blendMode: BlendMode.srcATop);
    canvas.restore();

    _paintMark(canvas, toScreen, unit, half, progress);
  }

  /// Le K (la hampe reste, les branches pivotent avec les bords du
  /// faisceau, puis tout s'efface) et INOS, qui s'efface à l'allumage.
  void _paintMark(Canvas canvas, Offset Function(Offset) toScreen, double unit,
      double half, double progress) {
    // Le K : la hampe reste, les branches sont les volets du projecteur.
    // Elles tournent autour de la source du faisceau, si bien que leur coin
    // intérieur reste sur le bord de la lumière : le faisceau ne s'élargit
    // que parce qu'elles s'écartent. Tout s'efface à la fin.
    final mark =
        1 - AppMotion.startupIntroMarkOut.transform(progress);
    if (mark > 0) {
      final white = StartupAurora.letterPaint(mark);
      final turn = half - mouthAngle;
      canvas.save();
      canvas.translate(toScreen(Offset.zero).dx, toScreen(Offset.zero).dy);
      canvas.scale(unit);
      final parts = _StartupMarkPainter._parts;
      canvas.drawPath(parts[0], white);
      for (final (index, sign) in [(1, -1.0), (2, 1.0)]) {
        canvas.save();
        canvas.translate(_source.dx, _source.dy);
        canvas.rotate(sign * turn);
        canvas.translate(-_source.dx, -_source.dy);
        canvas.drawPath(parts[index], white);
        canvas.restore();
      }
      canvas.restore();
    }

    // Sur l'intro vidéo, INOS est celui de la vidéo.
    final letters = word && layer != StartupBeamLayer.light
        ? 1 - AppMotion.startupIntroWordOut.transform(progress)
        : 0.0;
    if (letters > 0) {
      canvas.save();
      canvas.translate(toScreen(Offset.zero).dx, toScreen(Offset.zero).dy);
      canvas.scale(unit);
      final paint = StartupAurora.letterPaint(letters);
      for (final letter in wordmarkLetters) {
        canvas.drawPath(letter, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(StartupIntroBeam oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.markSize != markSize ||
      oldDelegate.tint != tint ||
      oldDelegate.word != word ||
      oldDelegate.layer != layer;
}
