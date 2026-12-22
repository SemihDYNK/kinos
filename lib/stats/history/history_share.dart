import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

import 'package:kinos/models/items/images_models.dart' show ImageData;
import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart'
    show letterboxdReviewTextProvider;
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/screens/shared/focused_outlined_text_field.dart';
import 'package:kinos/ratings/kinos_rating_button.dart' show StarRow;
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

import '../wrapped/wrapped_export.dart'
    show kinosPicturesDirectory, openWrappedDirectory, renderOffscreen;
import 'history_model.dart';
import 'history_providers.dart';
import 'history_section.dart'
    show SeanceVisual, ownPosterPrefix, watchSeanceVisual;
import 'clipboard_image.dart';
import 'history_ticket.dart';

/// L'image partagée : les deux faces du ticket, une seule, toutes les
/// séances du film en éventail, l'affiche en plein cadre ; ou l'ancien
/// ticket à talon.
enum ShareLayout { faces, recto, verso, all, poster, ticket }

/// Ce que l'image montre de la séance.
enum ShareShow { both, rating, review }

/// La critique : l'extrait automatique, un passage choisi, ou entière.
enum ShareCut { auto, pick, full }

/// Le fond derrière le ticket : l'affiche floutée, une image de fond
/// nette, la teinte du film, ou le noir.
enum ShareBackground {
  blur('Flou'),
  image('Image'),
  tint('Teinte'),
  black('Noir');

  const ShareBackground(this.label);
  final String label;
}

/// Le héros commun au ticket de la bande et à l'image du partage.
Object seanceHeroTag(Seance seance) => 'seance-ticket:${seance.id}';

/// Le ticket en vol : hors de toute page, il garde le style de texte de
/// Kinos (sans Material, Flutter souligne le texte en jaune).
Widget seanceHeroShuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext fromContext,
    BuildContext toContext) {
  final hero = (direction == HeroFlightDirection.push ? toContext : fromContext)
      .widget as Hero;
  final child = hero.child;
  return Material(
    type: MaterialType.transparency,
    child: DefaultTextStyle(
        style: DefaultTextStyle.of(toContext).style,
        child: child is SeanceFlight ? child.flight(animation) : child),
  );
}

/// Un héros qui se dessine lui-même pendant son vol (le ticket qui tourne
/// à l'horizontale pour devenir le panneau de lecture).
class SeanceFlight extends StatelessWidget {
  const SeanceFlight({required this.flight, required this.child, super.key});
  final Widget Function(Animation<double> animation) flight;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Ouvre le partage de la séance [index] de [seances], en plein cadre :
/// l'image telle qu'elle sera enregistrée, ses réglages dessous ; ← et →
/// passent à la séance voisine.
Future<void> showSeanceShare(
  BuildContext context, {
  required List<Seance> seances,
  required int index,
  required Map<String, ItemBaseModel> items,
  required Map<String, String> serials,
}) =>
    // Le navigateur racine : en plein cadre, par-dessus la barre du haut
    // et la capsule latérale.
    Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
      opaque: false,
      barrierColor: AppColors.scrim.withValues(alpha: .4),
      transitionDuration:
          AppMotion.enabled(context) ? AppDurations.pageSwap : Duration.zero,
      reverseTransitionDuration:
          AppMotion.enabled(context) ? AppDurations.selection : Duration.zero,
      pageBuilder: (_, __, ___) => _SharePage(
          seances: seances, index: index, items: items, serials: serials),
      // Le fond et les réglages se fondent ; le ticket vole (héros).
      transitionsBuilder: (_, animation, __, child) => FadeTransition(
          opacity: CurvedAnimation(
              parent: animation,
              curve: AppMotion.enterCurve,
              reverseCurve: AppMotion.exitCurve),
          child: child),
    ));

/// L'image partagée, composée à [AppHistoryLayout.storyDesign] : la même
/// à l'écran et dans le PNG.
class SeanceStory extends StatelessWidget {
  const SeanceStory({
    required this.visual,
    required this.layout,
    required this.show,
    this.review,
    this.reviewCut = false,
    this.serial,
    this.name,
    this.showPlace = true,
    this.followMouse = false,
    this.exported = false,
    this.poster,
    this.background = ShareBackground.blur,
    this.backdrop,
    this.posterSize,
    this.posterAlignment = Alignment.center,
    this.onReframe,
    this.versoFront = false,
    this.others = const [],
    super.key,
  });

  /// Les deux faces : le verso devant (sinon le recto).
  final bool versoFront;

  /// Toutes vos séances du film, de la plus ancienne à la plus récente
  /// (avec leur numéro).
  final List<(SeanceVisual, String?)> others;

  /// Le cadrage de l'affiche, et son glissé à la souris (partage).
  final Alignment posterAlignment;
  final ValueChanged<Offset>? onReframe;

  /// La part de l'affiche, de la plus petite (0) à entière (1) ; null :
  /// tout ce que le texte laisse, l'affiche jamais rognée pour rien.
  final double? posterSize;

  final SeanceVisual visual;

  /// L'affiche choisie (sinon la première de [visual]).
  final ImageProvider? poster;
  final ShareBackground background;

  /// L'image de fond choisie, pour [ShareBackground.image].
  final ImageProvider? backdrop;
  final ShareLayout layout;
  final ShareShow show;
  final String? review;
  final bool reviewCut;
  final String? serial;

  /// Le nom du profil, s'il doit paraître.
  final String? name;
  final bool showPlace;
  final bool followMouse;

  /// L'image qui part (PNG, presse-papiers) : la dorure y est d'or d'un
  /// bout à l'autre.
  final bool exported;

  @override
  Widget build(BuildContext context) {
    const size = AppHistoryLayout.storyDesign;
    final image = poster ?? visual.image;
    final s = visual.seance;
    final label = AppTypography.meta.copyWith(
        fontSize: AppHistoryLayout.story.label,
        letterSpacing: AppHistoryLayout.story.label * .3,
        color: AppColors.textPrimary.withValues(alpha: .75));
    final headerText = Text(
        name == null ? 'KINOS' : '${name!.toUpperCase()} · KINOS',
        textAlign: TextAlign.center,
        style: label.copyWith(
            fontSize: label.fontSize! * AppHistoryLayout.storyHeader,
            letterSpacing:
                label.letterSpacing! * AppHistoryLayout.storyHeader));
    final header =
        Positioned(top: AppSpacing.md, left: 0, right: 0, child: headerText);
    final review = show == ShareShow.rating ? null : this.review;
    final stars = show != ShareShow.review;

    if (layout
        case ShareLayout.faces ||
            ShareLayout.recto ||
            ShareLayout.verso ||
            ShareLayout.all) {
      return _faces(image, headerText, review, stars);
    }

    if (layout == ShareLayout.poster) {
      return SizedBox.fromSize(
        size: size,
        child: Stack(fit: StackFit.expand, children: [
          if (image != null)
            MouseRegion(
              cursor: onReframe == null
                  ? MouseCursor.defer
                  : SystemMouseCursors.grab,
              child: GestureDetector(
                onPanUpdate: onReframe == null
                    ? null
                    : (d) => onReframe!(Offset(
                        d.delta.dx / size.width, d.delta.dy / size.height)),
                child: Image(
                    image: image,
                    fit: BoxFit.cover,
                    alignment: posterAlignment),
              ),
            )
          else
            ColoredBox(color: visual.tint),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.scrim.withValues(alpha: 0),
                  AppColors.scrim.withValues(alpha: .85),
                ],
                stops: const [.4, .75],
              ),
            ),
          ),
          header,
          Positioned(
            left: AppSpacing.lg,
            right: AppSpacing.lg,
            bottom: AppSpacing.lg,
            child: _PosterStub(
                visual: visual,
                review: review,
                stars: stars,
                bigStars: show == ShareShow.rating,
                serial: serial,
                showPlace: showPlace),
          ),
        ]),
      );
    }

    final room = Size(size.width * .84, size.height * .89);
    final torn = s.venue == SeanceVenue.cinema;
    final needed = storyStubHeight(s,
        width: room.width,
        torn: torn,
        review: review,
        reviewCut: reviewCut,
        showStars: stars,
        bigStars: show == ShareShow.rating);
    // Le talon au plus court : une ligne de critique.
    final leanest = review == null || review.isEmpty
        ? needed
        : storyStubHeight(s,
            width: room.width,
            torn: torn,
            review: 'A',
            showStars: stars,
            bigStars: show == ShareShow.rating);
    final natural = naturalTicketCut(room.width);
    final smallest = room.height * AppHistoryLayout.storyMinCut;
    // Une critique trop longue même sous la plus petite affiche : la
    // lettre (vignette, critique en pleine page), sauf réglage à la main.
    final letter = posterSize == null && room.height - needed < smallest;
    final cut = letter
        ? AppHistoryLayout.letterPoster.height + AppSpacing.xxl
        : posterSize != null
            // À la main, l'affiche grandit tant que le talon garde au
            // moins une ligne de critique.
            ? math.min(ui.lerpDouble(smallest, natural, posterSize!)!,
                room.height - leanest)
            : (room.height - needed).clamp(smallest, natural);
    // Le ticket se resserre quand il y a moins à montrer que de place.
    final ticketSize =
        letter ? room : Size(room.width, math.min(room.height, cut + needed));
    return SizedBox.fromSize(
      size: size,
      child: Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: AppColors.background),
        ..._background(image),
        // L'en-tête à mi-hauteur de la marge du haut ; le ticket au centre.
        Positioned(
          top: (size.height - ticketSize.height) / 2 / 2 -
              AppHistoryLayout.story.label,
          left: 0,
          right: 0,
          child: headerText,
        ),
        Align(
          alignment: Alignment.center,
          child: SeanceTicket(
            seance: s,
            tint: visual.tint,
            zones: visual.zones,
            image: image,
            layout: letter ? TicketLayout.letter : TicketLayout.story,
            size: ticketSize,
            cut: cut,
            serial: serial,
            showStars: stars,
            bigStars: show == ShareShow.rating,
            review: review,
            reviewCut: reviewCut,
            showPlace: showPlace,
            followMouse: followMouse,
            exported: exported,
            imageAlignment: posterAlignment,
            onReframe: onReframe,
          ),
        ),
      ]),
    );
  }
}

