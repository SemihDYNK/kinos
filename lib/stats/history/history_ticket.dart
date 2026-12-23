import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:kinos/ratings/kinos_rating_button.dart' show StarRow;
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart' show MeshZone, TintLimits;
import 'package:kinos/widgets/shared/mesh_spots.dart';

import '../viewing_log.dart';
import 'award_paint.dart';
import 'awards.dart';
import 'history_model.dart';

/// La mise en page d'un ticket.
enum TicketLayout {
  /// Le recto, dans la bande : l'affiche en plein cadre, avec la matière
  /// de la séance. La face montrée par défaut.
  recto,

  /// La critique entière : le ticket à l'horizontale, sans sa forme
  /// (ni encoches ni perforation) ; les infos à gauche, la critique à
  /// droite, qui défile.
  reader,

  /// Le verso, dans la bande : une grille fixe (titre, séance, réalisation,
  /// distribution, note, critique), la même pour toutes les séances ; sous
  /// la perforation, la ligne du lieu.
  verso,

  /// Vertical, en grand : l'image partagée.
  story,

  /// L'image partagée d'une longue critique : l'affiche en vignette, le
  /// texte prend la place.
  letter,
}

/// Le contour d'un ticket : coins arrondis, une encoche de chaque côté à la
/// hauteur [cut] de la perforation et, déchiré au contrôle, un bas en dents
/// de scie pour un billet de cinéma.
Path ticketPath(Size size, double cut,
    {bool torn = false, int? deckle, bool notches = true}) {
  const r = Radius.circular(AppHistoryLayout.radius);
  Path body;
  if (deckle != null) {
    body = _deckle(size, deckle);
  } else if (!torn) {
    body = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, r));
  } else {
    body = Path()
      ..moveTo(0, r.y)
      ..arcToPoint(Offset(r.x, 0), radius: r)
      ..lineTo(size.width - r.x, 0)
      ..arcToPoint(Offset(size.width, r.y), radius: r)
      ..lineTo(size.width, size.height);
    var x = size.width;
    var low = false;
    while (x > 0) {
      x = math.max(0, x - AppHistoryLayout.toothWidth / 2);
      body.lineTo(
          x, low ? size.height : size.height - AppHistoryLayout.toothHeight);
      low = !low;
    }
    body
      ..lineTo(0, size.height)
      ..close();
  }
  // Sans découpe (le panneau de lecture) : ni encoches.
  if (cut <= 0 || !notches) return body;
  final holes = Path()
    ..addOval(
        Rect.fromCircle(center: Offset(0, cut), radius: AppHistoryLayout.notch))
    ..addOval(Rect.fromCircle(
        center: Offset(size.width, cut), radius: AppHistoryLayout.notch));
  return Path.combine(PathOperation.difference, body, holes);
}

/// Le contour du papier ancien : chaque bord ondule lentement et s'effrite
/// finement, tiré d'une graine propre à la séance pour rester le même d'un
/// affichage à l'autre.
Path _deckle(Size size, int seed) {
  final random = math.Random(seed);
  double Function(double) edge() {
    final amp = AppHistoryLayout.deckleWave * (1 + random.nextDouble());
    final freq = .05 + random.nextDouble() * .04;
    final phase = random.nextDouble() * math.pi * 2;
    final amp2 = AppHistoryLayout.deckleWave * (.6 + random.nextDouble() * .7);
    final freq2 = .17 + random.nextDouble() * .08;
    final phase2 = random.nextDouble() * math.pi * 2;
    return (t) =>
        AppHistoryLayout.deckleBase +
        amp * math.sin(t * freq + phase) +
        amp2 * math.sin(t * freq2 + phase2) +
        random.nextDouble() * AppHistoryLayout.deckleNoise;
  }

  final top = edge(), right = edge(), bottom = edge(), left = edge();
  const step = AppHistoryLayout.deckleStep;
  final w = size.width, h = size.height;
  final path = Path()..moveTo(0, top(0));
  for (var x = step; x <= w; x += step) {
    path.lineTo(x, top(x));
  }
  for (var y = 0.0; y <= h; y += step) {
    path.lineTo(w - right(y), y);
  }
  for (var x = w; x >= 0; x -= step) {
    path.lineTo(x, h - bottom(x));
  }
  for (var y = h; y >= 0; y -= step) {
    path.lineTo(left(y), y);
  }
  return path..close();
}

class _TicketClip extends CustomClipper<Path> {
  const _TicketClip(this.cut, this.torn, {this.deckle, this.notches = true});
  final double cut;
  final bool torn;
  final int? deckle;
  final bool notches;

  @override
  Path getClip(Size size) =>
      ticketPath(size, cut, torn: torn, deckle: deckle, notches: notches);

  @override
  bool shouldReclip(_TicketClip old) =>
      old.cut != cut ||
      old.torn != torn ||
      old.deckle != deckle ||
      old.notches != notches;
}

/// L'ombre portée, sous la découpe.
class _Shadow extends CustomPainter {
  const _Shadow(this.cut, this.torn, {this.deckle, this.notches = true});
  final double cut;
  final bool torn;
  final int? deckle;
  final bool notches;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
      ticketPath(size, cut, torn: torn, deckle: deckle, notches: notches)
          .shift(const Offset(0, AppSpacing.md)),
      Paint()
        ..color = AppColors.scrim.withValues(alpha: .5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, AppSpacing.lg));

  @override
  bool shouldRepaint(_Shadow old) =>
      old.cut != cut ||
      old.torn != torn ||
      old.deckle != deckle ||
      old.notches != notches;
}

/// Le liseré du verre (clair en haut, éteint en bas), son point de
/// brillance vers 10 h, et la perforation : tirets à la maison, points au
/// cinéma.
class _Lines extends CustomPainter {
  const _Lines(
      {required this.cut,
      required this.torn,
      required this.dotted,
      this.perforated = true,
      this.deckle,
      this.notches = true,
      required this.highlight,
      required this.strong});
  final double cut;
  final bool torn;
  final bool dotted;
  final int? deckle;
  final bool notches;

  /// La perforation dessinée (le recto n'en a pas : l'affiche reste
  /// entière).
  final bool perforated;
  final Color highlight;

  /// Le métal satiné : un liseré plus franc.
  final bool strong;

  @override
  void paint(Canvas canvas, Size size) {
    final top = strong ? .7 : .45;
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppColors.textPrimary.withValues(alpha: top),
          AppColors.textPrimary.withValues(alpha: top / 4),
          AppColors.textPrimary.withValues(alpha: .06),
        ],
        stops: const [0, .3, 1],
      ).createShader(Offset.zero & size);
    canvas.drawPath(
        ticketPath(Size(size.width - 1.2, size.height - 1.2), cut - .6,
                torn: torn, deckle: deckle, notches: notches)
            .shift(const Offset(.6, .6)),
        rim);
    // Le point de brillance du liseré, vers 10 h.
    final spot = Rect.fromCenter(
        center: Offset(size.width * .27, 0), width: size.width * .4, height: 3);
    canvas.drawRect(
        spot,
        Paint()
          ..shader = RadialGradient(
                  colors: [highlight, highlight.withValues(alpha: 0)])
              .createShader(spot));
    final ink = Paint()
      ..color = AppColors.textPrimary.withValues(alpha: dotted ? .45 : .32)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const inset = AppHistoryLayout.stubInset;
    if (!perforated) return;
    if (dotted) {
      for (var x = inset;
          x < size.width - inset;
          x += AppHistoryLayout.dotGap) {
        canvas.drawCircle(Offset(x, cut), AppHistoryLayout.dot, ink);
      }
    } else {
      for (var x = inset;
          x < size.width - inset;
          x += AppHistoryLayout.dash + AppHistoryLayout.dashGap) {
        canvas.drawLine(
            Offset(x, cut),
            Offset(
                math.min(x + AppHistoryLayout.dash, size.width - inset), cut),
            ink);
      }
    }
  }

  @override
  bool shouldRepaint(_Lines old) =>
      old.cut != cut ||
      old.torn != torn ||
      old.dotted != dotted ||
      old.perforated != perforated ||
      old.deckle != deckle ||
      old.notches != notches ||
      old.highlight != highlight ||
      old.strong != strong;
}

/// Le grain du papier d'un billet de cinéma (et du tirage argentique).
class _Grain extends CustomPainter {
  const _Grain(this.seed,
      {this.alpha = AppHistoryLayout.grainAlpha,
      this.step = AppHistoryLayout.grainStep,
      this.width = 1});
  final int seed;
  final double alpha;

  /// L'écart entre deux points possibles, et leur taille : plus petit, le
  /// grain est plus fin et plus serré.
  final double step;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(seed);
    final points = <Offset>[];
    for (var y = 0.0; y < size.height; y += step) {
      for (var x = 0.0; x < size.width; x += step) {
        if (random.nextDouble() < .5) {
          points.add(Offset(
              x + random.nextDouble() * step, y + random.nextDouble() * step));
        }
      }
    }
    canvas.drawPoints(
        ui.PointMode.points,
        points,
        Paint()
          ..color = AppColors.textPrimary.withValues(alpha: alpha)
          ..strokeWidth = width);
  }

  @override
  bool shouldRepaint(_Grain old) =>
      old.seed != seed ||
      old.alpha != alpha ||
      old.step != step ||
      old.width != width;
}

/// La matière d'une séance spéciale, peinte par-dessus tout le ticket.
/// [sheen] (0–1) place le reflet : il suit la souris ou reste au repos.
class _Material extends CustomPainter {
  _Material(this.special, this.tint, this.sheen) : super(repaint: sheen);
  final SeanceSpecial special;
  final Color tint;
  final ValueNotifier<double> sheen;

