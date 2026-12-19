import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:kinos/ratings/kinos_rating_button.dart' show StarRow;
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart' show MeshZone, TintLimits;
import 'package:kinos/widgets/shared/mesh_spots.dart';

import '../viewing_log.dart';
import 'history_model.dart';

/// La mise en page d'un ticket.
enum TicketLayout {
  /// Le recto, dans la bande : l'affiche en plein cadre, avec la matière
  /// de la séance. La face montrée par défaut.
  recto,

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
Path ticketPath(Size size, double cut, {bool torn = false}) {
  const r = Radius.circular(AppHistoryLayout.radius);
  Path body;
  if (!torn) {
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
  final notches = Path()
    ..addOval(
        Rect.fromCircle(center: Offset(0, cut), radius: AppHistoryLayout.notch))
    ..addOval(Rect.fromCircle(
        center: Offset(size.width, cut), radius: AppHistoryLayout.notch));
  return Path.combine(PathOperation.difference, body, notches);
}

class _TicketClip extends CustomClipper<Path> {
  const _TicketClip(this.cut, this.torn);
  final double cut;
  final bool torn;

  @override
  Path getClip(Size size) => ticketPath(size, cut, torn: torn);

  @override
  bool shouldReclip(_TicketClip old) => old.cut != cut || old.torn != torn;
}

/// L'ombre portée, sous la découpe.
class _Shadow extends CustomPainter {
  const _Shadow(this.cut, this.torn);
  final double cut;
  final bool torn;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
      ticketPath(size, cut, torn: torn).shift(const Offset(0, AppSpacing.md)),
      Paint()
        ..color = AppColors.scrim.withValues(alpha: .5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, AppSpacing.lg));

  @override
  bool shouldRepaint(_Shadow old) => old.cut != cut || old.torn != torn;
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
      required this.highlight,
      required this.strong});
  final double cut;
  final bool torn;
  final bool dotted;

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
                torn: torn)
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
      old.highlight != highlight ||
      old.strong != strong;
}