extension on SeanceStory {
  /// Les faces du ticket, à leur taille de la bande agrandie : posées en
  /// diagonale (les deux faces), seule, ou en éventail (toutes vos
  /// séances).
  Widget _faces(
      ImageProvider? image, Widget headerText, String? review, bool stars) {
    const size = AppHistoryLayout.storyDesign;
    const base =
        Size(AppHistoryLayout.ticketWidth, AppHistoryLayout.ticketHeight);
    Widget face(SeanceVisual v, TicketLayout face, double k,
            {String? serial,
            String? review,
            bool main = true,
            bool grow = true,
            bool noteFirst = false}) =>
        SizedBox(
          width: base.width * k,
          height: base.height * k,
          child: FittedBox(
            child: SizedBox.fromSize(
              size: base,
              child: SeanceTicket(
                seance: v.seance,
                tint: v.tint,
                zones: v.zones,
                image: main ? (image ?? v.image) : v.image,
                imageAlignment: main ? posterAlignment : v.frame,
                logo: v.logo,
                seasonPosters: v.seasonPosters,
                seasonEnd: v.seasonEnd,
                originalTitle: v.item?.originalTitle,
                layout: face,
                size: base,
                serial: serial,
                review: face == TicketLayout.verso ? review : null,
                fillReview: grow,
                quoteBy: name,
                noteFirst: noteFirst,
                showStars: stars,
                showPlace: showPlace,
                followMouse: followMouse,
                exported: exported,
              ),
            ),
          ),
        );
    Widget placed(double left, double top, double degrees, Widget child) =>
        Positioned(
          left: left,
          top: top,
          child: Transform.rotate(angle: degrees * math.pi / 180, child: child),
        );
    final children = <Widget>[];
    switch (layout) {
      case ShareLayout.faces:
        const k = AppHistoryLayout.shareFacesScale;
        final recto = face(visual, TicketLayout.recto, k, serial: serial);
        final verso =
            // Derrière, la critique garde sa taille : agrandie, ses bouts
            // dépassant de la face de devant se liraient comme du bruit.
            face(visual, TicketLayout.verso, k,
                serial: serial,
                review: review,
                grow: versoFront,
                noteFirst: !versoFront);
        // Derrière, dans l'ombre de la face de devant : son haut se lit
        // encore, le reste passe au second plan.
        Widget behind(Widget face) => ColorFiltered(
            colorFilter: const ColorFilter.matrix([
              AppHistoryLayout.shareBackLight, 0, 0, 0, 0, //
              0, AppHistoryLayout.shareBackLight, 0, 0, 0, //
              0, 0, AppHistoryLayout.shareBackLight, 0, 0, //
              0, 0, 0, 1, 0,
            ]),
            child: face);
        Widget lifted(Widget face) => DecoratedBox(
            decoration:
                BoxDecoration(borderRadius: AppRadii.sheetBorder, boxShadow: [
              BoxShadow(
                  color: AppColors.scrim.withValues(alpha: .35),
                  blurRadius: AppSpacing.xl,
                  offset: const Offset(AppSpacing.md, 0)),
            ]),
            child: face);
        final (back, front) = versoFront
            ? (behind(recto), lifted(verso))
            : (behind(verso), lifted(recto));
        children.addAll([
          placed(size.width - base.width * k - AppSpacing.lg,
              AppSpacing.xxl * 1.5, 3, back),
          placed(AppSpacing.lg, size.height - base.height * k - AppSpacing.md,
              -2.5, front),
        ]);
      case ShareLayout.all:
        const k = AppHistoryLayout.shareFanScale;
        final all = others.isEmpty ? [(visual, serial)] : others;
        final spread = all.length == 1 ? 0.0 : 1 / (all.length - 1);
        for (final (i, (v, n)) in all.indexed) {
          final t = all.length == 1 ? 0.0 : i * spread * 2 - 1;
          children.add(placed(
              (size.width - base.width * k) / 2 +
                  t * AppHistoryLayout.shareFanReach,
              (size.height - base.height * k) / 2 +
                  AppSpacing.xxl +
                  t.abs() * AppSpacing.xl,
              t * AppHistoryLayout.shareFanAngle,
              face(v, TicketLayout.verso, k,
                  serial: n,
                  review: v.seance.review?.excerpt,
                  main: v.seance.id == visual.seance.id)));
        }
        children.add(Positioned(
          top: AppSpacing.xxl * 2.4,
          left: AppSpacing.xl,
          right: AppSpacing.xl,
          child: Text(seanceTitle(visual.seance.event),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.cardTitle.copyWith(
                  fontSize: AppHistoryLayout.story.title * 1.5,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  fontVariations: const [FontVariation('wght', 800)],
                  color: AppColors.textPrimary)),
        ));
      default:
        const k = AppHistoryLayout.shareFaceScale;
        children.add(Center(
          child: face(
              visual,
              layout == ShareLayout.verso
                  ? TicketLayout.verso
                  : TicketLayout.recto,
              k,
              serial: serial,
              review: review),
        ));
    }
    return SizedBox.fromSize(
      size: size,
      child: Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: AppColors.background),
        ..._background(image),
        Positioned(top: AppSpacing.lg, left: 0, right: 0, child: headerText),
        ...children,
      ]),
    );
  }

  List<Widget> _background(ImageProvider? image) {
    final dim = ColoredBox(
        color: AppColors.scrim
            .withValues(alpha: AppHistoryLayout.shareBackdropDim * .75));
    switch (background) {
      case ShareBackground.black:
        return const [];
      case ShareBackground.tint:
        final hsl = HSLColor.fromColor(visual.tint);
        return [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  hsl
                      .withLightness((hsl.lightness * 1.4).clamp(0, .45))
                      .toColor(),
                  hsl
                      .withLightness((hsl.lightness * .5).clamp(0, .2))
                      .toColor(),
                ],
              ),
            ),
          ),
        ];
      case ShareBackground.image:
        final picture = backdrop ?? image;
        if (picture == null) return const [];
        return [Image(image: picture, fit: BoxFit.cover), dim];
      case ShareBackground.blur:
        if (image == null) return const [];
        return [
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
                sigmaX: AppHistoryLayout.shareBackdropBlur / 2,
                sigmaY: AppHistoryLayout.shareBackdropBlur / 2,
                tileMode: TileMode.mirror),
            child: Image(image: image, fit: BoxFit.cover),
          ),
          dim,
        ];
    }
  }
}