  List<double> _stops(double c, double spread) => [
        for (final f in [-1.0, -.45, 0.0, .45, 1.0])
          (c + f * spread).clamp(0.0, 1.0)
      ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final c = sheen.value;
    const spread = AppHistoryLayout.sheenSpread;
    switch (special) {
      case SeanceSpecial.preview:
        final hue = HSLColor.fromColor(tint).hue;
        Color iris(double shift) => HSLColor.fromAHSL(
                AppHistoryLayout.holoAlpha,
                (hue + shift) % 360,
                AppHistoryLayout.holoSaturation,
                AppHistoryLayout.holoLightness)
            .toColor();
        final hues = AppHistoryLayout.holoHues;
        canvas.drawRect(
            rect,
            Paint()
              ..blendMode = BlendMode.colorDodge
              ..shader = LinearGradient(
                begin: const Alignment(-1, -.45),
                end: const Alignment(1, .45),
                colors: [
                  iris(hues[0]).withValues(alpha: 0),
                  iris(hues[0]),
                  iris(hues[1]),
                  iris(hues[2]),
                  iris(hues[2]).withValues(alpha: 0),
                ],
                stops: _stops(c, spread),
              ).createShader(rect));
        // Fines stries de diffraction.
        final stripe = Paint()
          ..color = AppColors.textPrimary
              .withValues(alpha: AppHistoryLayout.holoStripeAlpha)
          ..strokeWidth = 1;
        canvas.save();
        canvas.clipRect(rect);
        for (var x = -size.height;
            x < size.width;
            x += AppHistoryLayout.holoStripeGap) {
          canvas.drawLine(
              Offset(x, size.height), Offset(x + size.height * .47, 0), stripe);
        }
        canvas.restore();
      case SeanceSpecial.openingDay:
        final line = Paint()
          ..color = AppColors.textPrimary
              .withValues(alpha: AppHistoryLayout.satinLineAlpha)
          ..strokeWidth = 1;
        for (var y = 0.0; y < size.height; y += 2) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
        }
        final band = AppColors.textPrimary;
        canvas.drawRect(
            rect,
            Paint()
              ..blendMode = BlendMode.overlay
              ..shader = LinearGradient(
                begin: const Alignment(-1, -.2),
                end: const Alignment(1, .2),
                colors: [
                  band.withValues(alpha: 0),
                  band.withValues(alpha: AppHistoryLayout.satinBandAlpha / 3),
                  band.withValues(alpha: AppHistoryLayout.satinBandAlpha),
                  band.withValues(alpha: AppHistoryLayout.satinBandAlpha / 3),
                  band.withValues(alpha: 0),
                ],
                stops: _stops(c, spread * .75),
              ).createShader(rect));
      case SeanceSpecial.classic:
        final random = math.Random(tint.toARGB32());
        final w = size.width, h = size.height;
        // Le bord jauni : plus fort en bas et à gauche, là où le papier a le
        // plus traîné.
        void yellow(Rect r, Alignment from, Alignment to, Color color,
                double alpha) =>
            canvas.drawRect(
                r,
                Paint()
                  ..shader = LinearGradient(begin: from, end: to, colors: [
                    color.withValues(alpha: alpha),
                    color.withValues(alpha: 0),
                  ]).createShader(r));
        const reach = AppHistoryLayout.paperReach;
        yellow(Rect.fromLTWH(0, 0, w, reach), Alignment.topCenter,
            Alignment.bottomCenter, AppHistoryLayout.paperYellow, .4);
        yellow(
            Rect.fromLTWH(0, h - reach * 1.2, w, reach * 1.2),
            Alignment.bottomCenter,
            Alignment.topCenter,
            AppHistoryLayout.paperDeep,
            .45);
        yellow(Rect.fromLTWH(0, 0, reach, h), Alignment.centerLeft,
            Alignment.centerRight, AppHistoryLayout.paperDeep, .3);
        yellow(
            Rect.fromLTWH(w - reach * .8, 0, reach * .8, h),
            Alignment.centerRight,
            Alignment.centerLeft,
            AppHistoryLayout.paperYellow,
            .25);
        // Rousseurs : des taches et de petits points, toujours près d'un
        // bord, jamais au centre de l'image.
        Offset nearEdge(double depth) {
          final along = random.nextDouble(), d = random.nextDouble() * depth;
          return switch (random.nextInt(4)) {
            0 => Offset(along * w, d),
            1 => Offset(w - d, along * h),
            2 => Offset(along * w, h - d),
            _ => Offset(d, along * h),
          };
        }

        for (var i = 0; i < AppHistoryLayout.foxBlobs; i++) {
          final center = nearEdge(w * .1),
              radius = 22 + random.nextDouble() * 16;
          canvas.drawCircle(
              center,
              radius,
              Paint()
                ..shader = RadialGradient(colors: [
                  AppHistoryLayout.paperFox.withValues(alpha: .3),
                  AppHistoryLayout.paperFox.withValues(alpha: 0),
                ]).createShader(
                    Rect.fromCircle(center: center, radius: radius)));
        }
        for (var i = 0; i < AppHistoryLayout.foxDots; i++) {
          canvas.drawCircle(
              nearEdge(w * .16),
              1 + random.nextDouble() * 1.4,
              Paint()
                ..color = AppHistoryLayout.paperFox
                    .withValues(alpha: .35 + random.nextDouble() * .25));
        }
        // L'auréole d'humidité : un anneau qui déborde du bord.
        final left = random.nextBool();
        final halo =
            Offset(left ? 4 : w - 4, h * (.55 + random.nextDouble() * .2));
        final radius = 22 + random.nextDouble() * 6;
        canvas
          ..drawCircle(
              halo,
              radius,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 5
                ..color = AppHistoryLayout.paperFox.withValues(alpha: .13)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2))
          ..drawCircle(
              halo,
              radius + 2.5,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1
                ..color = AppHistoryLayout.paperFox.withValues(alpha: .2));
        // Un peu de lumière sur le papier, qui suit la souris.
        canvas.drawRect(
            rect,
            Paint()
              ..shader = RadialGradient(
                center: Alignment(sheen.value * 2 - 1, -.1),
                radius: .75,
                colors: [
                  AppHistoryLayout.paperLight.withValues(alpha: .1),
                  AppHistoryLayout.paperLight.withValues(alpha: 0),
                ],
              ).createShader(rect));
      case SeanceSpecial.seriesFinale ||
            SeanceSpecial.seasonFinale ||
            SeanceSpecial.oscar ||
            SeanceSpecial.palme ||
            SeanceSpecial.cesar:
        break;
      case SeanceSpecial.rerelease:
        // Refaite à neuf : ni voile ni vignettage.
        break;
    }
  }

  @override
  bool shouldRepaint(_Material old) =>
      old.special != special || old.tint != tint || old.sheen != sheen;
}

/// Le reflet de l'affiche dans le verre, comme sur les fiches : le bas de
/// l'image juste sous la fenêtre ([top]), son haut plus bas, chaque couleur
/// à son abscisse. Sur un ticket large ([wide]), l'affiche est à gauche :
/// ses couleurs s'étirent vers la droite.
class _PosterMesh extends CustomPainter {
  const _PosterMesh(this.zones, {required this.top, this.wide = false});
  final List<MeshZone> zones;
  final double top;
  final bool wide;

  @override
  void paint(Canvas canvas, Size size) {
    final zone = Offset.zero & size;
    final below = size.height - top;
    const faint = AppHistoryLayout.meshFaint;
    const minRadius = AppHistoryLayout.meshMinRadius;
    const maxRadius = AppHistoryLayout.meshMaxRadius;
    paintMeshSpots(canvas, zone, spots: [
      for (final (i, z) in zones.indexed)
        (
          color: z.color.withValues(
              alpha: z.color.a *
                  AppHistoryLayout.meshStrength *
                  (faint + (1 - faint) * z.strength)),
          center: wide
              ? Offset(size.width * (.3 + .7 * z.x), size.height * z.y)
              : Offset(
                  size.width * z.x,
                  top +
                      below *
                          AppHistoryLayout.meshDepth *
                          ((i < TintLimits.meshColumns ? 0 : 1) + 1 - z.y) /
                          2),
          radius: size.width *
              (wide ? .5 : 1) *
              (minRadius + (maxRadius - minRadius) * z.strength),
          squash: AppHistoryLayout.meshSquash,
        ),
    ], maskStops: const [
      0,
      1
    ], maskOpacities: const [
      1,
      1
    ]);
  }

  @override
  bool shouldRepaint(_PosterMesh old) =>
      old.top != top || old.wide != wide || old.zones != zones;
}

/// « 16 DÉC. », « DÉC. » ou « 2019 » selon ce qu'on sait de la date.
(String, String) ticketDate(ViewingEvent event) {
  final month = DateFormat('MMM', 'fr')
      .format(event.at)
      .toUpperCase()
      .replaceAll('.', '');
  return switch (event.precision) {
    DatePrecision.day => ('${event.at.day}', '$month.'),
    DatePrecision.month => ('', '$month. ${event.at.year}'),
    DatePrecision.year => ('${event.at.year}', ''),
    DatePrecision.marked => ('VU', ''),
  };
}

/// Le titre d'une séance : « Severance · S2 · É4 » pour un épisode.
String seanceTitle(ViewingEvent event) => event.isMovie
    ? event.title
    : [
        event.seriesTitle ?? event.title,
        if (event.season != null && event.episode != null)
          'S${event.season} · É${event.episode}',
      ].join(' · ');

/// Un ticket de séance, en verre teinté par son image. Sa sorte se lit à
/// sa matière : verre à la maison ; papier, perforation en points et bas
/// déchiré au cinéma ; verre éteint ailleurs. Une séance spéciale au
/// cinéma a sa matière (cf. [_Material]).
class SeanceTicket extends StatefulWidget {
  const SeanceTicket({
    required this.seance,
    required this.tint,
    this.zones = const [],
    required this.layout,
    required this.size,
    this.cut = AppHistoryLayout.cut,
    this.image,
    this.originalTitle,
    this.serial,
    this.showStars = true,
    this.bigStars = false,
    this.review,
    this.reviewCut = false,
    this.showPlace = true,
    this.more = false,
    this.fullReview = false,
    this.reviewScroll,
    this.headIndent = 0,
    this.logo,
    this.seasonPosters = const [],
    this.seasonEnd,
    this.onMore,
    this.followMouse = true,
    this.imageAlignment = Alignment.center,
    this.fillReview = false,
    this.quoteBy,
    this.exported = false,
    this.noteFirst = false,
    this.onReframe,
    super.key,
  });

  final Seance seance;
  final Color tint;

  /// Les couleurs de l'affiche, là où elles se trouvent : le verre les
  /// reflète sous la fenêtre.
  final List<MeshZone> zones;
  final TicketLayout layout;
  final Size size;

  /// Hauteur de la perforation.
  final double cut;
  final ImageProvider? image;

  /// Le titre original, sous le titre (s'il en diffère).
  final String? originalTitle;

  /// « N° 2026-0112 ».
  final String? serial;
  final bool showStars;

  /// Note seule : les étoiles en grand.
  final bool bigStars;

  /// La critique telle qu'elle s'affiche (déjà coupée au besoin).
  final String? review;

  /// La critique est coupée : « Critique complète sur Letterboxd ».
  final bool reviewCut;
  final bool showPlace;

  /// « Lire la suite » sous la critique.
  final bool more;

  /// La critique entière, qui défile dans sa case (le ticket agrandi pour
  /// la lire).
  final bool fullReview;

  /// Le défilement de la critique entière (les flèches du clavier le
  /// mènent).
  final ScrollController? reviewScroll;

  /// Le retrait de la ligne du haut du verso (la place de la flèche qui
  /// retourne le ticket).
  final double headIndent;

  /// Le logo du film, frappé en dorure au recto (jour de sortie).
  final ImageProvider? logo;

  /// Les affiches des saisons, côte à côte au recto (fin de série).
  final List<ImageProvider> seasonPosters;

  /// Ce que le ticket d'une fin de saison ou de série dit de la série.
  final SeasonEndInfo? seasonEnd;

  /// Un clic sur « Lire la suite ».
  final VoidCallback? onMore;

  /// Le cadrage de l'affiche dans sa fenêtre.
  final Alignment imageAlignment;

  /// La critique grandit pour remplir sa case (le partage).
  final bool fillReview;

  /// La signature de la citation du recto (le nom du profil), si on la
  /// montre.
  final String? quoteBy;

  /// L'image exportée : la dorure y reste d'or d'un bout à l'autre.
  final bool exported;

  /// La note juste sous le titre : le verso derrière le recto (partage),
  /// dont seul le haut se voit.
  final bool noteFirst;

  /// L'affiche se glisse dans sa fenêtre : le déplacement, en part de la
  /// fenêtre (le partage s'en sert pour recadrer).
  final ValueChanged<Offset>? onReframe;

  /// Le reflet suit la souris (dans Kinos) ; figé dans l'image exportée.
  final bool followMouse;

  @override
  State<SeanceTicket> createState() => _SeanceTicketState();
}

class _SeanceTicketState extends State<SeanceTicket> {
  final _sheen = ValueNotifier(AppHistoryLayout.sheenRest);

  /// La souris sur le ticket (parts de sa taille), et si elle y est : elle
  /// éclaire le prix dessiné.
  final _light = ValueNotifier(Offset.zero);
  final _lit = ValueNotifier(false);

  @override
  void dispose() {
    _sheen.dispose();
    _light.dispose();
    _lit.dispose();
    super.dispose();
  }

  Seance get s => widget.seance;
  bool get _cinema => s.venue == SeanceVenue.cinema;

  /// La matière de la séance : au cinéma ses séances spéciales, partout
  /// les classiques.
  SeanceSpecial? get _special =>
      s.special != null && (!s.special!.cinemaOnly || _cinema)
          ? s.special
          : null;

  /// Le premier ticket de l'année, et chaque centième : son numéro est
  /// frappé en dorure. Se cumule avec les matières.
  int? get _round {
    final match = RegExp(r'(\d+)$').firstMatch(widget.serial ?? '');
    final n = match == null ? null : int.parse(match.group(1)!);
    return n != null && (n == 1 || n % 100 == 0) ? n : null;
  }

  /// Une note de 5 étoiles (10/10) : un modificateur qui rend la matière
  /// plus précieuse, jamais une matière de plus.
  bool get _perfect => s.rating == 10;

  /// Le reflet du 5/5 sur l'or : la teinte vive de l'affiche, prise dans sa
  /// couleur la plus saturée ; nul si l'image n'a pas de couleur.
  Color? get _hl {
    Color? best;
    var bestSaturation = 0.0;
    for (final color in [...widget.zones.map((z) => z.color), widget.tint]) {
      final saturation = HSLColor.fromColor(color).saturation;
      if (saturation > bestSaturation) {
        bestSaturation = saturation;
        best = color;
      }
    }
    if (best == null || bestSaturation < .12) return null;
    return HSLColor.fromColor(best)
        .withSaturation(AppHistoryLayout.hlSaturation)
        .withLightness(AppHistoryLayout.hlLightness)
        .toColor();
  }

  /// La matière peinte par-dessus tout le ticket : celle des images
  /// partagées, et au recto la pellicule ancienne. Les autres sont dans
  /// l'affiche ou dans l'encre.
  bool get _paintsMaterial => switch (widget.layout) {
        TicketLayout.story || TicketLayout.letter => true,
        TicketLayout.recto ||
        TicketLayout.verso =>
          _special == SeanceSpecial.classic,
        _ => false,
      };

