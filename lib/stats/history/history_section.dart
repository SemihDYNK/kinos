import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart'
    show letterboxdReviewTextProvider;
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart' show MeshZone;
import 'package:kinos/widgets/shared/frosted_surface.dart';

import '../viewing_log.dart';
import '../viewing_stats.dart' show StatsPeriod;
import 'history_model.dart';
import 'history_providers.dart';
import 'history_share.dart';
import 'history_ticket.dart';

/// Ce qu'un ticket montre d'une séance une fois tout connu : le lieu (et
/// la séance spéciale) affiné par la date de sortie, l'image, la teinte.
class SeanceVisual {
  const SeanceVisual(
      {required this.seance,
      required this.tint,
      this.image,
      this.item,
      this.posters = const [],
      this.backdrops = const [],
      this.zones = const []});
  final Seance seance;
  final Color tint;
  final ImageProvider? image;
  final ItemBaseModel? item;

  /// Les affiches au choix (Jellyfin, TMDB), la première par défaut.
  final List<ImageProvider> posters;

  /// Les images de fond au choix.
  final List<ImageProvider> backdrops;

  /// Les couleurs de l'image, là où elles se trouvent : le verre du ticket
  /// les reflète.
  final List<MeshZone> zones;
}

List<ImageProvider> _distinct(Iterable<ImageData?> images) {
  final seen = <String>{};
  return [
    for (final image in images.nonNulls)
      if (seen.add(image.path)) image.imageProvider,
  ];
}

/// Lit, pour [seance], la fiche Jellyfin ([items], sinon demandée), la
/// fiche TMDB d'un film vu hors de la maison (sortie en salle, affiche),
/// puis la teinte de l'image.
SeanceVisual watchSeanceVisual(WidgetRef ref, Seance seance,
    {required Map<String, ItemBaseModel> items,
    required Map<String, SeanceVenue> chosen,
    bool allImages = false}) {
  final event = seance.event;
  final id = event.jellyfinId;
  // Sans identifiant Jellyfin (Letterboxd seul), le film de la
  // bibliothèque, s'il y est, par son identifiant TMDB.
  final item = id == null
      ? (event.isMovie && event.tmdbId != null
          ? ref.watch(libraryFilmsByTmdbProvider)[event.tmdbId]
          : null)
      : items[id] ?? ref.watch(seanceItemProvider(id)).valueOrNull;
  final home = seance.venue == SeanceVenue.home;
  final film = event.isMovie &&
          event.tmdbId != null &&
          (!home || item == null || allImages)
      ? ref.watch(seanceFilmProvider(event.tmdbId!)).valueOrNull
      : null;
  // À la maison (lue dans Kinos ou Jellyfin, ou choisie) : rien à deviner.
  final venue = home
      ? SeanceVenue.home
      : venueOf(event, chosen: chosen[event.key], release: film?.release);
  final special = venue == SeanceVenue.cinema
      ? specialOf(event, release: film?.release, year: event.year)
      : classicOf(event, release: film?.release, year: event.year);
  final resolved = seance.copyWith(
      venue: venue,
      special: special?.$1,
      specialDetail: special?.$2,
      clearSpecial: special == null);
  ImageData? tmdb(String? path) =>
      path == null ? null : ImageData(path: path, key: path);
  final remote = allImages && item != null
      ? ref.watch(seanceRemoteImagesProvider(item.id)).valueOrNull
      : null;
  final posters = _distinct([
    item?.getPosters?.primary,
    item?.images?.primary,
    tmdb(film?.poster),
    ...?remote?.posters.map(tmdb),
  ]);
  final backdrops = _distinct([
    ...?item?.getPosters?.backDrop,
    ...?item?.images?.backDrop,
    tmdb(film?.backdrop),
    ...?remote?.backdrops.map(tmdb),
  ]);
  final image = posters.firstOrNull;
  final key = (
    id: 'seance:${id ?? event.tmdbId ?? event.identity}',
    image: image,
  );
  final tint = image == null
      ? AppColors.heroFallback
      : ref.watch(seanceTintProvider((id: key.id, image: image))).valueOrNull ??
          AppColors.heroFallback;
  final zones = image == null
      ? const <MeshZone>[]
      : ref
              .watch(seanceZonesProvider((id: key.id, image: image)))
              .valueOrNull ??
          const <MeshZone>[];
  return SeanceVisual(
      seance: resolved,
      tint: tint,
      zones: zones,
      image: image,
      item: item,
      posters: posters,
      backdrops: backdrops);
}