/// Le talon de verre posé sur l'affiche.
class _PosterStub extends StatelessWidget {
  const _PosterStub(
      {required this.visual,
      required this.review,
      required this.stars,
      required this.bigStars,
      required this.serial,
      required this.showPlace});
  final SeanceVisual visual;
  final String? review;
  final bool stars;
  final bool bigStars;
  final String? serial;
  final bool showPlace;

  @override
  Widget build(BuildContext context) {
    final s = visual.seance;
    final m = AppHistoryLayout.story;
    final hsl = HSLColor.fromColor(visual.tint);
    final label = AppTypography.meta.copyWith(
        fontSize: m.label,
        letterSpacing: m.label * .2,
        color: AppColors.textPrimary.withValues(alpha: .75));
    final (day, month) = ticketDate(s.event);
    final special = s.venue == SeanceVenue.cinema ? s.special : null;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppHistoryLayout.radius),
        border: Border.all(color: AppColors.textPrimary.withValues(alpha: .2)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            HSLColor.fromAHSL(.7, hsl.hue, .4, .2).toColor(),
            HSLColor.fromAHSL(.9, hsl.hue, .35, .1).toColor(),
          ],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.all(m.inset),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(
                  child: Text(
                      [
                        if (special != null) special.label.toUpperCase(),
                        if (s.event.year != null) '${s.event.year}',
                      ].join(' · '),
                      style: label),
                ),
                if (showPlace) Text(s.venue.label.toUpperCase(), style: label),
              ]),
              SizedBox(height: m.gap),
              Text('$day $month'.trim(),
                  style: AppTypography.body.copyWith(
                      fontSize: m.date * .85,
                      height: 1,
                      fontWeight: FontWeight.w700,
                      fontVariations: const [FontVariation('wght', 700)],
                      color: AppColors.textPrimary)),
              SizedBox(height: m.gap),
              Text(seanceTitle(s.event),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardTitle.copyWith(
                      fontSize: m.title, color: AppColors.textPrimary)),
              if (stars && s.rating != null) ...[
                SizedBox(height: m.gap),
                StarRow(
                    value: s.rating!,
                    size: bigStars ? AppHistoryLayout.bigStars : m.stars),
              ],
              if (review != null && review!.isNotEmpty) ...[
                SizedBox(height: m.gap),
                Text('« ${review!} »',
                    maxLines: stars ? 4 : 8,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.body.copyWith(
                        fontSize: m.review * .85,
                        height: 1.5,
                        color: AppColors.textPrimary.withValues(alpha: .92))),
              ],
              if (serial != null) ...[
                SizedBox(height: m.gap * 1.5),
                Text(serial!, style: label),
              ],
            ]),
      ),
    );
  }
}

class _SharePage extends ConsumerStatefulWidget {
  const _SharePage(
      {required this.seances,
      required this.index,
      required this.items,
      required this.serials});
  final List<Seance> seances;
  final int index;
  final Map<String, ItemBaseModel> items;
  final Map<String, String> serials;

  @override
  ConsumerState<_SharePage> createState() => _SharePageState();
}

class _SharePageState extends ConsumerState<_SharePage> {
  late int _index = widget.index;
  ShareLayout _layout = ShareLayout.faces;

  /// Les deux faces : le verso devant.
  bool _versoFront = false;
  bool _copied = false;
  bool _copying = false;
  ShareShow _show = ShareShow.both;
  ShareCut _cut = ShareCut.auto;
  bool _place = true;
  bool _name = false;
  final _picked = <String, Set<int>>{};

  /// La citation, sa hauteur et le format de projection réglés ici, par
  /// séance (retenus un peu après le dernier geste).
  final _quote = <String, SeanceQuote>{};

  /// Un champ de texte a le focus : les raccourcis de la page se taisent
  /// (R, X, Ctrl C… sont alors des lettres et des copies de texte).
  bool _typing = false;
  final _quoteFields = <String, TextEditingController>{};
  final _format = <String, SeanceFormat?>{};
  Timer? _quoteKeep;

  /// L'affiche et l'image de fond choisies, par séance.
  final _poster = <String, int>{};
  final _backdrop = <String, int>{};
  ShareBackground _background = ShareBackground.blur;

  /// Le cadrage de l'affiche, par séance.
  final _frame = <String, Alignment>{};

  /// La saison dont on choisit l'affiche (fin de série : elles sont
  /// plusieurs), par séance.
  final _seasonEdit = <String, int>{};

  /// Les affiches au choix : les affiches, puis les images de fond.
  /// La séance affichée, pour les réglages qui la retiennent.
  SeanceVisual? _visual;

  /// L'affiche choisie : à la main ici, sinon celle que retient la séance.
  int _posterIndex(SeanceVisual visual) =>
      _poster[_seance.id] ??
      math.max(0, _posterKeys(visual).indexOf(visual.posterKey ?? ''));

  Alignment _frameOf(SeanceVisual visual) => _frame[_seance.id] ?? visual.frame;

  List<String> _posterKeys(SeanceVisual visual) =>
      [...visual.posterKeys, ...visual.backdropKeys];

  /// Les affiches et cadrages choisis, retenus en quittant la page : les
  /// écrire au geste remet les vignettes dans un autre ordre sous la main.
  final _pending = <String, ({String? poster, Alignment frame})>{};
  SeanceLookStore? _lookStore;
  ProviderContainer? _container;

  /// Note l'affiche et le cadrage de la séance ; ils sont retenus (pour que
  /// son ticket les montre partout) à la sortie de la page.
  void _keep() {
    final visual = _visual;
    if (visual == null) return;
    final keys = _posterKeys(visual);
    final index = _posterIndex(visual);
    _lookStore = ref.read(seanceLookStoreProvider);
    _container = ProviderScope.containerOf(context);
    _pending[_seance.id] = (
      poster: index >= keys.length ||
              (index == 0 && !keys[0].startsWith(ownPosterPrefix))
          ? null
          : keys[index],
      frame: _frameOf(visual),
    );
  }

  Future<void> _flushLooks() async {
    final store = _lookStore;
    final container = _container;
    final pending = Map.of(_pending);
    _pending.clear();
    if (store == null || pending.isEmpty) return;
    for (final entry in pending.entries) {
      await store.set(entry.key, entry.value);
    }
    container?.invalidate(seanceLooksProvider);
  }