  /// La dorure : un dégradé de métal dont le point de lumière suit la
  /// souris.
  List<Color> get _gold =>
      widget.exported ? AppHistoryLayout.foilFlat : AppHistoryLayout.foil;

  /// Le métal de la matière : l'or, ou le bronze d'un César.
  List<Color> get _foilColors => _special != SeanceSpecial.cesar
      ? _gold
      : widget.exported
          ? AppHistoryLayout.bronzeFlat
          : AppHistoryLayout.bronze;

  /// [relief] : à 5/5, l'or prend de l'épaisseur (ombre portée et arête
  /// claire qui suivent la souris) ; le reflet est de la couleur du film.
  /// [gold] : de l'or même sur un César (le numéro rond).
  Widget _foil(Widget child, {bool relief = false, bool gold = false}) {
    final hl = _perfect ? _hl : null;
    final metal = gold ? _gold : _foilColors;
    final foiled = ValueListenableBuilder<double>(
      valueListenable: _sheen,
      builder: (context, c, child) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => LinearGradient(
                begin: const Alignment(-1, -.4),
                end: const Alignment(1, .4),
                colors: hl == null ? metal : hlColors(metal, hl),
                stops: hl == null ? foilStops(c) : hlStops(c))
            .createShader(r),
        child: child,
      ),
      child: child,
    );
    if (!relief || !_perfect) return foiled;
    return ValueListenableBuilder<double>(
      valueListenable: _sheen,
      builder: (context, c, foiled) {
        final dx = (.5 - c) * AppHistoryLayout.reliefShift;
        Widget copy(Color color, Offset offset, double blur) =>
            Transform.translate(
              offset: offset,
              child: ImageFiltered(
                enabled: blur > 0,
                imageFilter: ui.ImageFilter.blur(
                    sigmaX: blur, sigmaY: blur, tileMode: TileMode.decal),
                child: ColorFiltered(
                    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                    child: child),
              ),
            );
        return Stack(clipBehavior: Clip.none, children: [
          copy(AppColors.scrim.withValues(alpha: .85), Offset(dx + 1, 2),
              AppHistoryLayout.reliefBlur),
          copy(const Color(0xFFFFF5C8).withValues(alpha: .7),
              Offset(-dx * .3 - .6, -1), 0),
          foiled!,
        ]);
      },
      child: foiled,
    );
  }

  /// La nacre du 5/5 sans matière, posée comme l'holo de l'avant-première :
  /// elle ne prend que sur les clairs de l'affiche (l'affiche redessinée, ses
  /// seuls clairs en alpha), les ombres restent mates. Plus cinq étoiles
  /// nacrées, visibles dès le repos.
  Widget _nacre(ImageProvider? image) => IgnorePointer(
        child: ValueListenableBuilder<double>(
          valueListenable: _sheen,
          builder: (context, c, _) => Stack(fit: StackFit.expand, children: [
            if (image != null)
              ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (r) => LinearGradient(
                        begin: const Alignment(-1, -.5),
                        end: const Alignment(1, .5),
                        colors: AppHistoryLayout.nacreStars,
                        tileMode: TileMode.mirror,
                        transform: _Slide(c))
                    .createShader(r),
                child: Opacity(
                  opacity: AppHistoryLayout.nacreAlpha,
                  child: ColorFiltered(
                      colorFilter:
                          const ColorFilter.matrix(AppHistoryLayout.metalMask),
                      child: _picture(image)),
                ),
              ),
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (r) => LinearGradient(
                      colors: AppHistoryLayout.nacreStars,
                      tileMode: TileMode.mirror,
                      transform: _Slide(c))
                  .createShader(r),
              child: LayoutBuilder(
                builder: (context, box) => Stack(children: [
                  for (final spot in AppHistoryLayout.nacreSpots)
                    Positioned(
                      left: box.maxWidth * (spot.x - spot.size / 2),
                      top:
                          box.maxHeight * spot.y - box.maxWidth * spot.size / 2,
                      child: Icon(Icons.star_rounded,
                          size: box.maxWidth * spot.size,
                          color: AppColors.textPrimary),
                    ),
                ]),
              ),
            ),
          ]),
        ),
      );

  /// L'encre nacrée des étoiles du verso, sans matière.
  Widget _nacreInk(Widget child) => ValueListenableBuilder<double>(
        valueListenable: _sheen,
        builder: (context, c, child) => ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (r) => LinearGradient(
                  colors: AppHistoryLayout.nacreStars,
                  tileMode: TileMode.mirror,
                  transform: _Slide(c))
              .createShader(r),
          child: child,
        ),
        child: child,
      );

  /// Le grain du papier (au cinéma). À 5/5 il se fait nacré, et suit la
  /// souris, même à la maison ; sur l'or d'un jour de sortie ou d'un Oscar,
  /// il prend la dorure ; sur un César, le bronze.
  Widget _grain() {
    final seed = s.id.hashCode;
    if (!_perfect) return CustomPaint(painter: _Grain(seed));
    final gold =
        _special == SeanceSpecial.openingDay || _special == SeanceSpecial.oscar;
    // Sur la marge claire de la ressortie, le nacré pâle disparaît : on
    // le prend plus soutenu, et le grain plus marqué.
    final paper = _special == SeanceSpecial.rerelease;
    final colors = gold
        ? _foilColors
        : _special == SeanceSpecial.cesar
            ? AppHistoryLayout.prizeBronze
            : paper
                ? AppHistoryLayout.nacrePaper
                : AppHistoryLayout.nacreStars;
    return ValueListenableBuilder<double>(
      valueListenable: _sheen,
      builder: (context, c, child) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => LinearGradient(
                colors: colors, tileMode: TileMode.mirror, transform: _Slide(c))
            .createShader(r),
        child: child,
      ),
      child: CustomPaint(
          painter: _Grain(seed,
              alpha: paper
                  ? AppHistoryLayout.perfectPaperGrainAlpha
                  : AppHistoryLayout.perfectGrainAlpha,
              step: AppHistoryLayout.perfectGrainStep,
              width: AppHistoryLayout.perfectGrainWidth)),
    );
  }

  /// Le prix du titre, dessiné dans le grain (à 5/5 seulement) : discret au
  /// repos, il ressort là où passe la souris. Une ombre d'un point le détache
  /// d'une affiche claire.
  Widget _prize(SeancePrize prize) {
    final inks = switch (_special) {
      SeanceSpecial.oscar ||
      SeanceSpecial.openingDay =>
        AppHistoryLayout.prizeGold,
      SeanceSpecial.cesar => AppHistoryLayout.prizeBronze,
      _ => AppHistoryLayout.nacreStars,
    };
    final drawing = CustomPaint(painter: PrizeGrain(prize));
    return IgnorePointer(
      child: Stack(fit: StackFit.expand, children: [
        Transform.translate(
          offset: const Offset(0, AppHistoryLayout.prizeShift),
          child: CustomPaint(
              painter: PrizeGrain(prize,
                  color: AppColors.scrim
                      .withValues(alpha: AppHistoryLayout.prizeShade))),
        ),
        Opacity(
          opacity: AppHistoryLayout.prizeForce,
          child: ValueListenableBuilder<double>(
            valueListenable: _sheen,
            builder: (context, c, child) => ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (r) => LinearGradient(
                      colors: inks,
                      tileMode: TileMode.mirror,
                      transform: _Slide(c))
                  .createShader(r),
              child: child,
            ),
            child: drawing,
          ),
        ),
        if (widget.followMouse)
          ValueListenableBuilder<bool>(
            valueListenable: _lit,
            builder: (context, lit, child) => AnimatedOpacity(
              opacity: lit ? AppHistoryLayout.prizeLit : 0,
              duration: AppDurations.hover,
              child: child,
            ),
            child: ValueListenableBuilder<Offset>(
              valueListenable: _light,
              builder: (context, at, child) => ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (r) => RadialGradient(
                  center: Alignment(at.dx * 2 - 1, at.dy * 2 - 1),
                  radius: AppHistoryLayout.prizeLitRadius,
                  colors: [
                    AppColors.textPrimary,
                    AppColors.textPrimary.withValues(alpha: 0),
                  ],
                ).createShader(r),
                child: child,
              ),
              child: drawing,
            ),
          ),
      ]),
    );
  }

  /// L'encre holographique : l'arc-en-ciel glisse avec la souris.
  Widget _holo(Widget child) => ValueListenableBuilder<double>(
        valueListenable: _sheen,
        builder: (context, c, child) => ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (r) => LinearGradient(
                  colors: AppHistoryLayout.holoInk,
                  tileMode: TileMode.mirror,
                  transform: _Slide(c))
              .createShader(r),
          child: child,
        ),
        child: child,
      );

  /// L'encre du verso selon la matière.
  Widget _ink(Widget child) => switch (_special) {
        SeanceSpecial.preview => _holo(child),
        SeanceSpecial.openingDay ||
        SeanceSpecial.oscar ||
        SeanceSpecial.palme ||
        SeanceSpecial.cesar =>
          _foil(child),
        _ => child,
      };

  /// Le voile sombre sous un texte posé sur l'image.
  Widget _scrim({double height = .6, double alpha = .85}) => Align(
        alignment: Alignment.bottomCenter,
        child: FractionallySizedBox(
          heightFactor: height,
          widthFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.scrim.withValues(alpha: 0),
                  AppColors.scrim.withValues(alpha: alpha),
                ],
              ),
            ),
          ),
        ),
      );

  /// La citation, posée sur l'affiche : une ombre légère, jamais de voile ;
  /// l'encre suit la matière du ticket. Elle se tient dans ce que les
  /// autres éléments du recto laissent libre (la flèche en haut, le talon et
  /// le titre frappé de la matière en bas) ; sa hauteur y est réglée.
  Widget _quoteBlock(Size size, double cut) {
    final quote = s.quote;
    final words = quote?.text.trim() ?? '';
    if (quote == null || words.isEmpty) return const SizedBox.shrink();
    final top = AppHistoryLayout.flipInset * 2 + AppHistoryLayout.flipButton;
    final foot = switch (_special) {
      SeanceSpecial.openingDay => AppHistoryLayout.quoteFootLogo,
      SeanceSpecial.oscar ||
      SeanceSpecial.palme ||
      SeanceSpecial.cesar =>
        AppHistoryLayout.quoteFootOscar,
      SeanceSpecial.rerelease => AppHistoryLayout.quoteFootPrint,
      SeanceSpecial.seriesFinale ||
      SeanceSpecial.seasonFinale =>
        s.awards == null
            ? AppHistoryLayout.quoteFootSeasons
            : AppHistoryLayout.quoteFootAwarded,
      _ => 0.0,
    };
    final bottom = size.height - cut + size.height * foot + AppSpacing.sm;
    final side = AppHistoryLayout.versoInset * 1.4;
    final shadows = [
      Shadow(
          color: AppColors.scrim.withValues(alpha: .6),
          blurRadius: 6,
          offset: const Offset(0, 1)),
      Shadow(color: AppColors.scrim.withValues(alpha: .35), blurRadius: 18),
    ];
    final base = size.height * AppHistoryLayout.quoteFont * quote.size;
    final style = switch (quote.font) {
      QuoteFont.inter => AppTypography.body.copyWith(
          fontSize: base,
          height: 1.2,
          fontWeight: FontWeight.w600,
          fontVariations: const [FontVariation('wght', 600)]),
      // Plus étroite, donc plus grande à corps égal.
      QuoteFont.condensed => TextStyle(
          fontFamily: 'BarlowCondensed',
          fontSize: base * 1.3,
          height: 1.05,
          letterSpacing: base * .04,
          fontWeight: FontWeight.w700),
      QuoteFont.rubik => TextStyle(
          fontFamily: 'Rubik',
          fontSize: base,
          height: 1.2,
          fontWeight: FontWeight.w600,
          fontVariations: const [FontVariation('wght', 600)]),
      QuoteFont.openSans => TextStyle(
          fontFamily: 'OpenSans',
          fontSize: base,
          height: 1.22,
          fontWeight: FontWeight.w600),
      QuoteFont.italic => TextStyle(
          fontFamily: 'OpenSans',
          fontSize: base * 1.05,
          height: 1.22,
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w600),
    };
    final shown =
        quote.font == QuoteFont.condensed ? words.toUpperCase() : words;
    final text = '« $shown »';
    // La citation s'aligne du côté où on la place.
    final x = quote.x.clamp(0.0, 1.0);
    final align = x < .34
        ? TextAlign.left
        : x > .66
            ? TextAlign.right
            : TextAlign.center;
    final across = switch (align) {
      TextAlign.left => CrossAxisAlignment.start,
      TextAlign.right => CrossAxisAlignment.end,
      _ => CrossAxisAlignment.center,
    };
    Widget line(String value, TextStyle style, {int? lines}) => Text(value,
        maxLines: lines,
        textAlign: align,
        overflow: lines == null ? null : TextOverflow.ellipsis,
        style: style);
    final by = widget.quoteBy;
    final byStyle = _label(alpha: .85);
    // L'ombre est dessinée à part, sous l'encre : le shader de l'encre
    // ne la teinterait pas.
    return Positioned(
      left: side,
      right: side,
      top: top,
      bottom: bottom,
      child: IgnorePointer(
        child: Align(
          alignment: Alignment(x * 2 - 1, quote.y.clamp(0.0, 1.0) * 2 - 1),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: across,
              children: [
                Stack(children: [
                  line(
                      text,
                      style.copyWith(
                          color: const Color(0x00000000), shadows: shadows),
                      lines: AppHistoryLayout.quoteLines),
                  _ink(line(text, style.copyWith(color: AppColors.textPrimary),
                      lines: AppHistoryLayout.quoteLines)),
                ]),
                if (by != null && by.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(by.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: byStyle.copyWith(shadows: shadows)),
                ],
              ]),
        ),
      ),
    );
  }

  /// La ligne gravée d'un prix, dans son métal ; elle se resserre plutôt que
  /// de se couper.
  Widget _awardLine(String line, {double spacing = .12}) => FittedBox(
        fit: BoxFit.scaleDown,
        child: _foil(
            Text(line.toUpperCase(),
                maxLines: 1,
                style: _label(alpha: 1).copyWith(
                    letterSpacing: _m.label * spacing,
                    fontWeight: FontWeight.w700,
                    fontVariations: const [FontVariation('wght', 700)])),
            relief: true),
      );

  /// Le bas du recto, au-dessus des dents du cinéma.
  Widget _rectoFoot(Widget child) => Positioned(
        left: AppHistoryLayout.versoInset * 1.4,
        right: AppHistoryLayout.versoInset * 1.4,
        bottom: AppHistoryLayout.versoInset * 1.6 +
            (_cinema ? AppHistoryLayout.toothHeight : 0),
        child: child,
      );

  TextStyle get _rectoTitle => AppTypography.cardTitle.copyWith(
      fontSize: AppHistoryLayout.versoTitle * 1.25,
      height: 1.1,
      letterSpacing: AppHistoryLayout.versoTitle * .06,
      fontWeight: FontWeight.w800,
      fontVariations: const [FontVariation('wght', 800)],
      color: AppColors.textPrimary);

  /// Le recto : l'affiche, et la matière de la séance dans l'affiche
  /// même.
  Widget _recto(ImageProvider? image) {
    final picture = image != null ? _picture(image) : _rectoFallback();
    switch (_special) {
      case SeanceSpecial.preview:
        // L'affiche sur métal : l'arc-en-ciel ne prend que sur ses clairs
        // (l'affiche redessinée, ses seuls clairs en alpha) ; les ombres
        // restent mates.
        if (image == null) return picture;
        return Stack(fit: StackFit.expand, children: [
          picture,
          ValueListenableBuilder<double>(
            valueListenable: _sheen,
            builder: (context, c, child) => ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (r) => LinearGradient(
                      begin: const Alignment(-1, -.5),
                      end: const Alignment(1, .5),
                      colors: _perfect
                          ? AppHistoryLayout.metalGold
                          : AppHistoryLayout.metal,
                      tileMode: TileMode.mirror,
                      transform: _Slide(c))
                  .createShader(r),
              child: child,
            ),
            child: Opacity(
              opacity: AppHistoryLayout.metalAlpha,
              child: ColorFiltered(
                  colorFilter:
                      const ColorFilter.matrix(AppHistoryLayout.metalMask),
                  child: _picture(image)),
            ),
          ),
        ]);
      case SeanceSpecial.openingDay:
        final logo = widget.logo;
        final written = Text(seanceTitle(s.event).toUpperCase(),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _rectoTitle);
        return Stack(fit: StackFit.expand, children: [
          picture,
          _scrim(),
          _rectoFoot(_foil(
              logo != null
                  ? SizedBox(
                      height: widget.size.height * AppHistoryLayout.logoHeight,
                      child: Image(
                          image: logo,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                          errorBuilder: (_, __, ___) => Center(child: written)))
                  : written,
              relief: true)),
        ]);
      case SeanceSpecial.oscar || SeanceSpecial.palme || SeanceSpecial.cesar:
        return Stack(fit: StackFit.expand, children: [
          picture,
          _scrim(),
          _rectoFoot(Center(
            child: _awardLine(s.specialDetail ?? 'Meilleur film',
                spacing: s.prizes.length > 1 || _special == SeanceSpecial.cesar
                    ? .12
                    : .32),
          )),
        ]);
      case SeanceSpecial.rerelease:
        return _print(image);
      case SeanceSpecial.seriesFinale || SeanceSpecial.seasonFinale:
        return _seasons(picture);
      default:
        if (_special != null || !_perfect) return picture;
        return Stack(fit: StackFit.expand, children: [
          picture,
          // Le voile sous les étoiles du talon (le numéro rond a le sien).
          if (_round == null) IgnorePointer(child: _scrim()),
          _nacre(image),
        ]);
    }
  }

  /// La ressortie : un tirage refait à neuf. Marge blanche nette, filet fin,
  /// affiche en couleurs sous un pelliculage brillant dont le reflet suit
  /// la souris.
  Widget _print(ImageProvider? image) {
    const margin = AppHistoryLayout.printMargin;
    final tooth = _cinema ? AppHistoryLayout.toothHeight : 0.0;
    final gloss =
        _perfect ? AppHistoryLayout.goldVeil : AppHistoryLayout.printGloss;
    // L'affiche s'arrête au-dessus des encoches de la perforation : sinon
    // leur arrondi mord sur son coin, entre le bord du ticket et le sien.
    final cut = versoCut(widget.size, torn: _cinema);
    final posterBottom = math.max(
        AppHistoryLayout.printFoot + tooth,
        widget.size.height -
            cut +
            AppHistoryLayout.notch +
            AppHistoryLayout.printNotchGap);
    return ColoredBox(
      color:
          _perfect ? AppHistoryLayout.goldPaper : AppHistoryLayout.printPaper,
      child: Stack(children: [
        Positioned(
          left: margin,
          right: margin,
          top: margin,
          bottom: posterBottom,
          child: Stack(fit: StackFit.expand, children: [
            image != null ? _picture(image) : ColoredBox(color: widget.tint),
            ValueListenableBuilder<double>(
              valueListenable: _sheen,
              builder: (context, c, _) => DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment(-2.2 + c * 3.4, -1),
                    end: Alignment(-0.6 + c * 3.4, 1),
                    colors: [
                      gloss.withValues(alpha: 0),
                      gloss.withValues(alpha: AppHistoryLayout.printGlossAlpha),
                      gloss.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            // Le filet fin qui sépare l'image de la marge.
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                    color: AppHistoryLayout.printInk.withValues(alpha: .16)),
              ),
            ),
          ]),
        ),
        Positioned(
          left: margin + 2,
          right: margin,
          bottom: margin * .9 + tooth,
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('RESSORTIE · ${s.event.at.year}',
                    style: _label(alpha: 1)
                        .copyWith(color: AppHistoryLayout.printInkSoft)),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                    [
                      seanceTitle(s.event),
                      if (s.event.year != null) '${s.event.year}',
                    ].join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body.copyWith(
                        fontSize: AppHistoryLayout.versoValue + 1.5,
                        fontWeight: FontWeight.w600,
                        fontVariations: const [FontVariation('wght', 600)],
                        color: AppHistoryLayout.printInk)),
              ]),
        ),
      ]),
    );
  }

  /// La fin de série : l'affiche de chaque saison côte à côte ; la fin
  /// d'une saison : son affiche en plein cadre. Dans les deux cas, la carte
  /// à poinçons (un rond par saison) et le titre de la série.
  Widget _seasons(Widget picture) {
    final finale = _special == SeanceSpecial.seriesFinale;
    final posters = widget.seasonPosters;
    final info = widget.seasonEnd;
    final Widget base;
    if (!finale && posters.isNotEmpty) {
      base =
          Image(image: posters.first, fit: BoxFit.cover, gaplessPlayback: true);
    } else if (posters.length < 2) {
      base = picture;
    } else {
      base = ValueListenableBuilder<double>(
        valueListenable: _sheen,
        // À 5/5, un filet d'or sépare les saisons (il suit la souris).
        builder: (context, c, child) => DecoratedBox(
          decoration: _perfect
              ? BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: _foilColors,
                      stops: foilStops(c)))
              : const BoxDecoration(color: AppColors.background),
          child: child,
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, poster) in posters.indexed) ...[
            if (i > 0)
              SizedBox(
                  width: AppHistoryLayout.seasonGap * (_perfect ? 1.5 : 1)),
            Expanded(
                child: Image(
                    image: poster, fit: BoxFit.cover, gaplessPlayback: true)),
          ],
        ]),
      );
    }
    // La grande ligne est le titre de l'épisode : c'est lui qui change d'un
    // ticket à l'autre (l'affiche porte déjà le logo de la série, qui
    // reste au verso).
    final headline =
        s.event.title.isNotEmpty ? s.event.title : (s.event.seriesTitle ?? '');
    final label = finale
        ? 'FIN DE SÉRIE'
        : 'FIN DE LA SAISON ${info?.season ?? s.event.season ?? ''}';
    return Stack(fit: StackFit.expand, children: [
      base,
      // Les tranches de la fin de série coupent les logos des affiches : un
      // voile en haut les éteint.
      if (finale && posters.length > 1)
        Align(
          alignment: Alignment.topCenter,
          child: FractionallySizedBox(
            heightFactor: .34,
            widthFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.scrim.withValues(alpha: .6),
                    AppColors.scrim.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
      _scrim(height: .5, alpha: .94),
      _rectoFoot(Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (info != null) ...[
              _punchCard(info, finale),
              const SizedBox(height: AppSpacing.sm),
            ],
            Text(label,
                style: _label(alpha: 1)
                    .copyWith(fontSize: _m.label * 1.3, height: 1.2)),
            const SizedBox(height: AppSpacing.xxs),
            Text(headline,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _rectoTitle),
            if (s.awards case final awards?) ...[
              const SizedBox(height: AppSpacing.xs),
              _awardLine(awards),
            ],
          ])),
    ]);
  }

  /// La carte à poinçons : un rond par saison ; ceux des saisons vues sont
  /// percés. À la fin de la série, tous le sont, cerclés d'or.
  Widget _punchCard(SeasonEndInfo info, bool finale) {
    final size = _m.label * AppHistoryLayout.cardDot;
    final done = finale ? info.seasons : info.season;
    return Wrap(
      spacing: size * AppHistoryLayout.cardGap,
      runSpacing: size * AppHistoryLayout.cardGap,
      children: [
        for (var i = 0; i < info.seasons; i++)
          // La saison primée aux Emmy : un rond plein, en or.
          if (i < done && info.awarded.contains(i + 1))
            _foil(
                Container(
                  width: size,
                  height: size,
                  decoration: const BoxDecoration(
                      shape: BoxShape.circle, color: AppColors.textPrimary),
                ),
                gold: true)
          else
            // Un rond percé laisse voir le fond du ticket : sur un voile sombre
            // il faut un liseré clair pour qu'on le lise, plus fort que le
            // trait léger des saisons qui restent.
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < done ? AppColors.background : null,
                border: Border.all(
                    width: i < done && finale ? 1.5 : 1,
                    color: i < done
                        ? (finale
                            ? _foilColors[1]
                            : AppColors.textPrimary.withValues(alpha: .55))
                        : AppColors.textPrimary.withValues(alpha: .2)),
              ),
            ),
      ],
    );
  }

  /// Le numéro rond, frappé en grand et en dorure sur le recto : « N° »
  /// en petit devant, sur une ligne (le talon), ou au-dessus.
  Widget _roundMark(int n, {bool inline = false}) {
    final label = _foil(
        Text('N°', style: _label().copyWith(color: AppColors.textPrimary)),
        gold: true);
    final number = _foil(
        Text(n.toString().padLeft(4, '0'),
            style: AppTypography.cardTitle.copyWith(
                fontSize: AppHistoryLayout.roundSize,
                height: 1,
                letterSpacing: AppHistoryLayout.roundSize * .04,
                fontWeight: FontWeight.w800,
                fontVariations: const [FontVariation('wght', 800)],
                color: AppColors.textPrimary)),
        gold: true);
    return inline
        ? Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
                Padding(
                    padding: const EdgeInsets.only(
                        right: AppSpacing.xxs, bottom: AppSpacing.xxs),
                    child: label),
                number,
              ])
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [label, number]);
  }

  /// Le recto porte déjà, en bas, ce qu'y frappe sa matière.
  bool get _rectoFootTaken => switch (_special) {
        SeanceSpecial.openingDay ||
        SeanceSpecial.oscar ||
        SeanceSpecial.palme ||
        SeanceSpecial.cesar ||
        SeanceSpecial.rerelease ||
        SeanceSpecial.seasonFinale ||
        SeanceSpecial.seriesFinale =>
          true,
        _ => false,
      };

  TicketMetrics get _m => switch (widget.layout) {
        TicketLayout.recto || TicketLayout.verso => AppHistoryLayout.verso,
        TicketLayout.reader => AppHistoryLayout.reader,
        TicketLayout.story => AppHistoryLayout.story,
        TicketLayout.letter => AppHistoryLayout.letter,
      };

  /// Le verre : la teinte du film, éteinte ailleurs ou en métal.
  Widget _glass() {
    final hsl = HSLColor.fromColor(widget.tint);
    final saturation = switch ((_special, s.venue)) {
      (SeanceSpecial.openingDay, _) => AppHistoryLayout.satinSaturation,
      (SeanceSpecial.rerelease || SeanceSpecial.classic, _) =>
        AppHistoryLayout.satinSaturation * 1.5,
      (_, SeanceVenue.elsewhere) => AppHistoryLayout.satinSaturation,
      _ => math.min(hsl.saturation, AppHistoryLayout.glassSaturation),
    };
    final lift = _special == SeanceSpecial.openingDay ? .08 : 0.0;
    final paper = _cinema ? .1 : 0.0;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            for (final (i, l) in AppHistoryLayout.glassLightness.indexed)
              HSLColor.fromAHSL(
                      (AppHistoryLayout.glassAlpha[i] + paper).clamp(0, 1),
                      hsl.hue,
                      saturation,
                      (l + lift).clamp(0, 1))
                  .toColor(),
          ],
          stops: const [0, .55, 1],
        ),
      ),
    );
  }

  Widget _picture(ImageProvider image, {BoxFit fit = BoxFit.cover}) {
    Widget picture = Image(
        image: image,
        fit: fit,
        alignment: widget.imageAlignment,
        gaplessPlayback: true);
    return picture;
  }

  TextStyle _label({double alpha = .7}) => AppTypography.meta.copyWith(
      fontSize: _m.label,
      height: 1.2,
      letterSpacing: _m.label * .2,
      fontWeight: FontWeight.w500,
      fontVariations: const [FontVariation('wght', 500)],
      color: AppColors.textPrimary.withValues(alpha: alpha));

  Widget _mark() {
    final text = switch (s.venue) {
      SeanceVenue.home => 'KINOS',
      SeanceVenue.cinema => s.format == null
          ? 'AU CINÉMA'
          : 'AU CINÉMA · ${s.format!.label.toUpperCase()}',
      SeanceVenue.elsewhere => 'AILLEURS',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _cinema ? null : AppColors.scrim.withValues(alpha: .55),
        borderRadius: AppRadii.controlBorder,
        border: Border.all(
            color:
                AppColors.textPrimary.withValues(alpha: _cinema ? .55 : .18)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xs, vertical: AppSpacing.xxs),
        child: Text(text, style: _label(alpha: 1)),
      ),
    );
  }

  Widget _date({double? size}) {
    final (day, month) = ticketDate(s.event);
    final base = AppTypography.body.copyWith(
        fontSize: size ?? _m.date,
        height: 1,
        letterSpacing: -(size ?? _m.date) * .02,
        color: AppColors.textPrimary);
    return Text.rich(
      TextSpan(children: [
        if (day.isNotEmpty)
          TextSpan(
              text: month.isEmpty ? day : '$day ',
              style: base.copyWith(
                  fontWeight: FontWeight.w700,
                  fontVariations: const [FontVariation('wght', 700)])),
        if (month.isNotEmpty)
          TextSpan(
              text: month,
              style: base.copyWith(
                  fontWeight: FontWeight.w300,
                  fontVariations: const [FontVariation('wght', 300)])),
      ]),
      maxLines: 1,
      overflow: TextOverflow.fade,
      softWrap: false,
    );
  }

  /// « MER. · 21:04 », ou le nom de la séance spéciale.
  String _topLabel() {
    if (_special != null && _special != SeanceSpecial.classic) {
      return _special!.label.toUpperCase();
    }
    final day = s.event.knowsDay
        ? DateFormat('EEE', 'fr').format(s.event.at).toUpperCase()
        : '';
    final time = s.timed ? DateFormat('HH:mm').format(s.time!) : '';
    return [day, time].where((t) => t.isNotEmpty).join(' · ');
  }

  String? get _tag {
    if (s.rewatch) return s.number > 1 ? 'Revu · ${s.number}ᵉ' : 'Revu';
    if (!s.event.isMovie) return 'Épisode';
    if (_special == SeanceSpecial.classic) return 'Classique';
    return null;
  }

  Widget _chip(String text) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: AppRadii.controlBorder,
          border:
              Border.all(color: AppColors.textPrimary.withValues(alpha: .35)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs, vertical: 2),
          child: Text(text.toUpperCase(), style: _label(alpha: 1)),
        ),
      );

  Widget _stars({double? size}) {
    final rating = s.rating;
    if (rating == null || rating == 0) {
      return Text('sans note',
          style: AppTypography.meta.copyWith(
              fontSize: _m.label + 1,
              color: AppColors.textPrimary.withValues(alpha: .6)));
    }
    if (_perfect) return _perfectStars(rating, size ?? _m.stars);
    // Une séance spéciale : les étoiles dans l'encre de sa matière ;
    // sinon, aux couleurs de l'affiche.
    final inked = switch (_special) {
      SeanceSpecial.preview ||
      SeanceSpecial.openingDay ||
      SeanceSpecial.oscar ||
      SeanceSpecial.palme ||
      SeanceSpecial.cesar ||
      SeanceSpecial.rerelease =>
        true,
      _ => false,
    };
    if (inked) return _ink(StarRow(value: rating, size: size ?? _m.stars));
    return StarRow(value: rating, size: size ?? _m.stars, colors: _starColors);
  }

  /// 5/5 : les cinq étoiles plus grandes, dans l'encre du modificateur de la
  /// matière (nacre sans matière, holo champagne, or au reflet du film), et
  /// leur halo.
  Widget _perfectStars(int rating, double size) {
    Widget ink(Widget child) => switch (_special) {
          null => _nacreInk(child),
          SeanceSpecial.preview => _holo(child),
          _ => _foil(child),
        };
    final row =
        StarRow(value: rating, size: size * AppHistoryLayout.perfectStars);
    return Stack(clipBehavior: Clip.none, children: [
      Positioned.fill(
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(
              sigmaX: AppHistoryLayout.perfectGlowBlur,
              sigmaY: AppHistoryLayout.perfectGlowBlur),
          child: Opacity(
              opacity: AppHistoryLayout.perfectGlowAlpha, child: ink(row)),
        ),
      ),
      ink(row),
    ]);
  }

  /// Les étoiles aux couleurs de l'affiche, de gauche à droite, éclaircies
  /// pour ne pas passer pour des étoiles vides ; blanches sans couleurs.
  List<Color>? get _starColors {
    final zones = [...widget.zones]..sort((a, b) => a.x.compareTo(b.x));
    if (zones.isEmpty) return null;
    return [
      for (var i = 0; i < 5; i++)
        () {
          final hsl = HSLColor.fromColor(
              zones[(i * zones.length / 5).floor().clamp(0, zones.length - 1)]
                  .color);
          return hsl
              .withLightness(
                  math.max(hsl.lightness, AppHistoryLayout.starLightness))
              .withSaturation(
                  math.min(hsl.saturation, AppHistoryLayout.starSaturation))
              .toColor();
        }(),
    ];
  }

  /// La note ou la critique viennent de Letterboxd.
  bool get _letterboxd =>
      (widget.review != null && widget.review!.isNotEmpty) ||
      (widget.showStars && s.rating != null && _source == 'Note Letterboxd');

  String get _source {
    if (s.review != null) return 'Note Letterboxd';
    return s.event.sources.contains(ViewingSource.kinos)
        ? 'Note Kinos'
        : s.event.sources.contains(ViewingSource.letterboxd)
            ? 'Note Letterboxd'
            : '';
  }

  TextStyle get _reviewStyle => AppTypography.body.copyWith(
      fontSize: _m.review,
      height: 1.5,
      fontWeight: FontWeight.w300,
      fontVariations: const [FontVariation('wght', 340)],
      color:
          AppColors.textPrimary.withValues(alpha: AppHistoryLayout.quoteAlpha));

  /// Une critique courte grandit jusqu'à remplir sa case (le partage),
  /// comme une citation en exergue, sans dépasser
  /// [AppHistoryLayout.reviewGrowth] fois sa taille.
  Widget _filledReview(BuildContext context, String text, BoxConstraints room) {
    final quoted = '« $text »';
    final scaler = MediaQuery.textScalerOf(context);
    // Le plus long mot : jamais coupé en deux, quelle que soit la taille.
    final longest = quoted
        .split(RegExp(r'\s+'))
        .reduce((a, b) => b.length > a.length ? b : a);
    bool fits(double size) {
      final style = _reviewStyle.copyWith(fontSize: size);
      final word = TextPainter(
          text: TextSpan(text: longest, style: style),
          textDirection: ui.TextDirection.ltr,
          textScaler: scaler)
        ..layout();
      final wordFits = word.width <= room.maxWidth;
      word.dispose();
      if (!wordFits) return false;
      final painter = TextPainter(
          text: TextSpan(text: quoted, style: style),
          textDirection: ui.TextDirection.ltr,
          textScaler: scaler)
        ..layout(maxWidth: room.maxWidth);
      final ok = painter.height <= room.maxHeight;
      painter.dispose();
      return ok;
    }

    var low = _m.review;
    var high = _m.review * AppHistoryLayout.reviewGrowth;
    if (fits(high)) {
      low = high;
    } else {
      for (var i = 0; i < 10; i++) {
        final mid = (low + high) / 2;
        fits(mid) ? low = mid : high = mid;
      }
    }
    final grown = low > _m.review * 1.15;
    final whole = fits(low);
    return Text(quoted,
        overflow: whole ? null : TextOverflow.ellipsis,
        maxLines: whole ? null : 1,
        style: _reviewStyle.copyWith(
            fontSize: low,
            height: grown ? 1.25 : 1.5,
            fontWeight: grown ? FontWeight.w400 : null,
            fontVariations: grown ? const [FontVariation('wght', 420)] : null));
  }

  Widget _review(String text, {int? maxLines}) => Text(
        '« $text »',
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: _reviewStyle,
      );

  /// Le talon d'un ticket vertical.
  Widget _stub() {
    final story = widget.layout == TicketLayout.story;
    final tag = _tag;
    final review = widget.review;
    final title = Text(seanceTitle(s.event),
        maxLines: story ? 2 : 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.cardTitle.copyWith(
            fontSize: _m.title, height: 1.2, color: AppColors.textPrimary));
    final stars = widget.showStars
        ? Row(children: [
            _stars(size: widget.bigStars ? AppHistoryLayout.bigStars : null),
            const SizedBox(width: AppSpacing.xs),
            // La source se lit au pied du billet (story) ; le compact n'a
            // pas la place.
          ])
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
              child: Text(_topLabel(),
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: _label(alpha: _special != null ? 1 : .7))),
          if (tag != null) _chip(tag),
        ]),
        SizedBox(height: _m.gap),
        _date(),
        SizedBox(height: _m.gap),
        title,
        if (stars != null) ...[SizedBox(height: _m.gap), stars],
        // « Jour de sortie · le jour de la sortie » ne dirait rien de plus.
        if (story &&
            _special != null &&
            _special != SeanceSpecial.openingDay &&
            s.specialDetail != null) ...[
          SizedBox(height: _m.gap * 1.4),
          Text(
              (_special!.isPrize
                      ? s.specialDetail!
                      : '${_special!.label} · ${s.specialDetail}')
                  .toUpperCase(),
              style: _label(alpha: 1)),
        ],
        if (story && review != null && review.isNotEmpty) ...[
          SizedBox(height: _m.gap * 1.4),
          Expanded(
            child: LayoutBuilder(builder: (context, c) {
              // Autant de lignes que la place en tient, mesurées.
              final line = TextPainter(
                  text: TextSpan(text: 'A', style: _reviewStyle),
                  textDirection: ui.TextDirection.ltr,
                  textScaler: MediaQuery.textScalerOf(context))
                ..layout();
              final lines =
                  math.max(1, (c.maxHeight / line.height + .05).floor());
              line.dispose();
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _review(review, maxLines: lines),
                  ]);
            }),
          ),
        ] else if (story)
          const Spacer(),
        if (story) ...[
          // Le pied du billet, à part : un filet, puis ses mentions.
          SizedBox(height: _m.gap * AppHistoryLayout.storyFootGap),
          Container(
              height: 1,
              color: AppColors.textPrimary
                  .withValues(alpha: AppHistoryLayout.storyRuleAlpha)),
          SizedBox(height: _m.gap),
          Row(children: [
            Expanded(
              child: Text(
                  [
                    _cinema
                        ? 'ADMIT ONE'
                        : s.venue == SeanceVenue.home
                            ? 'À LA MAISON'
                            : 'KINOS',
                    // D'où viennent la note et la critique : une fois, ici.
                    if (_letterboxd) 'LETTERBOXD',
                  ].join('  ·  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _label()),
            ),
            if (widget.serial != null)
              Text(widget.serial!,
                  style: _label().copyWith(letterSpacing: _m.label * .12)),
          ]),
        ],
      ],
    );
  }

  /// Le ticket d'une longue critique : la vignette, puis le texte.
  List<Widget> _letter() {
    final poster = AppHistoryLayout.letterPoster;
    final review = widget.review ?? '';
    return [
      Positioned(
        left: _m.inset,
        right: _m.inset,
        top: _m.inset,
        height: widget.cut - _m.inset * 1.5,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius:
                BorderRadius.circular(AppHistoryLayout.windowRadius / 2),
            child: SizedBox.fromSize(
                size: poster,
                child: widget.image == null
                    ? const SizedBox.shrink()
                    : _picture(widget.image!)),
          ),
          SizedBox(width: _m.inset),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  [
                    if (_special != null) _special!.label.toUpperCase(),
                    if (widget.showPlace) s.venue.label.toUpperCase(),
                  ].join(' · '),
                  style: _label()),
              SizedBox(height: _m.gap / 2),
              Text(seanceTitle(s.event),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardTitle.copyWith(
                      fontSize: _m.title,
                      height: 1.2,
                      color: AppColors.textPrimary)),
              SizedBox(height: _m.gap / 2),
              _date(),
              if (widget.showStars) ...[
                SizedBox(height: _m.gap / 2),
                _stars(),
              ],
            ]),
          ),
        ]),
      ),
      Positioned(
        left: _m.inset,
        right: _m.inset,
        top: widget.cut + _m.inset,
        bottom: _m.inset * 3.5,
        child: LayoutBuilder(builder: (context, c) {
          final long = review.length > AppHistoryLayout.storyVeryLongReview;
          final size = long ? _m.review * .9 : _m.review;
          final lines = math.max(1, (c.maxHeight / (size * 1.55)).floor());
          return Text('« $review »',
              maxLines: lines,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body.copyWith(
                  fontSize: size,
                  height: 1.55,
                  color: AppColors.textPrimary.withValues(alpha: .92)));
        }),
      ),
      Positioned(
        left: _m.inset,
        right: _m.inset,
        bottom: _m.inset,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Text('CRITIQUE · LETTERBOXD', style: _label()),
            const Spacer(),
            if (widget.serial != null) Text(widget.serial!, style: _label()),
          ]),
        ]),
      ),
    ];
  }

  /// Le panneau de lecture : les infos du verso en colonne à gauche, la
  /// critique entière à droite, qui défile (barre visible).
  List<Widget> _reader() {
    final m = _m;
    final rule = AppColors.textPrimary
        .withValues(alpha: AppHistoryLayout.versoRuleAlpha);
    final value = AppTypography.body
        .copyWith(fontSize: m.date, height: 1.35, color: AppColors.textPrimary);
    final e = s.event;
    final title = e.isMovie ? e.title : (e.seriesTitle ?? e.title);
    final original = _endLine ??
        (e.isMovie
            ? (widget.originalTitle?.trim() ?? '')
            : [
                if (e.season != null && e.episode != null)
                  'S${e.season} · É${e.episode}',
                if (e.seriesTitle != null && e.title.isNotEmpty) e.title,
              ].join(' · '));
    final showOriginal =
        original.isNotEmpty && original.toLowerCase() != title.toLowerCase();
    final place = [
      for (final (label, v) in _cells())
        if (v != null) label == 'Lieu' ? v : '$label $v',
    ].join(' · ');
    Widget line() => Container(height: 1, color: rule);
    Widget cell(String label, Widget child) => Padding(
          padding: EdgeInsets.symmetric(vertical: m.gap * .8),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label.toUpperCase(), style: _label(alpha: .65)),
                const SizedBox(height: AppSpacing.xxs),
                child,
              ]),
        );
    Widget text(String t, {int lines = 1}) =>
        Text(t, maxLines: lines, overflow: TextOverflow.ellipsis, style: value);
    final review = widget.review ?? '';
    final infos = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
              child: Text(_versoHead(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _label(alpha: _special != null ? 1 : .85))),
          if (widget.serial != null)
            Text(widget.serial!, style: _label(alpha: .85)),
        ]),
        SizedBox(height: m.gap * 1.5),
        Text(title.toUpperCase(),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.cardTitle.copyWith(
                fontSize: m.title,
                height: 1.1,
                letterSpacing: m.title * .06,
                fontWeight: FontWeight.w700,
                fontVariations: const [FontVariation('wght', 700)],
                color: AppColors.textPrimary)),
        SizedBox(height: m.gap * .5),
        Text(
            [
              if (showOriginal) original,
              if (e.year != null) '${e.year}',
            ].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: value.copyWith(
                color: AppColors.textPrimary.withValues(alpha: .75))),
        SizedBox(height: m.gap),
        line(),
        cell('Séance', text(_seanceFull(), lines: 3)),
        if (place.isNotEmpty) ...[line(), cell('Lieu', text(place, lines: 2))],
        if (widget.showStars) ...[
          line(),
          cell('Note', Row(children: [_stars(size: m.stars)])),
        ],
        if (s.awards case final awards?) ...[
          line(),
          cell('Prix', text(awards, lines: 2)),
        ],
        if (_directors.isNotEmpty) ...[
          line(),
          cell('Réalisation', text(_directors.join(', '))),
        ],
        if (_studios.isNotEmpty) ...[
          line(),
          cell('Chaîne', text(_studios.join(', '))),
        ],
        if (_cast.isNotEmpty) ...[
          line(),
          cell('Avec', text(_cast.join(', '), lines: 2)),
        ],
      ],
    );
    final scroll = widget.reviewScroll;
    return [
      Positioned.fill(
        child: Padding(
          padding: EdgeInsets.all(m.inset),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width:
                  widget.size.width * AppHistoryLayout.readerColumn - m.inset,
              child: ClipRect(
                  child: SingleChildScrollView(
                      physics: const NeverScrollableScrollPhysics(),
                      child: infos)),
            ),
            SizedBox(width: m.inset),
            Container(width: 1, color: rule),
            SizedBox(width: m.inset),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('CRITIQUE', style: _label(alpha: .65)),
                    SizedBox(height: m.gap),
                    Expanded(
                      child: Scrollbar(
                        controller: scroll,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: scroll,
                          padding: EdgeInsets.only(right: m.inset),
                          child: Text(review,
                              style: _reviewStyle.copyWith(height: 1.55)),
                        ),
                      ),
                    ),
                  ]),
            ),
          ]),
        ),
      ),
    ];
  }

  /// Le recto sans affiche : la teinte, et le titre en grand.
  Widget _rectoFallback() => ColoredBox(
        color: widget.tint,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Text(seanceTitle(s.event).toUpperCase(),
                textAlign: TextAlign.center,
                style: AppTypography.cardTitle.copyWith(
                    fontSize: AppHistoryLayout.versoTitle * 1.6,
                    letterSpacing: AppHistoryLayout.versoTitle * .16,
                    color: AppColors.textPrimary)),
          ),
        ),
      );

  /// La date de la séance, en clair : « mar. 15 déc. 2026 · 21:04 ».
  /// Une fin de saison ou de série : le verso parle de la série.
  SeasonEndInfo? get _end => widget.seasonEnd;
  String? get _endLine =>
      _end?.line(finale: _special == SeanceSpecial.seriesFinale);
  List<String> get _directors => _end != null ? const [] : s.event.directors;
  List<String> get _studios => _end?.studios ?? const [];
  List<String> get _cast => _end?.cast ?? s.event.cast;

  /// La ligne Séance : la date ; pour une fin de saison, l'épisode dessous.
  String _seanceFull() => _end == null
      ? _seanceLine()
      : [
          _seanceLine(),
          [
            if (s.event.season != null && s.event.episode != null)
              'S${s.event.season} · É${s.event.episode}',
            if (s.event.title.isNotEmpty) s.event.title,
          ].join(' · '),
        ].join('\n');

  String _seanceLine() {
    final at = s.event.at;
    final date = switch (s.event.precision) {
      DatePrecision.day => DateFormat('EEE d MMM y', 'fr').format(at),
      DatePrecision.month => DateFormat('MMMM y', 'fr').format(at),
      DatePrecision.year => '${at.year}',
      DatePrecision.marked => 'Date inconnue',
    };
    return s.timed ? '$date · ${DateFormat('HH:mm').format(s.time!)}' : date;
  }

  /// « 2 h 46 », « 54 min ».
  static String _hm(int seconds) {
    final m = (seconds / 60).round();
    return m >= 60
        ? '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')}'
        : '$m min';
  }

  /// Le temps vu, à la maison : « 2 h 46 », ou « 1 h 08 sur 2 h 58 » pour
  /// une séance arrêtée en route.
  String? _watched() {
    final e = s.event;
    final run = e.runtimeSeconds;
    if (!e.completed && e.watchedSeconds > 0 && run != null && run > 0) {
      return '${_hm(e.watchedSeconds)} sur ${_hm(run)}';
    }
    return e.seconds > 0 ? _hm(e.seconds) : null;
  }

  /// La ligne du bas, sous la perforation : ce qu'on sait du lieu. Une
  /// case sans valeur attend d'être remplie (au cinéma : la salle, la
  /// place).
  List<(String, String?)> _cells() {
    final sources = s.event.sources;
    switch (s.venue) {
      case SeanceVenue.home:
        final reader = sources.contains(ViewingSource.kinos)
            ? 'Kinos'
            : sources.contains(ViewingSource.jellyfin) || s.playedAt != null
                ? (s.onPlex ? 'Plex' : 'Jellyfin')
                : null;
        final cells = [
          if (s.timed) ('Début', DateFormat('HH:mm').format(s.time!)),
          if (_watched() case final watched?) ('Durée', watched),
          if (reader != null) ('Lu dans', reader),
        ];
        return cells.isEmpty ? const [('Lieu', 'À la maison')] : cells;
      case SeanceVenue.cinema:
        // Ce que Kinos sait de la séance en salle : la sortie, l'écart
        // entre la sortie et la séance, la durée du film.
        final release = s.release;
        final run = s.event.runtimeSeconds ??
            (s.runtimeMinutes == null ? null : s.runtimeMinutes! * 60);
        final cells = [
          if (release != null) ...[
            ('Sortie', DateFormat('d MMM y', 'fr').format(release)),
            if (s.event.knowsDay) ('Écart', releaseGap(s.event.at, release)),
          ],
          if (run != null && run > 0) ('Durée', _hm(run)),
        ];
        return cells.isEmpty ? const [('Lieu', 'Au cinéma')] : cells;
      case SeanceVenue.elsewhere:
        return [
          (
            'Lieu',
            sources.contains(ViewingSource.letterboxd)
                ? 'Inconnu · noté sur Letterboxd'
                : 'Inconnu'
          ),
        ];
    }
  }

  /// En haut du verso : la sorte de séance, et son numéro de série.
  String _versoHead() {
    final kind = _special?.label ??
        switch (s.venue) {
          SeanceVenue.home => 'À la maison',
          SeanceVenue.cinema => 'Au cinéma',
          SeanceVenue.elsewhere => 'Ailleurs',
        };
    final tag = _end != null ? null : _tag;
    return [kind, if (tag != null && tag != kind) tag]
        .join(' · ')
        .toUpperCase();
  }

  /// Le format de projection, au cinéma : il suit la sorte de séance dans la
  /// tête, sans l'encre de la matière (qui s'éteint en bout de ligne).
  String? get _formatLabel => _cinema ? s.format?.label.toUpperCase() : null;

  Widget _moreLink() => MouseRegion(
        cursor: widget.onMore == null
            ? MouseCursor.defer
            : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onMore,
          child: Text.rich(TextSpan(children: [
            TextSpan(
                text: 'Lire la suite  ',
                style: AppTypography.meta.copyWith(
                    fontSize: _m.review,
                    color: AppColors.textPrimary,
                    decoration: TextDecoration.underline,
                    decorationColor:
                        AppColors.textPrimary.withValues(alpha: .4))),
            TextSpan(text: 'L', style: _label(alpha: .6)),
          ])),
        ),
      );

  /// Le verso : en haut la sorte de séance et le numéro, puis la grille
  /// (titre, séance, réalisation, distribution, note, critique), et sous
  /// la perforation la ligne du lieu. La grille ne bouge jamais ; seules
  /// la matière et la dernière ligne changent d'une séance à l'autre.
  List<Widget> _verso(double cut) {
    const inset = AppHistoryLayout.versoInset;
    const pad = AppHistoryLayout.versoPad;
    final rule = AppColors.textPrimary
        .withValues(alpha: AppHistoryLayout.versoRuleAlpha);
    final side = BorderSide(color: rule);
    final value = AppTypography.body.copyWith(
        fontSize: AppHistoryLayout.versoValue,
        height: 1.3,
        color: AppColors.textPrimary);
    final head = _label(alpha: .85);
    final headHeight = _m.label * 1.2 + pad;
    final e = s.event;
    final title = e.isMovie ? e.title : (e.seriesTitle ?? e.title);
    final original = _endLine ??
        (e.isMovie
            ? (widget.originalTitle?.trim() ?? '')
            : [
                if (e.season != null && e.episode != null)
                  'S${e.season} · É${e.episode}',
                if (e.seriesTitle != null && e.title.isNotEmpty) e.title,
              ].join(' · '));
    final showOriginal =
        original.isNotEmpty && original.toLowerCase() != title.toLowerCase();
    final review = widget.review;

    Widget line() => Container(height: 1, color: rule);
    Widget row(String label, Widget child) => Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: pad, vertical: pad * .75),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: AppHistoryLayout.versoLabelColumn,
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(label.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: _label(alpha: .65)),
              ),
            ),
            Expanded(child: child),
          ]),
        );
    Widget text(String t, {int lines = 1}) =>
        Text(t, maxLines: lines, overflow: TextOverflow.ellipsis, style: value);

    // Sans le lieu (partage) : la ligne du bas reste vide.
    final cells = widget.showPlace ? _cells() : const <(String, String?)>[];
    return [
      Positioned(
        left: inset + widget.headIndent,
        right: inset,
        top: inset,
        child: Row(children: [
          Expanded(
              child: Align(
                  alignment: Alignment.centerLeft,
                  // Le format s'ajoute à la tête : elle se resserre plutôt
                  // que de se couper.
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      // L'encre couvre toute la ligne : la dorure ne s'éteint
                      // pas à mi-chemin du format.
                      child:
                          _ink(Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(_versoHead(),
                            maxLines: 1,
                            style: _special != null ? _label(alpha: 1) : head),
                        if (_formatLabel != null)
                          Text(' · $_formatLabel',
                              maxLines: 1,
                              style:
                                  _special != null ? _label(alpha: 1) : head),
                      ]))))),
          const SizedBox(width: AppSpacing.xs),
          if (widget.serial != null)
            _round != null
                ? _foil(Text(widget.serial!,
                    style: head.copyWith(
                        fontSize: head.fontSize! * 1.2,
                        height: 1,
                        letterSpacing: _m.label * .12,
                        fontWeight: FontWeight.w800,
                        fontVariations: const [FontVariation('wght', 800)])))
                : Text(widget.serial!,
                    style: head.copyWith(letterSpacing: _m.label * .12)),
        ]),
      ),
      Positioned(
        left: inset,
        right: inset,
        top: inset + headHeight,
        bottom: widget.size.height - cut,
        child: DecoratedBox(
          decoration:
              BoxDecoration(border: Border(top: side, left: side, right: side)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(pad, pad, pad, pad * 1.4),
              child: Column(children: [
                Row(children: [
                  Text('TITRE', style: _label(alpha: .65)),
                  const Spacer(),
                  if (e.year != null)
                    Text('(${e.year})', style: _label(alpha: .65)),
                ]),
                const SizedBox(height: pad),
                _ink(Text(title.toUpperCase(),
                    textAlign: TextAlign.center,
                    maxLines: AppHistoryLayout.versoTitleLines,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.cardTitle.copyWith(
                        fontSize: _m.title,
                        height: 1.15,
                        letterSpacing: _m.title * .1,
                        fontWeight: FontWeight.w700,
                        fontVariations: const [FontVariation('wght', 700)],
                        color: AppColors.textPrimary))),
                if (showOriginal) ...[
                  const SizedBox(height: AppSpacing.xxs),
                  Text(original,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: value.copyWith(
                          color: AppColors.textPrimary.withValues(alpha: .75))),
                ],
              ]),
            ),
            if (widget.showStars && widget.noteFirst) ...[
              line(),
              row('Note', Row(children: [_stars(size: _m.stars)])),
            ],
            line(),
            row('Séance', text(_seanceFull(), lines: 3)),
            if (_directors.isNotEmpty) ...[
              line(),
              row('Réalisation', text(_directors.join(', '), lines: 2)),
            ],
            if (_studios.isNotEmpty) ...[
              line(),
              row('Chaîne', text(_studios.join(', '))),
            ],
            if (_cast.isNotEmpty) ...[
              line(),
              row('Avec', text(_cast.join(', '), lines: 2)),
            ],
            if (widget.showStars && !widget.noteFirst) ...[
              line(),
              row('Note', Row(children: [_stars(size: _m.stars)])),
            ],
            if (s.awards case final awards?) ...[
              line(),
              row('Prix', _foil(text(awards, lines: 2))),
            ],
            if (review != null && review.isNotEmpty) ...[
              line(),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(pad),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('CRITIQUE', style: _label(alpha: .65)),
                        const SizedBox(height: AppSpacing.xxs),
                        if (widget.fullReview)
                          Expanded(
                            child: SingleChildScrollView(
                              controller: widget.reviewScroll,
                              child: Text(review, style: _reviewStyle),
                            ),
                          )
                        else
                          Expanded(
                            child: LayoutBuilder(builder: (context, c) {
                              if (widget.fillReview) {
                                return Align(
                                    alignment: Alignment.topLeft,
                                    child: _filledReview(context, review, c));
                              }
                              // Autant de lignes que la case en tient.
                              final probe = TextPainter(
                                  text:
                                      TextSpan(text: 'A', style: _reviewStyle),
                                  textDirection: ui.TextDirection.ltr,
                                  textScaler: MediaQuery.textScalerOf(context))
                                ..layout();
                              final lines = math.max(
                                  1, (c.maxHeight / probe.height).floor());
                              probe.dispose();
                              return Align(
                                  alignment: Alignment.topLeft,
                                  child: _review(review, maxLines: lines));
                            }),
                          ),
                        if (widget.more && !widget.fullReview) ...[
                          const SizedBox(height: AppSpacing.xxs),
                          _moreLink(),
                        ],
                      ]),
                ),
              ),
            ],
          ]),
        ),
      ),
      Positioned(
        left: inset,
        right: inset,
        top: cut,
        bottom: inset + (_cinema ? AppHistoryLayout.toothHeight : 0),
        child: DecoratedBox(
          decoration: BoxDecoration(
              border: Border(left: side, right: side, bottom: side)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, (label, v)) in cells.indexed) ...[
              if (i > 0) Container(width: 1, color: rule),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: pad),
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            softWrap: false,
                            style: _label(alpha: .65)),
                        const SizedBox(height: AppSpacing.xxs),
                        if (v != null)
                          text(v)
                        else
                          // La case attend d'être remplie.
                          Padding(
                            padding: const EdgeInsets.only(
                                top: AppHistoryLayout.versoValue),
                            child: line(),
                          ),
                      ]),
                ),
              ),
            ],
          ]),
        ),
      ),
    ];
  }

  /// La tranche de cristal (Palme d'or) ou de bronze (César), et le reflet
  /// qui y court.
  ///
  /// Dans une tuile, l'anneau de focus prend quelques pixels : le contour suit
  /// la place réelle, pas la taille prévue, sinon ses bords droit et bas
  /// tombent hors du ticket.
  Widget _edge(double cut, bool torn) => LayoutBuilder(builder: (context, box) {
        final path = _edgePath(box.biggest, cut, torn);
        final crystal = _special == SeanceSpecial.palme;
        return Stack(fit: StackFit.expand, children: [
          RepaintBoundary(
            child: CustomPaint(
                painter: crystal
                    ? CrystalEdge(path, widget.zones, widget.tint)
                    : BronzeEdge(path)),
          ),
          CustomPaint(
              painter: EdgeSheen(
                  path,
                  crystal
                      ? AppHistoryLayout.crystalWidth
                      : AppHistoryLayout.bronzeWidth,
                  _sheen)),
        ]);
      });

  /// Le contour, gardé tant que le ticket ne change pas de forme.
  Path _edgePath(Size size, double cut, bool torn) {
    final key = (size, cut, torn);
    if (_edgeKey != key) {
      _edgeKey = key;
      _edgeShape = ticketPath(size, cut, torn: torn);
    }
    return _edgeShape!;
  }

  (Size, double, bool)? _edgeKey;
  Path? _edgeShape;

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final plain = widget.layout == TicketLayout.reader;
    final torn = _cinema && !plain;
    // Le papier ancien : un contour irrégulier, propre à la séance.
    final paper = _special == SeanceSpecial.classic && !plain;
    final deckle = paper ? s.id.hashCode : null;
    final notches = !(paper && widget.layout == TicketLayout.recto);
    final face = widget.layout == TicketLayout.recto ||
        widget.layout == TicketLayout.verso;
    final cut = plain
        ? 0.0
        : face
            ? versoCut(size, torn: torn)
            : widget.cut;
    final image = widget.image;
    final layout = widget.layout;
    final hsl = HSLColor.fromColor(widget.tint);
    final highlight = _special == SeanceSpecial.preview
        ? HSLColor.fromAHSL(.95, (hsl.hue + 150) % 360, .9, .85).toColor()
        : AppColors.textPrimary.withValues(alpha: .9);
    const inset = AppHistoryLayout.windowInset;
    final windowWidth = size.width - inset * 2;
    final ticket = SizedBox.fromSize(
      size: size,
      child: CustomPaint(
        painter: _Shadow(cut, torn, deckle: deckle, notches: notches),
        child: ClipPath(
          clipper: _TicketClip(cut, torn, deckle: deckle, notches: notches),
          child: Stack(fit: StackFit.expand, children: [
            // Le recto : l'affiche en plein cadre, rien par-dessus que la
            // matière de la séance.
            if (layout == TicketLayout.recto)
              _recto(image)
            // L'image floutée sous le verre.
            else if (image != null)
              ImageFiltered(
                imageFilter: ui.ImageFilter.blur(
                    sigmaX: AppHistoryLayout.frostBlur,
                    sigmaY: AppHistoryLayout.frostBlur,
                    tileMode: TileMode.mirror),
                child: _picture(image),
              )
            else
              ColoredBox(color: widget.tint),
            if (layout != TicketLayout.recto) _glass(),
            // L'affiche se reflète dans le verre : ses couleurs, là où
            // elles s'y trouvent, sous la fenêtre.
            if (widget.zones.isNotEmpty &&
                layout != TicketLayout.letter &&
                layout != TicketLayout.recto)
              RepaintBoundary(
                child: CustomPaint(
                    painter: _PosterMesh(widget.zones,
                        top: layout == TicketLayout.verso || plain ? 0 : cut,
                        wide: false)),
              ),
            if (_cinema || _perfect) RepaintBoundary(child: _grain()),
            if (_perfect && face)
              if (s.prizes.firstOrNull case final prize?)
                RepaintBoundary(child: _prize(prize)),
            // L'affiche en fenêtre (le verso n'en a pas : l'image est le
            // fond du verre).
            if (layout == TicketLayout.story)
              Positioned(
                left: inset,
                top: inset,
                width: windowWidth,
                height: cut - inset - AppSpacing.sm,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius:
                        BorderRadius.circular(AppHistoryLayout.windowRadius),
                    boxShadow: [
                      BoxShadow(
                          color: AppColors.scrim.withValues(alpha: .35),
                          blurRadius: AppSpacing.lg,
                          offset: const Offset(0, AppSpacing.xs)),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius:
                        BorderRadius.circular(AppHistoryLayout.windowRadius),
                    child: image == null
                        ? ColoredBox(color: widget.tint)
                        : widget.onReframe == null
                            ? _picture(image)
                            : LayoutBuilder(
                                builder: (context, c) => MouseRegion(
                                  cursor: SystemMouseCursors.grab,
                                  child: GestureDetector(
                                    onPanUpdate: (d) => widget.onReframe!(
                                        Offset(d.delta.dx / c.maxWidth,
                                            d.delta.dy / c.maxHeight)),
                                    child: _picture(image),
                                  ),
                                ),
                              ),
                  ),
                ),
              ),
            if (widget.showPlace && layout == TicketLayout.story)
              Positioned(
                  left: inset + AppSpacing.xs,
                  top: inset + AppSpacing.xs,
                  child: _mark()),
            if (layout == TicketLayout.verso)
              ..._verso(cut)
            else if (plain)
              ..._reader()
            else if (layout == TicketLayout.letter)
              ..._letter()
            else if (layout == TicketLayout.story)
              Positioned(
                left: _m.inset,
                right: _m.inset,
                top: cut + _m.inset * .8,
                bottom: _m.inset * (torn ? 1.2 : .9),
                child: _stub(),
              ),
            if (layout == TicketLayout.recto && _round != null) ...[
              // Dans le talon, sous la perforation, sur un voile ; en haut
              // si la matière y frappe déjà son titre.
              if (!_rectoFootTaken) IgnorePointer(child: _scrim()),
              if (_rectoFootTaken)
                Positioned(
                  right: _m.inset,
                  top: AppHistoryLayout.flipInset,
                  child: _roundMark(_round!),
                )
              else
                Positioned(
                  left: _m.inset,
                  right: _m.inset,
                  top: cut,
                  bottom: torn ? AppHistoryLayout.toothHeight : 0,
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: _roundMark(_round!, inline: true)),
                ),
            ],
            if (layout == TicketLayout.recto) _quoteBlock(size, cut),
            if (_special != null && _paintsMaterial)
              IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                      painter: _Material(_special!, widget.tint, _sheen)),
                ),
              ),
            // La tranche dorée du 5/5 sur le papier ancien, comme celle d'un
            // vieux livre.
            if (paper && _perfect)
              IgnorePointer(
                  child: CustomPaint(
                      painter: _Gilt(cut, torn, _sheen, _foilColors,
                          deckle: deckle, notches: notches))),
            if (_special == SeanceSpecial.oscar && !plain)
              IgnorePointer(
                  child: CustomPaint(
                      painter: _Gilt(cut, torn, _sheen, _foilColors,
                          hl: _perfect ? _hl : null, perfect: _perfect))),
            if (!plain &&
                (_special == SeanceSpecial.palme ||
                    _special == SeanceSpecial.cesar))
              IgnorePointer(child: _edge(cut, torn)),
            IgnorePointer(
              child: CustomPaint(
                painter: _Lines(
                    cut: cut,
                    torn: torn,
                    dotted: _cinema,
                    perforated: layout != TicketLayout.recto && !plain,
                    deckle: deckle,
                    notches: notches,
                    highlight: highlight,
                    strong: _special == SeanceSpecial.openingDay),
              ),
            ),
          ]),
        ),
      ),
    );
    if (!widget.followMouse ||
        (_special == null && _round == null && !_perfect)) {
      return ticket;
    }
    return MouseRegion(
      onHover: (e) {
        final at = Offset(
            e.localPosition.dx / size.width, e.localPosition.dy / size.height);
        _sheen.value = at.dx.clamp(0.0, 1.0).toDouble();
        _light.value = at;
        _lit.value = true;
      },
      onExit: (_) {
        _sheen.value = AppHistoryLayout.sheenRest;
        _lit.value = false;
      },
      child: ticket,
    );
  }
}