/// Les filtres de l'historique.
enum HistoryFilter {
  all('Tout'),
  movies('Films'),
  episodes('Épisodes'),
  away('Ailleurs'),
  rewatch('Revus'),
  reviewed('Avec critique');

  const HistoryFilter(this.label);
  final String label;

  bool accepts(Seance s) => switch (this) {
        all => true,
        movies => s.event.isMovie,
        episodes => !s.event.isMovie,
        away => s.venue != SeanceVenue.home,
        rewatch => s.rewatch,
        reviewed => s.review != null,
      };
}

/// « N° 2026-0112 » : le rang de chaque séance dans son année.
Map<String, String> seanceSerials(List<Seance> seances) {
  final byYear = <int, int>{};
  final serials = <String, String>{};
  for (final s in seances.reversed) {
    final year = s.event.at.year;
    final n = byYear[year] = (byYear[year] ?? 0) + 1;
    serials[s.id] = 'N° $year-${n.toString().padLeft(4, '0')}';
  }
  return serials;
}

/// Toutes les séances du journal, avec leur note et leur critique.
List<Seance> watchSeances(WidgetRef ref, List<ViewingEvent> events,
    {Map<String, ItemBaseModel> items = const {}}) {
  final chosen = ref.watch(seanceVenuesProvider).valueOrNull ?? const {};
  final reviews =
      ref.watch(myLetterboxdReviewsProvider).valueOrNull ?? const {};
  final ratings = ref.watch(kinosRatingsProvider);
  return buildSeances(events,
      chosen: chosen,
      ratingOf: (e) => e.isMovie ? ratings[e.identity]?.value : null,
      reviews: reviews,
      played: {
        for (final MapEntry(:key, :value) in items.entries)
          if (value.userData.lastPlayed case final at?) key: at.toLocal(),
      });
}

/// L'historique : chaque séance de la période en ticket, la plus récente
/// d'abord, dans une bande qui défile. Au focus, le jour du ticket
/// s'allume dans « Jour par jour » ([focusedDay]).
class HistorySection extends ConsumerStatefulWidget {
  const HistorySection({
    required this.events,
    required this.period,
    required this.items,
    required this.focusedDay,
    super.key,
  });

  final List<ViewingEvent> events;
  final StatsPeriod period;
  final Map<String, ItemBaseModel> items;
  final ValueNotifier<DateTime?> focusedDay;

  @override
  ConsumerState<HistorySection> createState() => _HistorySectionState();
}

class _HistorySectionState extends ConsumerState<HistorySection> {
  HistoryFilter _filter = HistoryFilter.all;
  final _scroll = ScrollController();