  /// Une affiche à soi : un fichier du disque, retenu pour la séance comme
  /// n'importe quelle affiche choisie.
  Future<void> _ownPoster() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = picked?.files.firstOrNull?.path;
    if (path == null || !mounted) return;
    final id = _seance.id;
    final visual = _visual;
    await ref.read(seanceLookStoreProvider)?.set(id, (
      poster: '$ownPosterPrefix$path',
      frame: _frame[id] ?? visual?.frame ?? Alignment.center,
    ));
    if (!mounted) return;
    _pending.remove(id);
    setState(() => _poster.remove(id));
    ref.invalidate(seanceLooksProvider);
  }

  List<ImageProvider> _posterChoices(SeanceVisual visual) =>
      [...visual.posters, ...visual.backdrops];

  /// Le passage par défaut : le premier paragraphe.
  Set<int> _defaultPick(List<ReviewUnit> units) => {
        for (final (i, u) in units.indexed)
          if (u.paragraph == 0) i
      };

  /// Le panneau ouvert de chaque côté : un seul à la fois, pour que la page
  /// reste aérée (g : critique ou citation ; d : affiche ou séance).
  final _open = <String, String>{'g': 'critique', 'd': 'affiche'};

  /// Un panneau repliable : son titre ouvre ou ferme le contenu, au clic
  /// comme au clavier ; ouvrir l'un ferme l'autre du même côté.
  Widget _fold(String side, String id, String title, List<Widget> children) {
    final open = _open[side] == id;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(
        expanded: open,
        button: true,
        child: FocusRing(
          borderRadius: AppRadii.controlBorder,
          onActivate: () => setState(() => _open[side] = open ? '' : id),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Row(children: [
              Expanded(
                  child: Text(title.toUpperCase(),
                      style: AppTypography.overline.copyWith(
                          color: open
                              ? AppColors.textPrimary
                              : AppColors.textSecondary))),
              AnimatedRotation(
                  turns: open ? .25 : 0,
                  duration: AppDurations.pageSwap,
                  child: const Icon(Icons.chevron_right_rounded,
                      size: 18, color: AppColors.textSecondary)),
            ]),
          ),
        ),
      ),
      if (open) ...[
        const SizedBox(height: AppSpacing.xs),
        ...children,
      ],
      const SizedBox(height: AppSpacing.sm),
    ]);
  }

  /// La vignette qui était en tête à l'ouverture, par séance et par groupe.
  final _front = <String, int>{};

  /// Les groupes de vignettes dépliés (« Voir plus »).
  final _expanded = <String>{};

  /// Les vignettes : celle qui est choisie en premier, puis les autres ;
  /// les [AppHistoryLayout.thumbRows] premières lignes, le reste derrière
  /// « Voir plus ».
  Widget _thumbGrid(List<ImageProvider> images, int selected,
      ValueChanged<int> onPick, double aspect, String group) {
    const gap = AppSpacing.xs;
    final width = AppHistoryLayout.thumbHeight * aspect;
    return LayoutBuilder(builder: (context, c) {
      final perRow = math.max(1, ((c.maxWidth + gap) / (width + gap)).floor());
      final base = AppHistoryLayout.thumbRows * perRow;
      final all = _expanded.contains(group);
      final shown = all ? images.length : math.min(images.length, base);
      // Le choix passe devant : même loin dans la liste, on le retrouve
      // sans déplier.
      // L'ordre est celui du choix à l'ouverture : cliquer une vignette ne
      // la déplace pas, on ne perd pas la liste (elle passe devant à la
      // prochaine ouverture).
      final front = _front['${_seance.id}:$group'] ??= selected;
      final order = [
        if (front >= 0 && front < images.length) front,
        for (var i = 0; i < images.length; i++)
          if (i != front) i,
      ];
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: gap, runSpacing: gap, children: [
          for (final i in order.take(shown))
            _Thumb(
                image: images[i],
                aspect: aspect,
                selected: i == selected,
                onTap: () => setState(() => onPick(i))),
        ]),
        if (images.length > base)
          TextButton(
              onPressed: () => setState(
                  () => all ? _expanded.remove(group) : _expanded.add(group)),
              child: Text(
                  all ? 'Voir moins' : 'Voir plus (${images.length - shown})')),
      ]);
    });
  }

  /// Le ticket d'une fin de saison ou de série : on choisit l'affiche de
  /// chaque saison (pas de cadrage : l'affiche de la saison est en plein
  /// cadre). Le choix est retenu par saison, pour son ticket et pour la fin
  /// de la série.
  List<Widget> _seasonPanel(
      SeanceVisual visual,
      Widget Function(List<ImageProvider>, int, ValueChanged<int>, double,
              {String group})
          thumbs) {
    final seasons = visual.seasonChoices.keys.toList()..sort();
    final n = seasons.contains(_seasonEdit[_seance.id])
        ? _seasonEdit[_seance.id]!
        : seasons.last;
    final choices = visual.seasonChoices[n] ?? const <ImageData>[];
    final shown = visual.seasonShown[n];
    final selected =
        math.max(0, [for (final c in choices) c.path].indexOf(shown ?? ''));
    return [
      _heading(choices.length > 1
          ? 'AFFICHE DE LA SAISON · ${choices.length} AU CHOIX'
          : 'AFFICHE DE LA SAISON'),
      if (seasons.length > 1) ...[
        _Segments<int>(
            value: n,
            options: {for (final k in seasons) k: 'S$k'},
            onChanged: (v) => setState(() => _seasonEdit[_seance.id] = v)),
        const SizedBox(height: AppSpacing.sm),
      ],
      thumbs([for (final c in choices) c.imageProvider], selected,
          (i) => _pickSeason(visual, n, choices, i), 2 / 3,
          group: 'season'),
      if (choices.length <= 1)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xxs),
          child: Text(
              'Une seule affiche pour cette saison. Une clé TMDB '
              '(réglages du profil) en ajoute.',
              style:
                  AppTypography.meta.copyWith(color: AppColors.textSecondary)),
        ),
    ];
  }

  /// Retient l'affiche d'une saison (la première, celle de Jellyfin, est le
  /// défaut : rien à retenir).
  Future<void> _pickSeason(
      SeanceVisual visual, int n, List<ImageData> choices, int i) async {
    final seriesId = visual.seasonSeriesId;
    final store = ref.read(seanceLookStoreProvider);
    if (seriesId == null || store == null) return;
    await store.set(
        seasonLookKey(seriesId, n,
            serverKey: ref.read(activeServerKeyProvider)),
        (poster: i == 0 ? null : choices[i].path, frame: Alignment.center));
    if (mounted) ref.invalidate(seanceLooksProvider);
  }

  /// La taille de l'affiche choisie à la main (cf. [SeanceStory.posterSize]),
  /// null en automatique.
  double? _posterSize;

  /// Le sens du dernier passage à une séance voisine, pour le glissé.
  int _direction = 1;
  final _pageFocus = FocusNode(debugLabel: 'partage');
  bool _saving = false;
  Directory? _savedIn;
  String? _error;
  final _pickerFocus = FocusNode();

  @override
  void dispose() {
    _flushLooks();
    _pickerFocus.dispose();
    _pageFocus.dispose();
    _quoteKeep?.cancel();
    for (final field in _quoteFields.values) {
      field.dispose();
    }
    super.dispose();
  }

  Seance get _seance => widget.seances[_index];

  /// La séance avec les réglages de cette page par-dessus ce que retient
  /// la base : la citation et le format se voient à l'instant.
  Seance _drafted(Seance s) {
    // Le lieu corrigé ici (ou ailleurs) passe devant celui de l'ouverture.
    final venue = ref.read(seanceVenuesProvider).valueOrNull?[s.event.key];
    final placed = venue == null ? s : s.copyWith(venue: venue);
    final withQuote =
        _quote[s.id] == null ? placed : placed.copyWith(quote: _quote[s.id]);
    if (!_format.containsKey(s.id)) return withQuote;
    final format = _format[s.id];
    return format == null
        ? withQuote.copyWith(clearFormat: true)
        : withQuote.copyWith(format: format);
  }

  /// Retient la citation de la séance, un peu après la dernière frappe.
  void _keepQuote() {
    final id = _seance.id;
    final quote = _quoteOf(_seance);
    final store = ref.read(seanceQuoteStoreProvider);
    _quoteKeep?.cancel();
    _quoteKeep = Timer(AppDurations.pageSwap, () async {
      await store?.set(id, quote.text.trim().isEmpty ? null : quote);
      if (mounted) ref.invalidate(seanceQuotesProvider);
    });
  }

  /// La citation réglée ici, sinon celle que retient la séance.
  SeanceQuote _quoteOf(Seance s) =>
      _quote[s.id] ?? s.quote ?? const SeanceQuote(text: '');

  void _setQuote(SeanceQuote Function(SeanceQuote q) change) {
    setState(() => _quote[_seance.id] = change(_quoteOf(_seance)));
    _keepQuote();
  }

  /// Corrige le lieu de la séance : la matière suit (un jour de sortie
  /// n'existe qu'au cinéma). Retenu pour ce ticket, partout.
  Future<void> _setVenue(SeanceVenue venue) async {
    await ref.read(seanceVenueStoreProvider)?.set(_seance.id, venue);
    if (mounted) ref.invalidate(seanceVenuesProvider);
  }

  Future<void> _setFormat(SeanceFormat? format) async {
    final id = _seance.id;
    setState(() => _format[id] = format);
    await ref.read(seanceFormatStoreProvider)?.set(id, format);
    if (mounted) ref.invalidate(seanceFormatsProvider);
  }

  void _go(int delta) {
    final next = _index + delta;
    if (next < 0 || next >= widget.seances.length) return;
    setState(() {
      _expanded.clear();
      _index = next;
      _direction = delta.sign;
      _savedIn = null;
      _copied = false;
      _error = null;
    });
  }

  /// Toutes vos séances du film, de la plus ancienne à la plus récente
  /// (au plus [AppHistoryLayout.shareFanMax]).
  List<Seance> get _sameFilm {
    final same = [
      for (final x in widget.seances)
        if (x.event.identity == _seance.event.identity) x
    ]..sort((a, b) => a.event.at.compareTo(b.event.at));
    return same.length > AppHistoryLayout.shareFanMax
        ? same.sublist(same.length - AppHistoryLayout.shareFanMax)
        : same;
  }

  /// R : la face de devant, ou l'autre face seule.
  void _turn() => setState(() {
        _copied = false;
        switch (_layout) {
          case ShareLayout.faces:
            _versoFront = !_versoFront;
          case ShareLayout.recto:
            _layout = ShareLayout.verso;
          case ShareLayout.verso:
            _layout = ShareLayout.recto;
          default:
        }
      });

  /// La critique telle qu'elle partira, et si elle est coupée.
  (String?, bool) _review(String? full) {
    if (full == null || full.isEmpty || _show == ShareShow.rating) {
      return (null, false);
    }
    return switch (_cut) {
      ShareCut.full => (full, false),
      ShareCut.auto => (excerptOf(full), excerptOf(full) != full),
      ShareCut.pick => _passage(full),
    };
  }

  /// Le passage choisi, et s'il laisse une part de la critique de côté.
  (String?, bool) _passage(String full) {
    final units = reviewUnits(full);
    final picked = _picked[_seance.id] ?? _defaultPick(units);
    final kept = picked.where((i) => i >= 0 && i < units.length).length;
    return (passageOf(units, picked), kept < units.length);
  }

  ImageProvider? _pick(List<ImageProvider> images, Map<String, int> chosen) =>
      images.isEmpty
          ? null
          : images[(chosen[_seance.id] ?? 0).clamp(0, images.length - 1)];

  /// L'affiche glissée à la souris : elle suit le pointeur.
  void _reframe(Offset delta) => setState(() {
        final frame = _visual == null
            ? (_frame[_seance.id] ?? Alignment.center)
            : _frameOf(_visual!);
        _frame[_seance.id] = Alignment(
            (frame.x - delta.dx * AppHistoryLayout.reframeSpeed).clamp(-1, 1),
            (frame.y - delta.dy * AppHistoryLayout.reframeSpeed).clamp(-1, 1));
        _keep();
      });

  SeanceStory _story(SeanceVisual visual, String? full,
      {bool followMouse = false,
      bool reframe = false,
      bool exported = false,
      List<(SeanceVisual, String?)> others = const []}) {
    final (review, cut) = _review(full);
    return SeanceStory(
      exported: exported,
      versoFront: _versoFront,
      others: others,
      poster: _posterChoices(visual).elementAtOrNull(_posterIndex(visual)),
      posterSize: _posterSize,
      posterAlignment: _frameOf(visual),
      onReframe: reframe ? _reframe : null,
      background: _background,
      backdrop: _pick(visual.backdrops, _backdrop),
      visual: visual,
      layout: _layout,
      show: _show,
      review: review,
      reviewCut: cut,
      serial: widget.serials[_seance.id],
      name: _name ? ref.read(profileUserProvider)?.name : null,
      showPlace: _place,
      followMouse: followMouse,
    );
  }

  /// L'image telle qu'elle part, en PNG.
  Future<Uint8List?> _render(SeanceVisual visual, String? full,
      List<(SeanceVisual, String?)> others) async {
    for (final image in [
      _posterChoices(visual).elementAtOrNull(_posterIndex(visual)) ??
          visual.image,
      if (_background == ShareBackground.image)
        _pick(visual.backdrops, _backdrop),
      visual.logo,
      ...visual.seasonPosters,
      for (final (v, _) in others) v.image,
    ].nonNulls) {
      await precacheImage(image, context, onError: (_, __) {});
      if (!mounted) return null;
    }
    if (!mounted) return null;
    final image = await renderOffscreen(
        context,
        FittedBox(
            fit: BoxFit.fill,
            child: SizedBox.fromSize(
                size: AppHistoryLayout.storyDesign,
                child: _story(visual, full, others: others, exported: true))),
        AppHistoryLayout.storyExport);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (bytes == null) throw StateError('PNG');
    return bytes.buffer.asUint8List();
  }

  /// Ctrl C : l'image dans le presse-papiers, à coller directement.
  Future<void> _copy(SeanceVisual visual, String? full,
      List<(SeanceVisual, String?)> others) async {
    if (_copying) return;
    setState(() {
      _copying = true;
      _copied = false;
      _error = null;
    });
    try {
      final png = await _render(visual, full, others);
      if (png == null) return;
      await copyPngToClipboard(png);
      if (mounted) setState(() => _copied = true);
    } catch (error) {
      if (mounted) setState(() => _error = 'La copie a échoué : $error');
    } finally {
      if (mounted) setState(() => _copying = false);
    }
  }

  Future<void> _save(SeanceVisual visual, String? full,
      [List<(SeanceVisual, String?)> others = const []]) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final dir = await kinosPicturesDirectory('Historique');
      if (!mounted) return;
      final png = await _render(visual, full, others);
      if (png == null) return;
      final bytes = ByteData.sublistView(png);
      final e = _seance.event;
      final title = seanceTitle(e).replaceAll(RegExp(r'[\\/:*?"<>|]'), '');
      final file = File(p.join(
          dir.path, '${DateFormat('yyyy-MM-dd').format(e.at)} $title.png'));
      await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
      if (mounted) setState(() => _savedIn = dir);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chosen = ref.watch(seanceVenuesProvider).valueOrNull ?? const {};
    final visual = watchSeanceVisual(ref, _drafted(_seance),
        items: widget.items, chosen: chosen, allImages: true);
    _visual = visual;
    final s = visual.seance;
    final review = s.review;
    final full = review == null
        ? null
        : ref.watch(letterboxdReviewTextProvider(review)).valueOrNull ??
            review.excerpt;
    final text = Theme.of(context).textTheme;
    final meta = AppTypography.meta.copyWith(color: AppColors.textSecondary);
    final image =
        _posterChoices(visual).elementAtOrNull(_posterIndex(visual)) ??
            visual.image;
    final motion = AppMotion.enabled(context);
    final sameFilm = _sameFilm;
    final others = _layout == ShareLayout.all
        ? [
            for (final x in sameFilm)
              x.id == _seance.id
                  ? (visual, widget.serials[x.id])
                  : (
                      watchSeanceVisual(ref, x,
                          items: widget.items, chosen: chosen),
                      widget.serials[x.id]
                    ),
          ]
        : const <(SeanceVisual, String?)>[];

    return CallbackShortcuts(
      // Pendant la saisie, seule Échap agit : elle rend le clavier à la page.
      bindings: _typing
          ? {
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  FocusManager.instance.primaryFocus?.unfocus(),
            }
          : {
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  Navigator.of(context).maybePop(),
              const SingleActivator(LogicalKeyboardKey.pageUp): () => _go(-1),
              const SingleActivator(LogicalKeyboardKey.pageDown): () => _go(1),
              const SingleActivator(LogicalKeyboardKey.keyS, control: true):
                  () => _save(visual, full, others),
              const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () =>
                  _save(visual, full, others),
              const SingleActivator(LogicalKeyboardKey.keyC, control: true):
                  () => _copy(visual, full, others),
              const SingleActivator(LogicalKeyboardKey.keyC, meta: true): () =>
                  _copy(visual, full, others),
              const SingleActivator(LogicalKeyboardKey.keyR): _turn,
              if (full != null)
                const SingleActivator(LogicalKeyboardKey.keyX): () {
                  setState(() {
                    _cut = ShareCut.pick;
                    if (_show == ShareShow.rating) _show = ShareShow.both;
                  });
                  _pickerFocus.requestFocus();
                },
            },
      child: Focus(
        autofocus: true,
        focusNode: _pageFocus,
        // ← → passent à la séance voisine tant que rien n'a le focus ;
        // dans les réglages, elles déplacent le focus.
        onKeyEvent: (node, event) {
          if (!node.hasPrimaryFocus ||
              (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
            return KeyEventResult.ignored;
          }
          final delta = switch (event.logicalKey) {
            LogicalKeyboardKey.arrowLeft => -1,
            LogicalKeyboardKey.arrowRight => 1,
            _ => 0,
          };
          if (delta == 0) return KeyEventResult.ignored;
          _go(delta);
          return KeyEventResult.handled;
        },
        child: Material(
          type: MaterialType.transparency,
          child: Stack(fit: StackFit.expand, children: [
            // Le fond : l'image de la séance, floutée ; elle se fond dans
            // la suivante (seules deux images peuvent se fondre).
            AnimatedSwitcher(
              duration: motion ? AppDurations.pageSwap : Duration.zero,
              child: image == null
                  ? const SizedBox.expand()
                  : ImageFiltered(
                      key: ValueKey(image),
                      imageFilter: ui.ImageFilter.blur(
                          sigmaX: AppHistoryLayout.shareBackdropBlur,
                          sigmaY: AppHistoryLayout.shareBackdropBlur,
                          tileMode: TileMode.mirror),
                      child: SizedBox.expand(
                          child: Image(image: image, fit: BoxFit.cover)),
                    ),
            ),
            ColoredBox(
                color: AppColors.scrim
                    .withValues(alpha: AppHistoryLayout.shareBackdropDim)),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Partager la séance',
                              style: text.headlineMedium),
                          const SizedBox(height: AppSpacing.xxs),
                          Text(
                              [
                                seanceTitle(s.event),
                                if (s.venue == SeanceVenue.cinema &&
                                    s.special != null)
                                  s.special!.label.toLowerCase(),
                                s.event.knowsYear
                                    ? DateFormat('d MMMM y', 'fr')
                                        .format(s.event.at)
                                    : 'Date inconnue',
                              ].join(' · '),
                              style: meta),
                        ]),
                  ),
                  TextButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Fermer (Échap)')),
                ]),
                const SizedBox(height: AppSpacing.lg),
                Expanded(
                  child: Row(children: [
                    SizedBox(
                      width: AppHistoryLayout.sharePanelWidth,
                      child: _sidePanel(full, meta),
                    ),
                    Expanded(
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _Arrow(Icons.chevron_left_rounded,
                                enabled: _index > 0, onTap: () => _go(-1)),
                            const SizedBox(width: AppSpacing.lg),
                            AspectRatio(
                              aspectRatio: AppHistoryLayout.storyDesign.width /
                                  AppHistoryLayout.storyDesign.height,
                              child: AnimatedSwitcher(
                                duration: motion
                                    ? AppDurations.pageSwap
                                    : Duration.zero,
                                switchInCurve: AppMotion.swapIn,
                                switchOutCurve: AppMotion.swapOut,
                                transitionBuilder: (child, animation) {
                                  final entering =
                                      child.key == ValueKey(_seance.id);
                                  return FadeTransition(
                                    opacity: animation,
                                    child: SlideTransition(
                                      position: Tween(
                                              begin: Offset(
                                                  AppHistoryLayout.shareSlide *
                                                      (entering
                                                          ? _direction
                                                          : -_direction),
                                                  0),
                                              end: Offset.zero)
                                          .animate(animation),
                                      child: child,
                                    ),
                                  );
                                },
                                child: Hero(
                                  key: ValueKey(_seance.id),
                                  tag: seanceHeroTag(_seance),
                                  flightShuttleBuilder: seanceHeroShuttle,
                                  child: ClipRRect(
                                    borderRadius: AppRadii.sheetBorder,
                                    child: FittedBox(
                                      child: SizedBox.fromSize(
                                          size: AppHistoryLayout.storyDesign,
                                          child: _story(visual, full,
                                              followMouse: true,
                                              reframe: true,
                                              others: others)),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.lg),
                            _Arrow(Icons.chevron_right_rounded,
                                enabled: _index < widget.seances.length - 1,
                                onTap: () => _go(1)),
                          ]),
                    ),
                    SizedBox(
                      width: AppHistoryLayout.sharePanelWidth,
                      child: _imagePanel(visual),
                    ),
                  ]),
                ),
                const SizedBox(height: AppSpacing.lg),
                _capsule(visual, full, others, sameFilm.length),
                const SizedBox(height: AppSpacing.xs),
                Text(
                    _copied
                        ? 'Image copiée : collez-la où vous voulez (Ctrl V)'
                        : _savedIn != null
                            ? 'Enregistré dans ${_savedIn!.path}'
                            : _error != null
                                ? _error!
                                : '← → ou Pg↑ Pg↓ séance voisine · '
                                    'R retourner · Ctrl C copier · '
                                    'Ctrl S enregistrer · '
                                    'X choisir le passage · Échap fermer',
                    style: meta),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  /// Un titre de groupe de réglages.
  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
        child: Text(text,
            style: AppTypography.overline
                .copyWith(color: AppColors.textSecondary)),
      );

  void _togglePick(Iterable<int> units, List<ReviewUnit> all) => setState(() {
        final set = {...?_picked[_seance.id]};
        final on = units.every(set.contains);
        for (final i in units) {
          on ? set.remove(i) : set.add(i);
        }
        _picked[_seance.id] = set;
      });

  Widget _sliderRow(String label, double value, double min, double max,
          ValueChanged<double> onChanged, TextStyle meta) =>
      Row(children: [
        SizedBox(width: 84, child: Text(label, style: meta)),
        Expanded(
          child: Slider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            onChanged: onChanged,
            semanticFormatterCallback: (v) => '$label ${v.toStringAsFixed(2)}',
          ),
        ),
      ]);

  /// À gauche, la critique : ce qu'on en garde, et le passage à la main.
  /// À gauche : la critique (et les étoiles), puis la citation sur
  /// l'affiche. Un seul panneau ouvert, pour que le choix du passage garde
  /// toute la hauteur.
  Widget _sidePanel(String? full, TextStyle meta) {
    final critique = _open['g'] == 'critique';
    final picking = critique &&
        full != null &&
        _show != ShareShow.rating &&
        _cut == ShareCut.pick;
    final head = _fold('g', 'critique', 'Critique', const []);
    final citation =
        _fold('g', 'citation', 'Citation sur l\'affiche', _quoteControls(meta));
    if (!critique) {
      return Align(
          alignment: Alignment.centerLeft,
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [head, citation]));
    }
    final body = _critiquePanel(full, meta);
    if (!picking) {
      return Align(
          alignment: Alignment.centerLeft,
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [head, body, citation]));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      head,
      Expanded(child: body),
      citation,
    ]);
  }

  Widget _critiquePanel(String? full, TextStyle meta) {
    if (full == null) {
      return Text(
          'Pas de critique pour cette séance : le ticket montre la note.',
          style: meta);
    }
    final units = reviewUnits(full);
    final picked = _picked[_seance.id] ?? _defaultPick(units);
    final choices = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Segments<ShareCut?>(
              value: _show == ShareShow.rating ? null : _cut,
              options: const {
                ShareCut.auto: 'Début',
                ShareCut.pick: 'Passage choisi',
                ShareCut.full: 'Entière',
                null: 'Aucune',
              },
              onChanged: (v) => setState(() {
                    if (v == null) {
                      _show = ShareShow.rating;
                    } else {
                      _cut = v;
                      if (_show == ShareShow.rating) _show = ShareShow.both;
                    }
                  })),
          const SizedBox(height: AppSpacing.xs),
          Text(
              switch (_show == ShareShow.rating ? null : _cut) {
                null => 'Seules les étoiles, en grand.',
                ShareCut.auto => 'Le début de la critique, '
                    'jusqu\'à ${AppHistoryLayout.excerptMax} caractères, '
                    'puis […].',
                ShareCut.full => _layout == ShareLayout.ticket
                    ? 'Toute la critique : l\'affiche rapetisse '
                        'pour lui laisser la place.'
                    : 'Toute la critique, dans la case du verso.',
                ShareCut.pick => 'Cliquez un paragraphe pour le prendre '
                    'en entier, ou une ligne, une phrase. Ce qui est '
                    'sauté devient […].',
              },
              style: meta),
          const SizedBox(height: AppSpacing.lg),
          _heading('ÉTOILES'),
          _Segments<bool>(
              value: _show != ShareShow.review,
              options: const {true: 'Oui', false: 'Non'},
              onChanged: (v) => setState(() => _show = v
                  ? (_show == ShareShow.review ? ShareShow.both : _show)
                  : ShareShow.review)),
        ]);
    if (_show == ShareShow.rating || _cut != ShareCut.pick) {
      return Align(alignment: Alignment.centerLeft, child: choices);
    }
    // Le passage : paragraphe par paragraphe, chaque morceau cliquable.
    final paragraphs = <int, List<int>>{};
    for (final (i, unit) in units.indexed) {
      (paragraphs[unit.paragraph] ??= []).add(i);
    }
    Widget unitTile(int i, {FocusNode? focusNode}) {
      final on = picked.contains(i);
      return FocusRing(
        focusNode: focusNode,
        borderRadius: AppRadii.controlBorder,
        onActivate: () => _togglePick([i], units),
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs, vertical: 2),
          child: Text(units[i].text,
              style: AppTypography.body.copyWith(
                  height: 1.45,
                  color: on ? AppColors.textPrimary : AppColors.textSecondary,
                  backgroundColor: on
                      ? AppColors.textPrimary.withValues(alpha: .14)
                      : null)),
        ),
      );
    }

    var first = true;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      choices,
      const SizedBox(height: AppSpacing.md),
      Row(children: [
        TextButton(
            onPressed: () => setState(() => _picked[_seance.id] = {
                  for (var i = 0; i < units.length; i++) i
                }),
            child: const Text('Tout')),
        TextButton(
            onPressed: () => setState(() => _picked[_seance.id] = {}),
            child: const Text('Rien')),
      ]),
      Expanded(
        child: FocusTraversalGroup(
          child: ListView(children: [
            for (final MapEntry(key: p, value: indexes) in paragraphs.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Le paragraphe entier, d'un clic.
                      Tooltip(
                        message: 'Paragraphe ${p + 1} entier',
                        child: FocusRing(
                          borderRadius: AppRadii.controlBorder,
                          onActivate: () => _togglePick(indexes, units),
                          child: Container(
                            width: AppSpacing.lg,
                            padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.xxs),
                            alignment: Alignment.topCenter,
                            child: Text('¶',
                                style: AppTypography.body.copyWith(
                                    color: indexes.every(picked.contains)
                                        ? AppColors.textPrimary
                                        : AppColors.textSecondary)),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final i in indexes)
                                unitTile(i,
                                    focusNode: (first && !(first = false))
                                        ? _pickerFocus
                                        : null),
                            ]),
                      ),
                    ]),
              ),
          ]),
        ),
      ),
      const SizedBox(height: AppSpacing.xs),
      Text('↑ ↓ morceau · Entrée garder ou retirer', style: meta),
    ]);
  }

  /// À droite, l'image : affiche, cadrage, taille, fond.
  /// La citation sur l'affiche : le texte, sa police, sa taille et sa place.
  /// Dans le panneau de droite, avec le reste de l'image : à gauche, le
  /// choix du passage a besoin de toute la hauteur.
  List<Widget> _quoteControls(TextStyle meta) => [
        FocusedOutlinedTextField(
          controller: _quoteFields.putIfAbsent(_seance.id,
              () => TextEditingController(text: _quoteOf(_seance).text)),
          maxLines: 4,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          inputFormatters: [LengthLimitingTextInputFormatter(160)],
          onFocus: (focused) {
            if (_typing != focused) setState(() => _typing = focused);
          },
          onChanged: (v) => _setQuote((q) => q.copyWith(text: v)),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
            'Quelques mots de la critique, posés sur le recto, à l\'encre '
            'de la matière du ticket. Entrée : retour à la ligne.',
            style: meta),
        const SizedBox(height: AppSpacing.sm),
        Wrap(spacing: AppSpacing.xs, runSpacing: AppSpacing.xs, children: [
          for (final f in QuoteFont.values)
            _Toggle(f.label,
                value: _quoteOf(_seance).font == f,
                onChanged: (_) => _setQuote((q) => q.copyWith(font: f))),
        ]),
        _sliderRow(
            'Taille',
            _quoteOf(_seance).size,
            SeanceQuote.sizeMin,
            SeanceQuote.sizeMax,
            (v) => _setQuote((q) => q.copyWith(size: v)),
            meta),
        _sliderRow('Horizontal', _quoteOf(_seance).x, 0, 1,
            (v) => _setQuote((q) => q.copyWith(x: v)), meta),
        _sliderRow('Vertical', _quoteOf(_seance).y, 0, 1,
            (v) => _setQuote((q) => q.copyWith(y: v)), meta),
      ];

  Widget _imagePanel(SeanceVisual visual) {
    final poster = _posterIndex(visual);
    final backdrop = _backdrop[_seance.id] ?? 0;
    final frame = _frameOf(visual);
    final choices = _posterChoices(visual);
    final s = visual.seance;
    Widget thumbs(List<ImageProvider> images, int selected,
            ValueChanged<int> onPick, double aspect,
            {String group = 'posters'}) =>
        _thumbGrid(images, selected, onPick, aspect, group);
    Widget slider(String label, double value, ValueChanged<double> onChanged,
            {String Function(double)? describe}) =>
        Row(children: [
          SizedBox(
              width: AppHistoryLayout.sliderLabel,
              child: Text(label,
                  style: AppTypography.meta
                      .copyWith(color: AppColors.textSecondary))),
          Expanded(
            child: Slider(
                value: value,
                min: -1,
                max: 1,
                onChanged: onChanged,
                semanticFormatterCallback: describe),
          ),
        ]);
    return Align(
      alignment: Alignment.centerRight,
      child: SingleChildScrollView(
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _fold('d', 'affiche', 'Affiche et cadrage', [
                if (visual.seasonChoices.isNotEmpty)
                  ..._seasonPanel(visual, thumbs)
                else ...[
                  _heading(choices.length > 1
                      ? 'AFFICHE · ${choices.length} AU CHOIX'
                      : 'AFFICHE'),
                  thumbs(
                      choices, poster.clamp(0, math.max(0, choices.length - 1)),
                      (i) {
                    _poster[_seance.id] = i;
                    _keep();
                  }, 2 / 3),
                  if (choices.length <= 1)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xxs),
                      child: Text('Hors de la bibliothèque : une seule image.',
                          style: AppTypography.meta
                              .copyWith(color: AppColors.textSecondary)),
                    ),
                  const SizedBox(height: AppSpacing.xs),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: _Toggle('Mon affiche…',
                          value:
                              visual.posterKey?.startsWith(ownPosterPrefix) ??
                                  false,
                          onChanged: (_) => _ownPoster())),
                  const SizedBox(height: AppSpacing.lg),
                  _heading('CADRAGE · OU GLISSEZ L\'AFFICHE'),
                  slider(
                      'Haut / bas',
                      frame.y,
                      (v) => setState(() {
                            _frame[_seance.id] = Alignment(frame.x, v);
                            _keep();
                          })),
                  slider(
                      'Gauche / droite',
                      frame.x,
                      (v) => setState(() {
                            _frame[_seance.id] = Alignment(v, frame.y);
                            _keep();
                          })),
                  if (frame != Alignment.center)
                    TextButton(
                        onPressed: () => setState(() {
                              _frame[_seance.id] = Alignment.center;
                              _keep();
                            }),
                        child: const Text('Recentrer')),
                ],
                if (_layout != ShareLayout.poster) ...[
                  if (_layout == ShareLayout.ticket) ...[
                    const SizedBox(height: AppSpacing.lg),
                    _heading('TAILLE DE L\'AFFICHE'),
                    Row(children: [
                      _Segments<bool>(
                          value: _posterSize == null,
                          options: const {true: 'Auto', false: 'À la main'},
                          onChanged: (auto) => setState(() =>
                              _posterSize = auto ? null : (_posterSize ?? .5))),
                    ]),
                    Slider(
                      value: _posterSize ?? .5,
                      // Toucher le curseur passe à la main.
                      onChanged: (v) => setState(() => _posterSize = v),
                      semanticFormatterCallback: (v) =>
                          'Affiche à ${(v * 100).round()} %',
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  _heading('FOND'),
                  _Segments<ShareBackground>(
                      value: _background,
                      options: {
                        for (final b in ShareBackground.values)
                          if (b != ShareBackground.image ||
                              visual.backdrops.isNotEmpty)
                            b: b.label,
                      },
                      onChanged: (v) => setState(() => _background = v)),
                  if (_background == ShareBackground.image &&
                      visual.backdrops.length > 1) ...[
                    const SizedBox(height: AppSpacing.sm),
                    thumbs(visual.backdrops, backdrop,
                        (i) => _backdrop[_seance.id] = i, 16 / 9,
                        group: 'backdrops'),
                  ],
                ],
              ]),
              _fold('d', 'seance', 'Séance', [
                _heading('LIEU DE LA SÉANCE'),
                Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final v in SeanceVenue.values)
                        _Toggle(
                            switch (v) {
                              SeanceVenue.home => 'À la maison',
                              SeanceVenue.cinema => 'Au cinéma',
                              SeanceVenue.elsewhere => 'Ailleurs',
                            },
                            value: s.venue == v,
                            onChanged: (_) => _setVenue(v)),
                    ]),
                if (s.venue == SeanceVenue.cinema) ...[
                  const SizedBox(height: AppSpacing.lg),
                  _heading('FORMAT DE PROJECTION'),
                  Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: [
                        _Toggle('Aucun',
                            value: s.format == null,
                            onChanged: (_) => _setFormat(null)),
                        for (final f in SeanceFormat.values)
                          _Toggle(f.label,
                              value: s.format == f,
                              onChanged: (_) => _setFormat(f)),
                      ]),
                ],
                const SizedBox(height: AppSpacing.lg),
                _heading('DANS L\'IMAGE'),
                Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      _Toggle('Lieu',
                          value: _place,
                          onChanged: (v) => setState(() => _place = v)),
                      _Toggle('Mon nom',
                          value: _name,
                          onChanged: (v) => setState(() => _name = v)),
                    ]),
              ]),
            ]),
      ),
    );
  }

  /// En bas, l'essentiel : la forme de l'image, ce qui y paraît, et
  /// l'enregistrement.
  Widget _capsule(SeanceVisual visual, String? full,
      List<(SeanceVisual, String?)> others, int sameFilm) {
    Widget divider() => Container(
        width: 1,
        height: AppSpacing.lg,
        color: AppColors.textPrimary.withValues(alpha: .15));
    return FrostedSurface(
      borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.xxl)),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md, vertical: AppSpacing.xs),
        child: Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.center,
          children: [
            _Segments<ShareLayout>(
                label: 'Image',
                value: _layout,
                options: {
                  ShareLayout.faces: 'Les deux faces',
                  ShareLayout.recto: 'Recto',
                  ShareLayout.verso: 'Verso',
                  if (sameFilm > 1) ShareLayout.all: 'Toutes vos séances',
                  ShareLayout.poster: 'Affiche plein cadre',
                },
                onChanged: (v) => setState(() {
                      _layout = v;
                      _copied = false;
                    })),
            if (_layout == ShareLayout.faces) ...[
              divider(),
              _Segments<bool>(
                  label: 'Devant',
                  value: _versoFront,
                  options: const {false: 'Recto', true: 'Verso'},
                  onChanged: (v) => setState(() {
                        _versoFront = v;
                        _copied = false;
                      })),
            ],
            divider(),
            // Copier, l'action principale : la gélule blanche pleine, comme
            // le bouton Lire ; enregistrer reste en verre à côté.
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.textPrimary,
                  foregroundColor: AppColors.background,
                  shape: const StadiumBorder()),
              onPressed: _copying ? null : () => _copy(visual, full, others),
              child: Text(_copying
                  ? 'Copie…'
                  : _copied
                      ? 'Copiée ✓'
                      : 'Copier (Ctrl C)'),
            ),
            TextButton(
              style: TextButton.styleFrom(
                  foregroundColor: AppColors.textPrimary,
                  backgroundColor: AppColors.textPrimary.withValues(alpha: .08),
                  shape: const StadiumBorder()),
              onPressed: _saving ? null : () => _save(visual, full, others),
              child: Text(_saving ? 'Enregistrement…' : 'Enregistrer (Ctrl S)'),
            ),
            if (_savedIn != null)
              TextButton(
                  onPressed: () => openWrappedDirectory(_savedIn!),
                  child: const Text('Ouvrir le dossier')),
          ],
        ),
      ),
    );
  }
}