/// L'écart entre la sortie en salle et la séance : « J-2 », « Jour J »,
/// « J+5 », « +3 mois », « +29 ans ».
String releaseGap(DateTime at, DateTime release) {
  final days = DateTime(at.year, at.month, at.day)
      .difference(DateTime(release.year, release.month, release.day))
      .inDays;
  if (days == 0) return 'Jour J';
  if (days < 0) return 'J$days';
  if (days < 60) return 'J+$days';
  if (days < 365) return '+${days ~/ 30} mois';
  final years = days ~/ 365;
  return '+$years an${years > 1 ? 's' : ''}';
}

/// La hauteur de la perforation du verso : au-dessus de la ligne du lieu.
double versoCut(Size size, {bool torn = false}) =>
    size.height -
    AppHistoryLayout.versoInset -
    AppHistoryLayout.versoCells -
    (torn ? AppHistoryLayout.toothHeight : 0);

/// La hauteur du talon d'un ticket [TicketLayout.story] de largeur
/// [width] : ce qu'il faut sous la perforation pour tout montrer, la
/// critique [review] entière comprise. Mesurée comme le talon la dessine.
double storyStubHeight(Seance seance,
    {required double width,
    required bool torn,
    String? review,
    bool reviewCut = false,
    bool showStars = true,
    bool bigStars = false}) {
  const m = AppHistoryLayout.story;
  final inner = width - m.inset * 2;
  double measure(String text, TextStyle style, {int? maxLines}) {
    final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        maxLines: maxLines,
        textDirection: ui.TextDirection.ltr)
      ..layout(maxWidth: inner);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  final label = m.label * 1.2;
  var height = m.inset * .8 + m.inset * (torn ? 1.2 : .9);
  // Ligne du haut (avec son étiquette), date, titre.
  height += label + 4 + m.gap + m.date + m.gap;
  height += measure(seanceTitle(seance.event),
      AppTypography.cardTitle.copyWith(fontSize: m.title, height: 1.2),
      maxLines: 2);
  if (showStars) {
    height += m.gap + (bigStars ? AppHistoryLayout.bigStars : m.stars);
  }
  // Comme au ticket : au cinéma ses séances spéciales, partout les
  // classiques.
  final special = seance.venue == SeanceVenue.cinema ||
          seance.special == SeanceSpecial.classic
      ? seance.special
      : null;
  if (special != null &&
      special != SeanceSpecial.openingDay &&
      seance.specialDetail != null) {
    height += m.gap * 1.4 + label;
  }
  if (review != null && review.isNotEmpty) {
    // Le talon garde une ligne de marge sous la critique.
    height += m.gap * 1.4 +
        measure(
            '« $review »',
            AppTypography.body.copyWith(
                fontSize: m.review,
                height: 1.5,
                fontVariations: const [FontVariation('wght', 340)])) +
        m.review * 2;
  }
  // Pied : filet, mention et numéro.
  height += m.gap * AppHistoryLayout.storyFootGap + 1 + m.gap + label;
  return height + AppSpacing.xs;
}