  /// La position visée : un second appui pendant le glissement part d'elle.
  double? _target;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(HistorySection old) {
    super.didUpdateWidget(old);
    if (old.period != widget.period && _scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  /// Une page de tickets à gauche ou à droite (chevrons, molette).
  Future<void> _move(double delta) async {
    if (!_scroll.hasClients) return;
    final target = ((_target ?? _scroll.offset) + delta)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    if (!AppMotion.enabled(context)) {
      _scroll.jumpTo(target);
      return;
    }
    _target = target;
    await _scroll.animateTo(target,
        duration: AppDurations.rowScroll, curve: AppMotion.easeOut);
    if (_target == target) _target = null;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final all = watchSeances(ref, widget.events, items: widget.items);
    final serials = seanceSerials(all);
    final chosen = ref.watch(seanceVenuesProvider).valueOrNull ?? const {};
    final inPeriod =
        all.where((s) => widget.period.contains(s.event.at)).toList();
    final shown = inPeriod.where(_filter.accepts).toList();
    final meta = AppTypography.meta.copyWith(color: AppColors.textSecondary);

    // Le nom du mois avant la première séance de chaque mois.
    final entries = <Object>[];
    String? month;
    for (final s in shown) {
      final label = s.event.precision == DatePrecision.year
          ? '${s.event.at.year}'
          : DateFormat(widget.period.year == null ? 'MMMM y' : 'MMMM', 'fr')
              .format(s.event.at);
      if (label != month) entries.add(label.toUpperCase());
      month = label;
      entries.add(s);
    }
    // La place du soulèvement au survol, au-dessus et au-dessous.
    const lift = AppSpacing.md;
    final bandHeight =
        AppHistoryLayout.ticketHeight + FocusRing.boxInset(context) + lift * 2;

    void open(Seance seance) => showSeanceShare(context,
        seances: shown,
        index: shown.indexOf(seance),
        items: widget.items,
        serials: serials);

    final band = shown.isEmpty
        ? Padding(
            key: ValueKey('empty:$_filter'),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
            child: Text(
                inPeriod.isEmpty
                    ? 'Aucune séance sur cette période.'
                    : 'Aucune séance pour ce filtre.',
                style: meta),
          )
        : SizedBox(
            key: ValueKey('band:$_filter:${widget.period}'),
            height: bandHeight,
            child: LayoutBuilder(
              builder: (context, constraints) => Listener(
                // La molette fait défiler la bande quand la page ne le
                // fait pas : Maj + molette, ou le pavé tactile de côté.
                onPointerSignal: (event) {
                  if (event is PointerScrollEvent &&
                      event.scrollDelta.dx.abs() > event.scrollDelta.dy.abs()) {
                    _scroll.jumpTo((_scroll.offset + event.scrollDelta.dx)
                        .clamp(0.0, _scroll.position.maxScrollExtent));
                  }
                },
                child: FocusTraversalGroup(
                  child: ListView.builder(
                    controller: _scroll,
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(
                        right: AppSpacing.xxl, top: lift, bottom: lift),
                    itemCount: entries.length,
                    itemBuilder: (context, i) {
                      final entry = entries[i];
                      final child = entry is String
                          ? Padding(
                              padding: EdgeInsets.only(
                                  left: i == 0 ? 0 : AppHistoryLayout.gap,
                                  right: AppSpacing.xs),
                              child: SizedBox(
                                width: AppHistoryLayout.monthColumn,
                                child: RotatedBox(
                                  quarterTurns: 3,
                                  child: Center(
                                    child: Text(entry,
                                        style: AppTypography.meta.copyWith(
                                            letterSpacing: 3,
                                            color: AppColors.textPrimary)),
                                  ),
                                ),
                              ),
                            )
                          : Padding(
                              padding: const EdgeInsets.only(
                                  right: AppHistoryLayout.gap - AppSpacing.xs),
                              child: SeanceTile(
                                seance: entry as Seance,
                                serial: serials[entry.id],
                                items: widget.items,
                                chosen: chosen,
                                focusedDay: widget.focusedDay,
                                onOpen: () => open(entry),
                              ),
                            );
                      return _Arrival(index: i, child: child);
                    },
                  ),
                ),
              ),
            ),
          );

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: Wrap(
              spacing: AppSpacing.lg,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Historique', style: text.headlineMedium),
                Wrap(
                    spacing: AppSpacing.xxs,
                    runSpacing: AppSpacing.xxs,
                    children: [
                      for (final f in HistoryFilter.values)
                        _FilterChip(f.label,
                            selected: _filter == f,
                            onTap: () => setState(() => _filter = f)),
                    ]),
              ],
            ),
          ),
          if (shown.isNotEmpty)
            for (final direction in [-1, 1])
              FocusRing(
                borderRadius: AppRadii.controlBorder,
                onActivate: () =>
                    _move(direction * MediaQuery.sizeOf(context).width * .6),
                child: ExcludeFocus(
                  child: IconButton(
                    onPressed: () => _move(
                        direction * MediaQuery.sizeOf(context).width * .6),
                    tooltip: direction < 0 ? 'Plus récentes' : 'Plus anciennes',
                    icon: Icon(direction < 0
                        ? Icons.chevron_left
                        : Icons.chevron_right),
                  ),
                ),
              ),
        ]),
        const SizedBox(height: AppSpacing.xs),
        AnimatedSwitcher(
          duration: AppMotion.enabled(context)
              ? AppDurations.pageSwap
              : Duration.zero,
          switchInCurve: AppMotion.swapIn,
          switchOutCurve: AppMotion.swapOut,
          layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topLeft,
              children: [...previous, if (current != null) current]),
          child: band,
        ),
      ]),
    );
  }
}

