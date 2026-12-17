import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;

import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart'
    show letterboxdReviewTextProvider;
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/ratings/kinos_rating_button.dart' show StarRow;
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

import '../wrapped/wrapped_export.dart'
    show kinosPicturesDirectory, openWrappedDirectory, renderOffscreen;
import 'history_model.dart';
import 'history_providers.dart';
import 'history_section.dart' show SeanceVisual, watchSeanceVisual;
import 'history_ticket.dart';

/// L'image partagée : le ticket, ou l'affiche en plein cadre.
enum ShareLayout { ticket, poster }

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
  return Material(
    type: MaterialType.transparency,
    child: DefaultTextStyle(
        style: DefaultTextStyle.of(toContext).style, child: hero.child),
  );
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
    this.poster,
    this.background = ShareBackground.blur,
    this.backdrop,
    this.posterSize,
    this.posterAlignment = Alignment.center,
    this.onReframe,
    super.key,
  });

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
            imageAlignment: posterAlignment,
            onReframe: onReframe,
          ),
        ),
      ]),
    );
  }
}

extension on SeanceStory {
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
  ShareLayout _layout = ShareLayout.ticket;
  ShareShow _show = ShareShow.both;
  ShareCut _cut = ShareCut.auto;
  bool _place = true;
  bool _name = false;
  final _picked = <String, Set<int>>{};

  /// L'affiche et l'image de fond choisies, par séance.
  final _poster = <String, int>{};
  final _backdrop = <String, int>{};
  ShareBackground _background = ShareBackground.blur;

  /// Le cadrage de l'affiche, par séance.
  final _frame = <String, Alignment>{};

  /// Les affiches au choix : les affiches, puis les images de fond.
  List<ImageProvider> _posterChoices(SeanceVisual visual) =>
      [...visual.posters, ...visual.backdrops];