/// La hauteur de la perforation qui montre l'affiche entière, sans la
/// rogner, dans un ticket de largeur [width].
double naturalTicketCut(double width) =>
    AppHistoryLayout.windowInset +
    (width - AppHistoryLayout.windowInset * 2) * AppMedia.posterHeightRatio +
    AppSpacing.sm;

/// Le retournement d'un ticket : quand [verso] change, la face montrée
/// tourne jusqu'à la tranche en [AppHistoryLayout.flipOut] (accélère), puis
/// l'autre face arrive de l'autre tranche en [AppHistoryLayout.flipIn]
/// (décélère). On ne voit jamais les deux faces à la fois. Sans
/// animations, la face change d'un coup.
class TicketFlip extends StatefulWidget {
  const TicketFlip(
      {required this.verso,
      required this.recto,
      required this.back,
      super.key});

  final bool verso;
  final Widget recto;
  final Widget back;

  @override
  State<TicketFlip> createState() => _TicketFlipState();
}

class _TicketFlipState extends State<TicketFlip>
    with SingleTickerProviderStateMixin {
  static final _total = AppHistoryLayout.flipOut + AppHistoryLayout.flipIn;
  late final _controller = AnimationController(vsync: this, duration: _total);

  /// La face d'avant le retournement en cours.
  late bool _from = widget.verso;

  static final double _split =
      AppHistoryLayout.flipOut.inMicroseconds / _total.inMicroseconds;

  bool get _visible => _controller.isAnimating && _controller.value < _split
      ? _from
      : widget.verso;

  @override
  void didUpdateWidget(TicketFlip old) {
    super.didUpdateWidget(old);
    if (old.verso == widget.verso) return;
    if (!AppMotion.enabled(context)) {
      _controller.value = 1;
      _from = widget.verso;
      return;
    }
    // Un retournement repris en route repart de la face visible.
    _from = _controller.isAnimating
        ? (_controller.value < _split ? _from : old.verso)
        : old.verso;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          var angle = 0.0;
          if (_controller.isAnimating) {
            angle = t < _split
                ? AppMotion.exitCurve.transform(t / _split) * math.pi / 2
                : -(1 -
                        AppMotion.enterCurve
                            .transform((t - _split) / (1 - _split))) *
                    math.pi /
                    2;
          }
          final face = _visible ? widget.back : widget.recto;
          if (angle == 0) return face;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, AppHistoryLayout.flipPerspective)
              ..rotateY(angle),
            child: face,
          );
        },
      );
}