/// L'entrée d'un ticket dans la bande : un léger glissé, en cascade sur
/// les premiers.
class _Arrival extends StatelessWidget {
  const _Arrival({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!AppMotion.enabled(context) || index > 8) return child;
    final step = AppHistoryLayout.arrivalStagger * index;
    final total = AppDurations.pageSwap + step;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(step.inMilliseconds / total.inMilliseconds, 1,
          curve: AppMotion.enterCurve),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
            offset: Offset(AppHistoryLayout.arrivalOffset * (1 - t), 0),
            child: child),
      ),
      child: child,
    );
  }
}

/// Un ticket de séance, avec ses gestes : clic ou Entrée l'ouvre en grand,
/// P le partage, F ouvre la fiche, L la critique, clic droit le menu.
class SeanceTile extends ConsumerWidget {
  const SeanceTile({
    required this.seance,
    required this.serial,
    required this.items,
    required this.chosen,
    required this.onOpen,
    this.focusedDay,
    this.showFiche = true,
    this.revealOnFocus = true,
    super.key,
  });

  /// Au focus, faire défiler la bande jusqu'au ticket.
  final bool revealOnFocus;

  final Seance seance;
  final String? serial;
  final Map<String, ItemBaseModel> items;
  final Map<String, SeanceVenue> chosen;

  /// Le jour du ticket, allumé dans « Jour par jour » au survol ou au focus.
  final ValueNotifier<DateTime?>? focusedDay;

  /// Sur la fiche du film elle-même, « Ouvrir la fiche » ne mène nulle part.
  final bool showFiche;

  /// Ouvre le ticket en plein cadre, pour le partager.
  final VoidCallback onOpen;

  static const _menuKeys = [
    SingleActivator(LogicalKeyboardKey.contextMenu),
    SingleActivator(LogicalKeyboardKey.f10, shift: true),
  ];

  /// Retourne le ticket : du recto (l'affiche) au verso, et retour.
  void _flip(WidgetRef ref) => ref.read(flippedSeancesProvider.notifier).update(
      (ids) => ids.contains(seance.id)
          ? ({...ids}..remove(seance.id))
          : {...ids, seance.id});

  /// La critique entière : le ticket se retourne côté verso (c'est lui qui
  /// grandit, et lui qui revient), puis s'agrandit pour la lire.
  void _read(BuildContext context, WidgetRef ref, SeanceVisual visual) {
    ref
        .read(flippedSeancesProvider.notifier)
        .update((ids) => {...ids, seance.id});
    showSeanceReview(context, visual, serial: serial);
  }

  Future<void> _setVenue(WidgetRef ref, SeanceVenue? venue) async {
    await ref.read(seanceVenueStoreProvider)?.set(seance.id, venue);
    ref.invalidate(seanceVenuesProvider);
  }