  /// Le passage par défaut : le premier paragraphe.
  Set<int> _defaultPick(List<ReviewUnit> units) => {
        for (final (i, u) in units.indexed)
          if (u.paragraph == 0) i
      };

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
    _pickerFocus.dispose();
    _pageFocus.dispose();
    super.dispose();
  }

  Seance get _seance => widget.seances[_index];

  void _go(int delta) {
    final next = _index + delta;
    if (next < 0 || next >= widget.seances.length) return;
    setState(() {
      _index = next;
      _direction = delta.sign;
      _savedIn = null;
      _error = null;
    });
  }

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
        final frame = _frame[_seance.id] ?? Alignment.center;
        _frame[_seance.id] = Alignment(
            (frame.x - delta.dx * AppHistoryLayout.reframeSpeed).clamp(-1, 1),
            (frame.y - delta.dy * AppHistoryLayout.reframeSpeed).clamp(-1, 1));
      });

  SeanceStory _story(SeanceVisual visual, String? full,
      {bool followMouse = false, bool reframe = false}) {
    final (review, cut) = _review(full);
    return SeanceStory(
      poster: _pick(_posterChoices(visual), _poster),
      posterSize: _posterSize,
      posterAlignment: _frame[_seance.id] ?? Alignment.center,
      onReframe: reframe ? _reframe : null,
      background: _background,
      backdrop: _pick(visual.backdrops, _backdrop),
      visual: visual,
      layout: _layout,
      show: _show,
      review: review,
      reviewCut: cut,
      serial: widget.serials[_seance.id],
      name: _name ? ref.read(userProvider)?.name : null,
      showPlace: _place,
      followMouse: followMouse,
    );
  }

  Future<void> _save(SeanceVisual visual, String? full) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      for (final image in [
        _pick(_posterChoices(visual), _poster) ?? visual.image,
        if (_background == ShareBackground.image)
          _pick(visual.backdrops, _backdrop),
      ].nonNulls) {
        await precacheImage(image, context, onError: (_, __) {});
        if (!mounted) return;
      }
      if (!mounted) return;
      final dir = await kinosPicturesDirectory('Historique');
      if (!mounted) return;
      final image = await renderOffscreen(
          context,
          FittedBox(
              fit: BoxFit.fill,
              child: SizedBox.fromSize(
                  size: AppHistoryLayout.storyDesign,
                  child: _story(visual, full))),
          AppHistoryLayout.storyExport);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes == null) throw StateError('PNG');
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
    final visual = watchSeanceVisual(ref, _seance,
        items: widget.items, chosen: chosen, allImages: true);
    final s = visual.seance;
    final review = s.review;
    final full = review == null
        ? null
        : ref.watch(letterboxdReviewTextProvider(review)).valueOrNull ??
            review.excerpt;
    final text = Theme.of(context).textTheme;
    final meta = AppTypography.meta.copyWith(color: AppColors.textSecondary);
    final image = _pick(_posterChoices(visual), _poster) ?? visual.image;
    final motion = AppMotion.enabled(context);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
        const SingleActivator(LogicalKeyboardKey.pageUp): () => _go(-1),
        const SingleActivator(LogicalKeyboardKey.pageDown): () => _go(1),
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
            _save(visual, full),
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): () =>
            _save(visual, full),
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
                                DateFormat('d MMMM y', 'fr').format(s.event.at),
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
                                              reframe: true)),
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
                _capsule(visual, full),
                const SizedBox(height: AppSpacing.xs),
                Text(
                    _savedIn != null
                        ? 'Enregistré dans ${_savedIn!.path}'
                        : _error != null
                            ? 'L\'enregistrement a échoué : $_error'
                            : '← → ou Pg↑ Pg↓ séance voisine · '
                                'Tab réglages · Ctrl S enregistrer · '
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

  /// À gauche, la critique : ce qu'on en garde, et le passage à la main.
  Widget _sidePanel(String? full, TextStyle meta) {
    if (full == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Text(
            'Pas de critique pour cette séance : le ticket montre '
            'la note.',
            style: meta),
      );
    }
    final units = reviewUnits(full);
    final picked = _picked[_seance.id] ?? _defaultPick(units);
    final choices = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _heading('CRITIQUE'),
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
                ShareCut.full => 'Toute la critique : l\'affiche rapetisse '
                    'pour lui laisser la place.',
                ShareCut.pick => 'Cliquez un paragraphe pour le prendre '
                    'en entier, ou une ligne, une phrase. Ce qui est '
                    'sauté devient […].',
              },
              style: meta),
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
  Widget _imagePanel(SeanceVisual visual) {
    final poster = _poster[_seance.id] ?? 0;
    final backdrop = _backdrop[_seance.id] ?? 0;
    final frame = _frame[_seance.id] ?? Alignment.center;
    final choices = _posterChoices(visual);
    Widget thumbs(List<ImageProvider> images, int selected,
            ValueChanged<int> onPick, double aspect) =>
        Wrap(spacing: AppSpacing.xs, runSpacing: AppSpacing.xs, children: [
          for (final (i, image) in images.indexed)
            _Thumb(
                image: image,
                aspect: aspect,
                selected: i == selected,
                onTap: () => setState(() => onPick(i))),
        ]);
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
              _heading(choices.length > 1
                  ? 'AFFICHE · ${choices.length} AU CHOIX'
                  : 'AFFICHE'),
              thumbs(choices, poster.clamp(0, choices.length - 1),
                  (i) => _poster[_seance.id] = i, 2 / 3),
              if (choices.length <= 1)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xxs),
                  child: Text('Hors de la bibliothèque : une seule image.',
                      style: AppTypography.meta
                          .copyWith(color: AppColors.textSecondary)),
                ),
              const SizedBox(height: AppSpacing.lg),
              _heading('CADRAGE · OU GLISSEZ L\'AFFICHE'),
              slider(
                  'Haut / bas',
                  frame.y,
                  (v) => setState(
                      () => _frame[_seance.id] = Alignment(frame.x, v))),
              slider(
                  'Gauche / droite',
                  frame.x,
                  (v) => setState(
                      () => _frame[_seance.id] = Alignment(v, frame.y))),
              if (frame != Alignment.center)
                TextButton(
                    onPressed: () => setState(() => _frame.remove(_seance.id)),
                    child: const Text('Recentrer')),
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
                const SizedBox(height: AppSpacing.sm),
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
                      (i) => _backdrop[_seance.id] = i, 16 / 9),
                ],
              ],
            ]),
      ),
    );
  }

  /// En bas, l'essentiel : la forme de l'image, ce qui y paraît, et
  /// l'enregistrement.
  Widget _capsule(SeanceVisual visual, String? full) {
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
                options: const {
                  ShareLayout.ticket: 'Ticket',
                  ShareLayout.poster: 'Affiche plein cadre',
                },
                onChanged: (v) => setState(() => _layout = v)),
            if (full != null) ...[
              divider(),
              _Segments<bool>(
                  label: 'Étoiles',
                  value: _show != ShareShow.review,
                  options: const {true: 'Oui', false: 'Non'},
                  onChanged: (v) => setState(() => _show = v
                      ? (_show == ShareShow.review ? ShareShow.both : _show)
                      : ShareShow.review)),
            ],
            divider(),
            _Toggle('Lieu',
                value: _place, onChanged: (v) => setState(() => _place = v)),
            _Toggle('Mon nom',
                value: _name, onChanged: (v) => setState(() => _name = v)),
            divider(),
            FilledButton(
              onPressed: _saving ? null : () => _save(visual, full),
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
                  child: Image(image: image, fit: BoxFit.cover)),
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