/// Les arrêts d'un dégradé de métal autour du point de lumière [c].
List<double> foilStops(double c) {
  final stops = [0.0, c - .28, c, c + .16, 1.0];
  for (var i = 1; i < stops.length; i++) {
    stops[i] = stops[i].clamp(stops[i - 1], 1.0);
  }
  return stops;
}

/// L'or au reflet coloré (5/5) : le trait de lumière prend [hl] de part et
/// d'autre d'un cœur blanc ; le reste du métal ne change pas.
List<Color> hlColors(List<Color> foil, Color hl) =>
    [foil[0], foil[1], hl, const Color(0xFFFFFFFF), hl, foil[3], foil[4]];

/// Les arrêts de [hlColors] autour du point de lumière [c] : un trait étroit.
List<double> hlStops(double c) {
  const w = AppHistoryLayout.hlWidth;
  final stops = [0.0, c - .3, c - w, c, c + w, c + .28, 1.0];
  for (var i = 1; i < stops.length; i++) {
    stops[i] = stops[i].clamp(stops[i - 1], 1.0);
  }
  return stops;
}

/// Un dégradé qui glisse avec le reflet (0 à 1).
class _Slide extends GradientTransform {
  const _Slide(this.c);
  final double c;

  @override
  Matrix4? transform(Rect bounds, {ui.TextDirection? textDirection}) =>
      Matrix4.translationValues((c - .5) * bounds.width * 1.2, 0, 0);
}