/// Le grain du papier d'un billet de cinéma (et du tirage argentique).
class _Grain extends CustomPainter {
  const _Grain(this.seed);
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(seed);
    final points = <Offset>[];
    const step = AppHistoryLayout.grainStep;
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
          ..color = AppColors.textPrimary
              .withValues(alpha: AppHistoryLayout.grainAlpha)
          ..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(_Grain old) => old.seed != seed;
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
        // Rayures de pellicule, de haut en bas, plus ou moins longues.
        for (var i = 0; i < AppHistoryLayout.scratchCount; i++) {
          final x = random.nextDouble() * size.width;
          final from = random.nextDouble() * size.height * .6;
          final to = from + size.height * (.2 + random.nextDouble() * .8);
          canvas.drawLine(
              Offset(x, from),
              Offset(
                  x + random.nextDouble() * 2 - 1, math.min(to, size.height)),
              Paint()
                ..color = AppColors.textPrimary.withValues(
                    alpha: AppHistoryLayout.scratchAlpha *
                        (.5 + random.nextDouble() * .5))
                ..strokeWidth = random.nextDouble() < .3 ? 1.4 : .8);
        }
        // Poussières.
        for (var i = 0; i < AppHistoryLayout.dustCount; i++) {
          canvas.drawCircle(
              Offset(random.nextDouble() * size.width,
                  random.nextDouble() * size.height),
              .5 + random.nextDouble() * 1.2,
              Paint()
                ..color = (random.nextBool()
                        ? AppColors.textPrimary
                        : AppColors.scrim)
                    .withValues(alpha: AppHistoryLayout.dustAlpha));
        }
        canvas.drawRect(
            rect,
            Paint()
              ..shader = RadialGradient(
                radius: .95,
                colors: [
                  AppColors.scrim.withValues(alpha: 0),
                  AppColors.scrim
                      .withValues(alpha: AppHistoryLayout.vignetteAlpha * .8),
                ],
                stops: const [.6, 1],
              ).createShader(rect));
      case SeanceSpecial.rerelease:
        canvas.drawRect(
            rect,
            Paint()
              ..shader = RadialGradient(
                radius: .9,
                colors: [
                  AppColors.scrim.withValues(alpha: 0),
                  AppColors.scrim
                      .withValues(alpha: AppHistoryLayout.vignetteAlpha),
                ],
                stops: const [.55, 1],
              ).createShader(rect));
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

/// Matrice de saturation (1 : inchangée).
List<double> saturationMatrix(double s) {
  const r = .2126, g = .7152, b = .0722;
  return [
    r * (1 - s) + s, g * (1 - s), b * (1 - s), 0, 0, //
    r * (1 - s), g * (1 - s) + s, b * (1 - s), 0, 0, //
    r * (1 - s), g * (1 - s), b * (1 - s) + s, 0, 0, //
    0, 0, 0, 1, 0,
  ];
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
    this.onMore,
    this.followMouse = true,
    this.imageAlignment = Alignment.center,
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

  /// Un clic sur « Lire la suite ».
  final VoidCallback? onMore;

  /// Le cadrage de l'affiche dans sa fenêtre.
  final Alignment imageAlignment;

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

  @override
  void dispose() {
    _sheen.dispose();
    super.dispose();
  }

  Seance get s => widget.seance;
  bool get _cinema => s.venue == SeanceVenue.cinema;

  /// La matière de la séance : au cinéma ses séances spéciales, partout
  /// les classiques.
  SeanceSpecial? get _special =>
      _cinema || s.special == SeanceSpecial.classic ? s.special : null;

  TicketMetrics get _m => switch (widget.layout) {
        TicketLayout.recto || TicketLayout.verso => AppHistoryLayout.verso,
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
    if (_special == SeanceSpecial.rerelease) {
      picture = ColorFiltered(
          colorFilter: const ColorFilter.matrix(AppHistoryLayout.sepia),
          child: picture);
    } else if (_special == SeanceSpecial.classic) {
      picture = ColorFiltered(
          colorFilter: const ColorFilter.matrix(AppHistoryLayout.faded),
          child: picture);
    } else if (s.venue == SeanceVenue.elsewhere) {
      picture = ColorFiltered(
          colorFilter: ColorFilter.matrix(
              saturationMatrix(AppHistoryLayout.elsewhereSaturation)),
          child: picture);
    }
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
      SeanceVenue.cinema => 'AU CINÉMA',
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
    return StarRow(value: rating, size: size ?? _m.stars);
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
          Text('${_special!.label} · ${s.specialDetail}'.toUpperCase(),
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
  String _seanceLine() {
    final at = s.event.at;
    final date = switch (s.event.precision) {
      DatePrecision.day => DateFormat('EEE d MMM y', 'fr').format(at),
      DatePrecision.month => DateFormat('MMMM y', 'fr').format(at),
      DatePrecision.year => '${at.year}',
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
                ? 'Jellyfin'
                : null;
        final cells = [
          if (s.timed) ('Début', DateFormat('HH:mm').format(s.time!)),
          if (_watched() case final watched?) ('Durée', watched),
          if (reader != null) ('Lu dans', reader),
        ];
        return cells.isEmpty ? const [('Lieu', 'À la maison')] : cells;
      case SeanceVenue.cinema:
        return const [('Cinéma', null), ('Salle', null), ('Place', null)];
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
    final tag = _tag;
    return [kind, if (tag != null && tag != kind) tag]
        .join(' · ')
        .toUpperCase();
  }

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
    final original = e.isMovie
        ? (widget.originalTitle?.trim() ?? '')
        : [
            if (e.season != null && e.episode != null)
              'S${e.season} · É${e.episode}',
            if (e.seriesTitle != null && e.title.isNotEmpty) e.title,
          ].join(' · ');
    final showOriginal =
        original.isNotEmpty && original.toLowerCase() != title.toLowerCase();
    final review = widget.review;
    final source = _source.replaceFirst('Note ', '').toUpperCase();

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

    final cells = _cells();
    return [
      Positioned(
        left: inset,
        right: inset,
        top: inset,
        child: Row(children: [
          Expanded(
              child: Text(_versoHead(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _special != null ? _label(alpha: 1) : head)),
          if (widget.serial != null)
            Text(widget.serial!,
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
                Text(title.toUpperCase(),
                    textAlign: TextAlign.center,
                    maxLines: AppHistoryLayout.versoTitleLines,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.cardTitle.copyWith(
                        fontSize: _m.title,
                        height: 1.15,
                        letterSpacing: _m.title * .1,
                        fontWeight: FontWeight.w700,
                        fontVariations: const [FontVariation('wght', 700)],
                        color: AppColors.textPrimary)),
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
            line(),
            row('Séance', text(_seanceLine(), lines: 2)),
            if (e.directors.isNotEmpty) ...[
              line(),
              row('Réalisation', text(e.directors.join(', '))),
            ],
            if (e.cast.isNotEmpty) ...[
              line(),
              row('Avec', text(e.cast.join(', '), lines: 2)),
            ],
            if (widget.showStars) ...[
              line(),
              row(
                  'Note',
                  Row(children: [
                    _stars(size: _m.stars),
                    if (source.isNotEmpty &&
                        s.rating != null &&
                        s.rating! > 0) ...[
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                          child: Text(source,
                              maxLines: 1,
                              overflow: TextOverflow.fade,
                              softWrap: false,
                              style: _label(alpha: .6))),
                    ],
                  ])),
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

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final torn = _cinema;
    final face = widget.layout == TicketLayout.recto ||
        widget.layout == TicketLayout.verso;
    final cut = face ? versoCut(size, torn: torn) : widget.cut;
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
        painter: _Shadow(cut, torn),
        child: ClipPath(
          clipper: _TicketClip(cut, torn),
          child: Stack(fit: StackFit.expand, children: [
            // Le recto : l'affiche en plein cadre, rien par-dessus que la
            // matière de la séance.
            if (layout == TicketLayout.recto)
              image != null ? _picture(image) : _rectoFallback()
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
                        top: layout == TicketLayout.verso ? 0 : cut,
                        wide: false)),
              ),
            if (_cinema || _special == SeanceSpecial.classic)
              RepaintBoundary(
                  child: CustomPaint(painter: _Grain(s.id.hashCode))),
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
            if (_special != null)
              IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                      painter: _Material(_special!, widget.tint, _sheen)),
                ),
              ),
            if (_special == SeanceSpecial.rerelease)
              IgnorePointer(
                  child: CustomPaint(painter: _Grain(s.id.hashCode ^ 7))),
            IgnorePointer(
              child: CustomPaint(
                painter: _Lines(
                    cut: cut,
                    torn: torn,
                    dotted: _cinema,
                    perforated: layout != TicketLayout.recto,
                    highlight: highlight,
                    strong: _special == SeanceSpecial.openingDay),
              ),
            ),
          ]),
        ),
      ),
    );
    if (!widget.followMouse || _special == null) return ticket;
    return MouseRegion(
      onHover: (e) => _sheen.value =
          (e.localPosition.dx / size.width).clamp(0.0, 1.0).toDouble(),
      onExit: (_) => _sheen.value = AppHistoryLayout.sheenRest,
      child: ticket,
    );
  }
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