/// Une vignette d'image à choisir.
class _Thumb extends StatelessWidget {
  const _Thumb(
      {required this.image,
      required this.aspect,
      required this.selected,
      required this.onTap});
  final ImageProvider image;
  final double aspect;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: FocusRing(
          borderRadius: AppRadii.controlBorder,
          onActivate: onTap,
          child: AnimatedContainer(
            duration: AppMotion.enabled(context)
                ? AppDurations.selection
                : Duration.zero,
            height: AppHistoryLayout.thumbHeight,
            width: AppHistoryLayout.thumbHeight * aspect,
            foregroundDecoration: BoxDecoration(
              borderRadius: AppRadii.controlBorder,
              border: Border.all(
                  color: selected
                      ? AppColors.textPrimary
                      : AppColors.textPrimary.withValues(alpha: 0),
                  width: 2),
            ),
            child: ClipRRect(
              borderRadius: AppRadii.controlBorder,
              child: Opacity(
                  opacity: selected ? 1 : .6,
                  child: Image(
                      image: ResizeImage(image,
                          width: (AppHistoryLayout.thumbHeight * aspect * 2)
                              .round()),
                      fit: BoxFit.cover)),
            ),
          ),
        ),
      );
}

class _Arrow extends StatelessWidget {
  const _Arrow(this.icon, {required this.enabled, required this.onTap});
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: enabled ? 1 : .3,
        child: FocusRing(
          borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.xxl)),
          onActivate: enabled ? onTap : null,
          child: FrostedSurface(
            borderRadius:
                const BorderRadius.all(Radius.circular(AppSpacing.xxl)),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Icon(icon, color: AppColors.textPrimary),
            ),
          ),
        ),
      );
}