/// La tranche dorée (oscarisé) : le contour du ticket en métal, dont le
/// point de lumière suit la souris.
class _Gilt extends CustomPainter {
  _Gilt(this.cut, this.torn, this.sheen, this.colors,
      {this.hl, this.perfect = false, this.deckle, this.notches = true})
      : super(repaint: sheen);
  final double cut;
  final bool torn;
  final int? deckle;
  final bool notches;
  final ValueNotifier<double> sheen;
  final List<Color> colors;

  /// 5/5 : la tranche prend du relief (ombre vers l'intérieur, qui suit la
  /// souris) et son reflet est de la couleur du film.
  final Color? hl;
  final bool perfect;

  @override
  void paint(Canvas canvas, Size size) {
    final path =
        ticketPath(size, cut, torn: torn, deckle: deckle, notches: notches);
    final c = sheen.value;
    if (perfect) {
      canvas
        ..save()
        ..clipPath(path);
      canvas.drawPath(
          path.shift(Offset((.5 - c) * AppHistoryLayout.reliefShift * .6, 1)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = AppHistoryLayout.giltWidth * 4
            ..color = AppColors.scrim.withValues(alpha: .6)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      canvas.restore();
    }
    final h = hl;
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = AppHistoryLayout.giltWidth * (perfect ? 2.6 : 2)
          ..shader = LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: h == null ? colors : hlColors(colors, h),
                  stops: h == null ? foilStops(c) : hlStops(c))
              .createShader(Offset.zero & size));
  }

  @override
  bool shouldRepaint(_Gilt old) =>
      old.cut != cut ||
      old.torn != torn ||
      old.sheen != sheen ||
      old.perfect != perfect ||
      old.deckle != deckle ||
      old.notches != notches ||
      old.hl != hl;
}