  Future<void> _menu(BuildContext context, WidgetRef ref, SeanceVisual visual,
      Offset at) async {
    final s = visual.seance;
    final item = visual.item;
    final review = s.review;
    final manual = chosen.containsKey(s.id);
    final flipped = ref.read(flippedSeancesProvider).contains(s.id);
    PopupMenuItem<VoidCallback> line(String label, VoidCallback action,
            {String? key, bool checked = false}) =>
        PopupMenuItem<VoidCallback>(
          value: action,
          child: Row(children: [
            SizedBox(
                width: AppSpacing.lg,
                child: checked
                    ? const Icon(Icons.check_rounded, size: AppSpacing.md)
                    : null),
            Expanded(child: Text(label)),
            if (key != null)
              Text(key,
                  style: AppTypography.meta
                      .copyWith(color: AppColors.textSecondary)),
          ]),
        );
    final chosenAction = await showGlassMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      constraints: const BoxConstraints(
          minWidth: AppMenu.minWidth, maxWidth: AppMenu.maxWidth),
      items: [
        line('Ouvrir et partager le ticket', onOpen, key: 'Entrée'),
        line(
            flipped ? 'Montrer le recto' : 'Montrer le verso', () => _flip(ref),
            key: 'R'),
        if (item != null && showFiche)
          line('Ouvrir la fiche', () => item.navigateTo(context, ref: ref),
              key: 'F'),
        if (review != null)
          line('Lire la critique', () => _read(context, ref, visual), key: 'L'),
        const PopupMenuDivider(height: 3),
        for (final venue in SeanceVenue.values)
          line(
              switch (venue) {
                SeanceVenue.home => 'Vu à la maison',
                SeanceVenue.cinema => 'Vu au cinéma',
                SeanceVenue.elsewhere => 'Vu ailleurs',
              },
              () => _setVenue(ref, venue),
              checked: s.venue == venue),
        if (manual) line('Lieu deviné par Kinos', () => _setVenue(ref, null)),
      ],
    );
    chosenAction?.call();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visual = watchSeanceVisual(ref, seance, items: items, chosen: chosen);
    final s = visual.seance;
    final review = s.review;
    const size =
        Size(AppHistoryLayout.ticketWidth, AppHistoryLayout.ticketHeight);
    final item = visual.item;
    void fiche() => item?.navigateTo(context, ref: ref);
    void read() => _read(context, ref, visual);
    final verso =
        ref.watch(flippedSeancesProvider.select((ids) => ids.contains(s.id)));
    SeanceTicket face(TicketLayout layout) => SeanceTicket(
          seance: s,
          tint: visual.tint,
          zones: visual.zones,
          image: visual.image,
          originalTitle: item?.originalTitle,
          layout: layout,
          size: size,
          serial: serial,
          review: review?.excerpt,
          more: review != null &&
              (review.truncated ||
                  review.excerpt.length > AppHistoryLayout.longReview),
          onMore: read,
        );
    void atTicket() {
      final box = context.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      _menu(context, ref, visual,
          box.localToGlobal(box.size.center(Offset.zero)));
    }