class _Segments<T> extends StatelessWidget {
  const _Segments(
      {required this.value,
      required this.options,
      required this.onChanged,
      this.label,
      this.enabled = true});
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  final String? label;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Opacity(
        opacity: enabled ? 1 : .35,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (label != null) ...[
            Text(label!.toUpperCase(),
                style: AppTypography.overline
                    .copyWith(color: AppColors.textSecondary)),
            const SizedBox(width: AppSpacing.xs),
          ],
          for (final MapEntry(key: option, value: text) in options.entries)
            Semantics(
              selected: option == value,
              button: true,
              child: FocusRing(
                borderRadius: AppRadii.controlBorder,
                onActivate: enabled ? () => onChanged(option) : null,
                child: AnimatedContainer(
                  duration: AppMotion.enabled(context)
                      ? AppDurations.selection
                      : Duration.zero,
                  decoration: BoxDecoration(
                    color: option == value
                        ? AppColors.textPrimary.withValues(alpha: .16)
                        : Colors.transparent,
                    borderRadius: AppRadii.controlBorder,
                  ),
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
                  child: Text(text,
                      style: AppTypography.meta.copyWith(
                          color: option == value
                              ? AppColors.textPrimary
                              : AppColors.textSecondary)),
                ),
              ),
            ),
        ]),
      );
}

class _Toggle extends StatelessWidget {
  const _Toggle(this.label, {required this.value, required this.onChanged});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
        toggled: value,
        child: FocusRing(
          borderRadius: AppRadii.controlBorder,
          onActivate: () => onChanged(!value),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: value ? AppColors.textPrimary : Colors.transparent,
              border: Border.all(
                  color:
                      value ? AppColors.textPrimary : AppColors.borderStrong),
              borderRadius: AppRadii.controlBorder,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
              child: Text(label,
                  style: AppTypography.meta.copyWith(
                      color: value
                          ? AppColors.background
                          : AppColors.textPrimary)),
            ),
          ),
        ),
      );
}