    final day = DateTime(s.event.at.year, s.event.at.month, s.event.at.day);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyP): onOpen,
        const SingleActivator(LogicalKeyboardKey.keyR): () => _flip(ref),
        if (item != null && showFiche)
          const SingleActivator(LogicalKeyboardKey.keyF): fiche,
        if (review != null)
          const SingleActivator(LogicalKeyboardKey.keyL): read,
        for (final key in _menuKeys) key: atTicket,
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (focused) {
            focusedDay?.value = s.event.knowsDay ? day : null;
            if (revealOnFocus) {
              Scrollable.ensureVisible(context,
                  alignment: .3,
                  duration: AppMotion.enabled(context)
                      ? AppDurations.rowScroll
                      : Duration.zero,
                  curve: AppMotion.easeOut);
            }
          } else if (focusedDay?.value == day) {
            focusedDay?.value = null;
          }
        },
        child: MouseRegion(
          onEnter: (_) => focusedDay?.value = s.event.knowsDay ? day : null,
          onExit: (_) {
            if (focusedDay?.value == day) focusedDay?.value = null;
          },
          child: GestureDetector(
            onSecondaryTapDown: (d) =>
                _menu(context, ref, visual, d.globalPosition),
            child: Semantics(
              label: '${seanceTitle(s.event)}, '
                  '${DateFormat('d MMMM y', 'fr').format(s.event.at)}',
              child: FocusRing(
                borderRadius:
                    BorderRadius.circular(AppHistoryLayout.radius + 2),
                posterMotion: true,
                onActivate: onOpen,
                child: Hero(
                  tag: seanceHeroTag(s),
                  flightShuttleBuilder: seanceHeroShuttle,
                  child: TicketFlip(
                    verso: verso,
                    recto: face(TicketLayout.recto),
                    back: face(TicketLayout.verso),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Une puce de filtre.
class _FilterChip extends StatelessWidget {
  const _FilterChip(this.label, {required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: FocusRing(
          borderRadius: AppRadii.controlBorder,
          onActivate: onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: selected ? AppColors.textPrimary : Colors.transparent,
              border: Border.all(
                  color: selected
                      ? AppColors.textPrimary
                      : AppColors.borderStrong),
              borderRadius: AppRadii.controlBorder,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
              child: Text(label,
                  style: AppTypography.meta.copyWith(
                      color: selected
                          ? AppColors.background
                          : AppColors.textPrimary)),
            ),
          ),
        ),
      );
}

/// La critique entière : le ticket de la bande grandit (héros) jusqu'à la
/// fenêtre de lecture, son verso agrandi, la critique qui défile dans sa
/// case. Échap, un clic à côté ou « Fermer » le renvoie à sa place.
Future<void> showSeanceReview(BuildContext context, SeanceVisual visual,
    {String? serial}) {
  if (visual.seance.review == null) return Future.value();
  final motion = AppMotion.enabled(context);
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
    opaque: false,
    barrierColor: AppColors.scrim.withValues(alpha: .6),
    transitionDuration: motion ? AppDurations.pageSwap : Duration.zero,
    reverseTransitionDuration: motion ? AppDurations.selection : Duration.zero,
    pageBuilder: (_, __, ___) => _SeanceReader(visual: visual, serial: serial),
    // Le bouton se fond ; le ticket vole (héros).
    transitionsBuilder: (_, animation, __, child) => FadeTransition(
        opacity: CurvedAnimation(
            parent: animation,
            curve: AppMotion.enterCurve,
            reverseCurve: AppMotion.exitCurve),
        child: child),
  ));
}

class _SeanceReader extends ConsumerStatefulWidget {
  const _SeanceReader({required this.visual, this.serial});
  final SeanceVisual visual;
  final String? serial;

  @override
  ConsumerState<_SeanceReader> createState() => _SeanceReaderState();
}

class _SeanceReaderState extends ConsumerState<_SeanceReader> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Les flèches et les pages font défiler la critique.
  void _by(double lines) {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    final to = (p.pixels + lines * AppHistoryLayout.versoReview * 1.5)
        .clamp(p.minScrollExtent, p.maxScrollExtent);
    if (AppMotion.enabled(context)) {
      _scroll.animateTo(to,
          duration: AppDurations.hover, curve: AppMotion.enterCurve);
    } else {
      _scroll.jumpTo(to);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visual = widget.visual;
    final s = visual.seance;
    final review = s.review!;
    final text = ref.watch(letterboxdReviewTextProvider(review)).valueOrNull ??
        review.excerpt;
    const base =
        Size(AppHistoryLayout.ticketWidth, AppHistoryLayout.ticketHeight);
    final screen = MediaQuery.sizeOf(context);
    final height = (screen.height * AppHistoryLayout.readerHeight)
        .clamp(base.height, base.height * AppHistoryLayout.readerMaxScale)
        .toDouble();
    final size = Size(height * base.width / base.height, height);
    void close() => Navigator.of(context).pop();
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): close,
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _by(3),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _by(-3),
        const SingleActivator(LogicalKeyboardKey.pageDown): () => _by(15),
        const SingleActivator(LogicalKeyboardKey.pageUp): () => _by(-15),
      },
      child: GestureDetector(
        // Un clic à côté du ticket le renvoie à sa place.
        behavior: HitTestBehavior.opaque,
        onTap: close,
        child: Center(
          child: GestureDetector(
            onTap: () {},
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Hero(
                tag: seanceHeroTag(s),
                flightShuttleBuilder: seanceHeroShuttle,
                child: SizedBox.fromSize(
                  size: size,
                  child: FittedBox(
                    child: SizedBox.fromSize(
                      size: base,
                      child: SeanceTicket(
                        seance: s,
                        tint: visual.tint,
                        zones: visual.zones,
                        image: visual.image,
                        originalTitle: visual.item?.originalTitle,
                        layout: TicketLayout.verso,
                        size: base,
                        serial: widget.serial,
                        review: text,
                        fullReview: true,
                        reviewScroll: _scroll,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextButton(
                  autofocus: true,
                  onPressed: close,
                  child: const Text('Fermer (Échap)')),
            ]),
          ),
        ),
      ),
    );
  }
}
