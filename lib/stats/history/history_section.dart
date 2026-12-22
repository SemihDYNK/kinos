import 'dart:io' show File;
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart'
    show
        DiaryRefresh,
        DiaryRefreshKind,
        letterboxdDiaryRefreshProvider,
        letterboxdDiarySyncProvider,
        letterboxdFriendsAccountProvider,
        letterboxdReviewTextProvider;
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/profiles/servers/open_elsewhere.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_item_resolver.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/routes/auto_router.gr.dart' show CollectionRoute;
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
      this.origin,
      this.posters = const [],
      this.backdrops = const [],
      this.zones = const [],
      this.logo,
      this.seasonPosters = const [],
      this.seasonEnd,
      this.seasonChoices = const {},
      this.seasonShown = const {},
      this.seasonSeriesId,
      this.posterKeys = const [],
      this.backdropKeys = const [],
      this.posterKey,
      this.frame = Alignment.center});
  final Seance seance;

  /// Les chemins de [posters] et [backdrops], dans le même ordre ; celui de
  /// l'affiche montrée, et son cadrage (choisis au partage).
  final List<String> posterKeys;
  final List<String> backdropKeys;
  final String? posterKey;
  final Alignment frame;
  final Color tint;
  final ImageProvider? image;
  final ItemBaseModel? item;

  /// Le titre sur le serveur où il a été vu, quand il n'est pas sur celui
  /// qui est ouvert.
  final OriginTitle? origin;

  /// Les affiches au choix (Jellyfin, TMDB), la première par défaut.
  final List<ImageProvider> posters;

  /// Les images de fond au choix.
  final List<ImageProvider> backdrops;

  /// Les couleurs de l'image, là où elles se trouvent : le verre du ticket
  /// les reflète.
  final List<MeshZone> zones;

  /// Le logo du film (la dorure du jour de sortie).
  final ImageProvider? logo;

  /// Les affiches des saisons, dans l'ordre (le dernier épisode d'une
  /// série terminée).
  final List<ImageProvider> seasonPosters;

  /// Ce que le ticket d'une fin de saison ou de série sait de la série.
  final SeasonEndInfo? seasonEnd;

  /// Les affiches au choix de chaque saison du ticket (au partage), le
  /// chemin de celle qui est montrée, et la série : on retient le choix
  /// par saison, pour son ticket et pour la fin de série.
  final Map<int, List<ImageData>> seasonChoices;
  final Map<int, String?> seasonShown;
  final String? seasonSeriesId;
}

List<ImageData> _distinct(Iterable<ImageData?> images) {
  final seen = <String>{};
  return [
    for (final image in images.nonNulls)
      if (seen.add(image.path)) image,
  ];
}

/// Ce que la fiche du film (Jellyfin, TMDB) et celle de la série disent
/// d'une séance : son lieu et sa matière une fois tout connu. Sans image ni
/// teinte, donc assez léger pour toute la collection.
class _SeanceFacts {
  const _SeanceFacts(
      {required this.settled,
      required this.open,
      required this.ratingIdentity,
      required this.item,
      required this.film,
      required this.seriesId,
      required this.ends,
      required this.end,
      required this.isFinale,
      required this.resolved,
      required this.localId,
      required this.origin});

  /// Le titre sur le serveur ouvert, ou sur celui où il a été vu.
  final String? localId;
  final OriginTitle? origin;
  final bool settled;
  final bool open;
  final String? ratingIdentity;
  final ItemBaseModel? item;
  final SeanceFilm? film;
  final String? seriesId;
  final SeriesEnds? ends;
  final SeasonEnd? end;
  final bool isFinale;
  final Seance resolved;
}

_SeanceFacts _watchSeanceFacts(WidgetRef ref, Seance seance,
    {required Map<String, ItemBaseModel> items,
    required Map<String, SeanceVenue> chosen,
    bool allImages = false}) {
  final event = seance.event;
  // Ce qui n'est pas encore arrivé (ou a échoué) : rien à garder du résultat.
  var settled = true;
  T? read<T>(AsyncValue<T> value) {
    if (!value.hasValue) settled = false;
    return value.valueOrNull;
  }

  // Vue sur un autre serveur : le titre d'ici, s'il y est.
  final season = ref.watch(serverItemResolverProvider).season(event);
  final id = watchLocalId(ref, event);
  if (season != null) read(ref.watch(localEpisodesProvider(season)));
  // Sans identifiant Jellyfin (Letterboxd seul), le film de la
  // bibliothèque, s'il y est, par son identifiant TMDB.
  final item = id == null
      ? (event.jellyfinId == null && event.isMovie && event.tmdbId != null
          ? ref.watch(libraryFilmsByTmdbProvider)[event.tmdbId]
          : null)
      : items[id] ??
          ref.watch(serverItemResolverProvider).film(event) ??
          read<ItemBaseModel?>(ref.watch(seanceItemProvider(id)));
  // Le titre n'est pas ici : là où il a été vu.
  final origin =
      id == null ? ref.watch(serverItemResolverProvider).originOf(event) : null;
  final home = seance.venue == SeanceVenue.home;
  // Une séance du journal Letterboxd que Jellyfin a « lue » : à la maison
  // d'après la source, mais au cinéma si elle date des premiers jours de la
  // sortie en salle. Il faut alors la date de sortie.
  final doubtful = home &&
      chosen[event.key] == null &&
      event.isMovie &&
      event.tmdbId != null &&
      event.sources.contains(ViewingSource.letterboxd) &&
      !event.sources.contains(ViewingSource.kinos);
  final wantsFilm = event.isMovie &&
      event.tmdbId != null &&
      (!home || doubtful || item == null || allImages);
  final film =
      wantsFilm ? read(ref.watch(seanceFilmProvider(event.tmdbId!))) : null;
  // À la maison (lue dans Kinos ou Jellyfin, ou choisie) : rien à deviner.
  final venue = !home
      ? venueOf(event, chosen: chosen[event.key], release: film?.release)
      : doubtful && venueOf(event, release: film?.release) == SeanceVenue.cinema
          ? SeanceVenue.cinema
          : SeanceVenue.home;
  // La fin d'une saison, ou de la série terminée : son dernier épisode.
  final seriesId = item is EpisodeModel ? item.parentId : null;
  final ends =
      seriesId == null ? null : read(ref.watch(seriesEndsProvider(seriesId)));
  final end = ends?.endOf(event.season, event.episode);
  final isFinale = ends != null && end != null && ends.isFinale(end);
  final isSeasonEnd = ends != null && end != null && !isFinale;
  final special = pickSpecial([
    if (isFinale) (SeanceSpecial.seriesFinale, '${ends.seasons} saisons'),
    if (isSeasonEnd)
      (SeanceSpecial.seasonFinale, 'saison ${end.season} sur ${ends.seasons}'),
    if (venue == SeanceVenue.cinema)
      specialOf(event, release: film?.release, year: event.year)
    else
      classicOf(event, release: film?.release, year: event.year),
    oscarOf(event, original: item?.originalTitle),
  ]);
  // Le ticket de fin de série porte la note de la série entière : un
  // épisode n'a pas de note à lui.
  final seriesRating = isFinale
      ? ref.watch(kinosRatingsProvider)[ends.ratingIdentity]?.value
      : null;
  final resolved = seance.copyWith(
      rating: seriesRating,
      venue: venue,
      onPlex: ref.watch(serverItemResolverProvider).seenOnPlex(event),
      special: special?.$1,
      specialDetail: special?.$2,
      release: film?.release,
      runtimeMinutes: film?.runtime,
      clearSpecial: special == null);
  return _SeanceFacts(
      settled: settled,
      // Une série en cours, une sortie encore inconnue : ça peut changer.
      open: seriesId != null && ends?.ended != true ||
          wantsFilm && film?.release == null,
      ratingIdentity: isFinale ? ends.ratingIdentity : null,
      item: item,
      film: film,
      seriesId: seriesId,
      ends: ends,
      end: end,
      isFinale: isFinale,
      resolved: resolved,
      localId: id,
      origin: origin);
}

/// La séance telle que son ticket la montrera : lieu et matière affinés par
/// la sortie en salle et la fin de la série. Sans image ni teinte.
Seance watchResolvedSeance(WidgetRef ref, Seance seance,
        {required Map<String, ItemBaseModel> items,
        required Map<String, SeanceVenue> chosen}) =>
    _watchSeanceFacts(ref, seance, items: items, chosen: chosen).resolved;

/// [watchResolvedSeance] pour la Collection, qui garde le résultat : dit
/// aussi si tout est arrivé ([settled]) et si cela peut encore changer.
({Seance seance, bool settled, bool open, String? ratingIdentity})
    watchCollectionSeance(WidgetRef ref, Seance seance,
        {required Map<String, ItemBaseModel> items,
        required Map<String, SeanceVenue> chosen}) {
  final facts = _watchSeanceFacts(ref, seance, items: items, chosen: chosen);
  return (
    seance: facts.resolved,
    settled: facts.settled,
    open: facts.open,
    ratingIdentity: facts.ratingIdentity
  );
}

/// Lit, pour [seance], la fiche Jellyfin ([items], sinon demandée), la
/// fiche TMDB d'un film vu hors de la maison (sortie en salle, affiche),
/// puis la teinte de l'image.
/// Devant le chemin d'une affiche choisie sur le disque, dans la clé retenue.
const ownPosterPrefix = 'file:';

SeanceVisual watchSeanceVisual(WidgetRef ref, Seance seance,
    {required Map<String, ItemBaseModel> items,
    required Map<String, SeanceVenue> chosen,
    bool allImages = false,
    bool seasonCover = false}) {
  final facts = _watchSeanceFacts(ref, seance,
      items: items, chosen: chosen, allImages: allImages);
  final event = seance.event;
  final serverKey = ref.watch(activeServerKeyProvider);
  final id = facts.localId;
  final item = facts.item;
  final origin = facts.origin;
  final atOrigin =
      origin == null ? null : ref.watch(originPosterProvider(origin));
  final film = facts.film;
  final seriesId = facts.seriesId;
  final ends = facts.ends;
  final end = facts.end;
  final isFinale = facts.isFinale;
  final resolved = facts.resolved;
  ImageData? tmdb(String? path) =>
      path == null ? null : ImageData(path: path, key: path);
  // Toutes les images au choix (partage) : par Jellyfin pour un film de la
  // bibliothèque, par TMDB (clé facultative) pour un film qui n'y est pas.
  // Un profil qui n'est pas administrateur n'a pas la liste de Jellyfin :
  // la clé TMDB la complète, pour tous les films.
  final byJellyfin = !allImages || item == null
      ? null
      : ref.watch(seanceRemoteImagesProvider(item.id)).valueOrNull;
  final byTmdb = !allImages || !event.isMovie || event.tmdbId == null
      ? null
      : ref.watch(seanceTmdbImagesProvider(event.tmdbId!)).valueOrNull;
  final remote = (
    posters: [...?byJellyfin?.posters, ...?byTmdb?.posters],
    backdrops: [...?byJellyfin?.backdrops, ...?byTmdb?.backdrops],
  );
  final posters = _distinct([
    item?.getPosters?.primary,
    item?.images?.primary,
    atOrigin?.valueOrNull,
    tmdb(film?.poster),
    ...remote.posters.map(tmdb),
  ]);
  final backdrops = _distinct([
    ...?item?.getPosters?.backDrop,
    ...?item?.images?.backDrop,
    tmdb(film?.backdrop),
    ...remote.backdrops.map(tmdb),
  ]);
  final look = ref.watch(seanceLooksProvider).valueOrNull?[seance.id];
  final chosenPoster = look?.poster;
  // Une affiche à soi : un fichier du disque, mis devant celles du film.
  final own = chosenPoster != null && chosenPoster.startsWith(ownPosterPrefix)
      ? FileImage(File(chosenPoster.substring(ownPosterPrefix.length)))
      : null;
  // En tête d'une pile de saison : l'affiche de la saison.
  final cover =
      seasonCover && chosenPoster == null ? ends?.posters[event.season] : null;
  final shown = cover ??
      (chosenPoster != null && own == null
          ? ImageData(path: chosenPoster, key: chosenPoster)
          // Celle du serveur d'origine arrive : pas une autre en attendant.
          : atOrigin != null && atOrigin.isLoading
              ? null
              : posters.firstOrNull);
  final image = own ?? shown?.imageProvider;
  final key = (
    id: 'seance:${switch ((id, event.jellyfinId)) {
      (final id?, _) => serverKey.isEmpty ? id : '$serverKey:$id',
      (_, final id?) =>
        event.jellyfinServer.isEmpty ? id : '${event.jellyfinServer}:$id',
      _ => event.tmdbId ?? event.identity,
    }}',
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
  // Les affiches de saison : celle qu'on a retenue, sinon celle de Jellyfin ;
  // au partage, toutes celles qu'on peut choisir.
  final seasonNums = ends == null || end == null
      ? const <int>[]
      : isFinale
          ? (ends.posters.keys.toList()..sort())
          : [end.season];
  ImageData? seasonShown(int n) {
    final path = seriesId == null
        ? null
        : ref
            .watch(seanceLooksProvider)
            .valueOrNull?[seasonLookKey(seriesId, n, serverKey: serverKey)]
            ?.poster;
    return path != null ? ImageData(path: path, key: path) : ends?.posters[n];
  }

  final seasonChoices = <int, List<ImageData>>{};
  if (allImages && ends != null) {
    for (final n in seasonNums) {
      final id = ends.seasonIds[n];
      final urls = id == null
          ? null
          : ref
              .watch(seasonPosterChoicesProvider(
                  (seasonId: id, tmdbId: ends.tmdbId, season: n)))
              .valueOrNull;
      seasonChoices[n] = _distinct([ends.posters[n], ...?urls?.map(tmdb)]);
    }
  }
  return SeanceVisual(
      seance: resolved,
      tint: tint,
      zones: zones,
      image: image,
      item: item,
      origin: origin,
      posters: [if (own != null) own, for (final p in posters) p.imageProvider],
      backdrops: [for (final b in backdrops) b.imageProvider],
      posterKeys: [
        if (own != null) chosenPoster!,
        for (final p in posters) p.path
      ],
      backdropKeys: [for (final b in backdrops) b.path],
      posterKey: own != null ? chosenPoster : shown?.path,
      frame: look?.frame ?? Alignment.center,
      logo: item?.images?.logo?.imageProvider,
      seasonPosters: [
        for (final n in seasonNums)
          if (seasonShown(n)?.imageProvider case final p?) p,
      ],
      seasonChoices: seasonChoices,
      seasonShown: {for (final n in seasonNums) n: seasonShown(n)?.path},
      seasonSeriesId: seriesId,
      seasonEnd: switch ((ends, end)) {
        (final ends?, final end?) => SeasonEndInfo(
            season: end.season,
            seasons: ends.seasons,
            episodes: end.episodes,
            totalEpisodes: ends.episodes,
            span: ends.span,
            studios: ends.studios,
            cast: ends.cast),
        _ => null,
      });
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
    if (!s.event.knowsYear) continue;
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
  final formats = ref.watch(seanceFormatsProvider).valueOrNull ?? const {};
  final quotes = ref.watch(seanceQuotesProvider).valueOrNull ?? const {};
  final seances = buildSeances(events,
      chosen: chosen,
      ratingOf: (e) => e.isMovie ? ratings[e.identity]?.value : null,
      reviews: reviews,
      serverKey: ref.watch(activeServerKeyProvider),
      played: {
        for (final MapEntry(:key, :value) in items.entries)
          if (value.userData.lastPlayed case final at?) key: at.toLocal(),
      });
  if (formats.isEmpty && quotes.isEmpty) return seances;
  return [
    for (final s in seances)
      s.copyWith(format: formats[s.id], quote: quotes[s.id]),
  ];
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
                        HistoryFilterChip(f.label,
                            selected: _filter == f,
                            onTap: () => setState(() => _filter = f)),
                    ]),
              ],
            ),
          ),
          // Tous les tickets, pas seulement ceux de la période.
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: HistoryFilterChip('Tout voir ›',
                selected: false,
                onTap: () => context.router.push(const CollectionRoute())),
          ),
          // Relire son journal Letterboxd tout de suite : un film vu au
          // cinéma et noté en sortant de la salle a son ticket sans
          // attendre la relecture habituelle.
          if (ref.watch(letterboxdFriendsAccountProvider).valueOrNull != null)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.sm),
              child: _RefreshChip(
                  result: ref.watch(letterboxdDiaryRefreshProvider),
                  busy: ref.watch(letterboxdDiarySyncProvider),
                  onTap: () => ref
                      .read(letterboxdDiarySyncProvider.notifier)
                      .sync(force: true)),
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
    this.seasonCover = false,
    this.openLabel = 'Ouvrir et partager le ticket',
    super.key,
  });

  /// L'affiche de la saison plutôt que celle de la série.
  final bool seasonCover;

  /// Ce que fait [onOpen], tel que le menu le nomme.
  final String openLabel;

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

  Future<void> _setFormat(WidgetRef ref, SeanceFormat? format) async {
    await ref.read(seanceFormatStoreProvider)?.set(seance.id, format);
    ref.invalidate(seanceFormatsProvider);
  }

  /// Le format de la projection : un second menu, depuis « Format… ».
  Future<void> _pickFormat(
      BuildContext context, WidgetRef ref, Seance s, Offset at) async {
    PopupMenuItem<SeanceFormat?> entry(String label, SeanceFormat? value) =>
        PopupMenuItem<SeanceFormat?>(
          value: value,
          child: Row(children: [
            SizedBox(
                width: AppSpacing.lg,
                child: s.format == value
                    ? const Icon(Icons.check_rounded, size: AppSpacing.md)
                    : null),
            Expanded(child: Text(label)),
          ]),
        );
    final picked = await showGlassMenu<SeanceFormat?>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      constraints: const BoxConstraints(
          minWidth: AppMenu.minWidth, maxWidth: AppMenu.maxWidth),
      items: [
        entry('Aucun format', null),
        const PopupMenuDivider(height: 3),
        for (final f in SeanceFormat.values) entry(f.label, f),
      ],
    );
    if (!context.mounted || picked == null && s.format == null) return;
    await _setFormat(ref, picked);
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
        line(openLabel, onOpen, key: 'Entrée'),
        line(
            flipped ? 'Montrer le recto' : 'Montrer le verso', () => _flip(ref),
            key: 'R'),
        if (item != null && showFiche)
          line('Ouvrir la fiche', () => item.navigateTo(context, ref: ref),
              key: 'F')
        else if (visual.origin case final origin? when showFiche)
          line('Ouvrir sur ${origin.server.label}',
              () => openTitleOn(context, ref, origin),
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
        if (s.venue == SeanceVenue.cinema) ...[
          const PopupMenuDivider(height: 3),
          line(
              s.format == null
                  ? 'Format de projection…'
                  : 'Format : ${s.format!.label}…',
              () => _pickFormat(context, ref, s, at)),
        ],
      ],
    );
    chosenAction?.call();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visual = watchSeanceVisual(ref, seance,
        items: items, chosen: chosen, seasonCover: seasonCover);
    final s = visual.seance;
    final review = s.review;
    const size =
        Size(AppHistoryLayout.ticketWidth, AppHistoryLayout.ticketHeight);
    final item = visual.item;
    final origin = item == null ? visual.origin : null;
    void fiche() => origin == null
        ? item?.navigateTo(context, ref: ref)
        : askOpenTitleOn(context, ref,
            title: origin, name: seanceTitle(s.event));
    void read() => _read(context, ref, visual);
    final verso =
        ref.watch(flippedSeancesProvider.select((ids) => ids.contains(s.id)));
    SeanceTicket face(TicketLayout layout) => SeanceTicket(
          seance: s,
          tint: visual.tint,
          zones: visual.zones,
          image: visual.image,
          imageAlignment: visual.frame,
          originalTitle: item?.originalTitle,
          layout: layout,
          size: size,
          serial: serial,
          headIndent: AppHistoryLayout.flipButton,
          logo: visual.logo,
          seasonPosters: visual.seasonPosters,
          seasonEnd: visual.seasonEnd,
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
        if ((item != null || origin != null) && showFiche)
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
                child: Stack(children: [
                  Hero(
                    tag: seanceHeroTag(s),
                    flightShuttleBuilder: seanceHeroShuttle,
                    child: TicketFlip(
                      verso: verso,
                      recto: face(TicketLayout.recto),
                      back: face(TicketLayout.verso),
                    ),
                  ),
                  Positioned(
                    left: AppHistoryLayout.flipInset,
                    top: AppHistoryLayout.flipInset,
                    child: _FlipButton(onTap: () => _flip(ref)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// La flèche du coin : retourne le ticket (R au clavier, sur le ticket
/// choisi).
class _FlipButton extends StatefulWidget {
  const _FlipButton({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_FlipButton> createState() => _FlipButtonState();
}

class _FlipButtonState extends State<_FlipButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Retourner  R',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: AppDurations.hover,
              width: AppHistoryLayout.flipButton,
              height: AppHistoryLayout.flipButton,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.scrim.withValues(alpha: _hover ? .7 : .45),
                border: Border.all(
                    color: AppColors.textPrimary
                        .withValues(alpha: _hover ? .5 : .2)),
              ),
              child: Icon(Icons.redo_rounded,
                  size: AppHistoryLayout.flipIcon,
                  color: AppColors.textPrimary
                      .withValues(alpha: _hover ? 1 : .85)),
            ),
          ),
        ),
      );
}

/// Une puce de filtre.
/// « Relire Letterboxd » : seulement le flux de son journal, pas les amis.
class _RefreshChip extends StatelessWidget {
  const _RefreshChip(
      {required this.busy, required this.onTap, required this.result});
  final bool busy;
  final VoidCallback onTap;

  /// Ce que la dernière relecture a trouvé, lu à côté du bouton.
  final DiaryRefresh? result;

  /// Le résultat en une ligne : ce qui est arrivé, ou pourquoi rien.
  String? _line() {
    final r = result;
    if (r == null) return null;
    return switch (r.kind) {
      DiaryRefreshKind.found => r.count == 1
          ? '1 nouvelle séance lue'
          : '${r.count} nouvelles séances lues',
      DiaryRefreshKind.upToDate => 'Déjà à jour',
      DiaryRefreshKind.offline => 'Hors ligne',
      DiaryRefreshKind.failed => 'Lecture impossible, réessayez plus tard',
      DiaryRefreshKind.paused => 'Letterboxd demande de patienter, jusqu\'à '
          '${DateFormat('HH:mm', 'fr').format(r.until ?? DateTime.now())}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final line = _line();
    final failed = result?.kind == DiaryRefreshKind.failed ||
        result?.kind == DiaryRefreshKind.paused;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      // Le résultat se lit à gauche du bouton : un fondu, jamais deux
      // textes superposés.
      AnimatedSwitcher(
        duration:
            AppMotion.enabled(context) ? AppDurations.pageSwap : Duration.zero,
        switchInCurve: AppMotion.swapIn,
        switchOutCurve: AppMotion.swapOut,
        child: line == null
            ? const SizedBox.shrink(key: ValueKey('none'))
            : Padding(
                key: ValueKey(line),
                padding: const EdgeInsets.only(right: AppSpacing.sm),
                child: Semantics(
                  liveRegion: true,
                  child: Text(line,
                      style: AppTypography.meta.copyWith(
                          color: failed
                              ? AppColors.textSecondary
                              : AppColors.textPrimary)),
                ),
              ),
      ),
      _button(context),
    ]);
  }

  Widget _button(BuildContext context) => Semantics(
        button: true,
        enabled: !busy,
        child: Tooltip(
          message: 'Lire tout de suite les films notés sur Letterboxd',
          child: FocusRing(
            borderRadius: AppRadii.controlBorder,
            onActivate: busy ? null : onTap,
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.borderStrong),
                borderRadius: AppRadii.controlBorder,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox.square(
                    dimension: AppHistoryLayout.refreshIcon,
                    child: busy
                        ? const CircularProgressIndicator(
                            strokeWidth: 1.5, color: AppColors.textPrimary)
                        : const Icon(Icons.refresh_rounded,
                            size: AppHistoryLayout.refreshIcon,
                            color: AppColors.textPrimary),
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  Text(busy ? 'Lecture de Letterboxd…' : 'Relire Letterboxd',
                      style: AppTypography.meta
                          .copyWith(color: AppColors.textPrimary)),
                ]),
              ),
            ),
          ),
        ),
      );
}

class HistoryFilterChip extends StatelessWidget {
  const HistoryFilterChip(this.label,
      {required this.selected, required this.onTap, super.key});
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
    final screen = MediaQuery.sizeOf(context);
    // Un panneau 2:1 : le ticket couché.
    final width = math.min(screen.width * AppHistoryLayout.readerWidthShare,
        screen.height * AppHistoryLayout.readerHeightShare * 2);
    final size = Size(width, width / 2);
    SeanceTicket panel() => SeanceTicket(
          seance: s,
          tint: visual.tint,
          zones: visual.zones,
          image: visual.image,
          originalTitle: visual.item?.originalTitle,
          layout: TicketLayout.reader,
          size: size,
          serial: widget.serial,
          review: text,
          reviewScroll: _scroll,
        );
    final ticket = SeanceTicket(
      seance: s,
      tint: visual.tint,
      zones: visual.zones,
      image: visual.image,
      originalTitle: visual.item?.originalTitle,
      layout: TicketLayout.verso,
      size: const Size(
          AppHistoryLayout.ticketWidth, AppHistoryLayout.ticketHeight),
      serial: widget.serial,
      review: review.excerpt,
    );
    void close() => Navigator.of(context).pop();
    return Material(
      type: MaterialType.transparency,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): close,
          const SingleActivator(LogicalKeyboardKey.arrowDown): () => _by(3),
          const SingleActivator(LogicalKeyboardKey.arrowUp): () => _by(-3),
          const SingleActivator(LogicalKeyboardKey.pageDown): () => _by(15),
          const SingleActivator(LogicalKeyboardKey.pageUp): () => _by(-15),
        },
        child: GestureDetector(
          // Un clic à côté du panneau renvoie le ticket à sa place.
          behavior: HitTestBehavior.opaque,
          onTap: close,
          child: Center(
            child: GestureDetector(
              onTap: () {},
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Hero(
                  tag: seanceHeroTag(s),
                  flightShuttleBuilder: seanceHeroShuttle,
                  child: SeanceFlight(
                    flight: (animation) => _TurnFlight(
                        animation: animation,
                        ticket: ticket,
                        panel: panel(),
                        size: size),
                    child: SizedBox.fromSize(size: size, child: panel()),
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
      ),
    );
  }
}

/// Le vol vers la lecture : le ticket debout tourne d'un quart de tour
/// (son haut part à gauche, là où seront les infos) et s'efface ; puis le
/// panneau entre. Jamais les deux à la fois. Au retour, l'inverse.
class _TurnFlight extends StatelessWidget {
  const _TurnFlight(
      {required this.animation,
      required this.ticket,
      required this.panel,
      required this.size});
  final Animation<double> animation;
  final SeanceTicket ticket;
  final SeanceTicket panel;
  final Size size;

  static final double _split = AppHistoryLayout.flipOut.inMicroseconds /
      (AppHistoryLayout.flipOut + AppHistoryLayout.flipIn).inMicroseconds;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: animation,
        builder: (context, _) => LayoutBuilder(builder: (context, box) {
          final t = animation.value;
          if (t >= _split) {
            final a =
                AppMotion.enterCurve.transform((t - _split) / (1 - _split));
            return Opacity(
              opacity: a,
              child:
                  FittedBox(child: SizedBox.fromSize(size: size, child: panel)),
            );
          }
          final a = t / _split;
          final angle = -math.pi / 2 * AppMotion.easeOut.transform(a);
          final w = ticket.size.width, h = ticket.size.height;
          final c = math.cos(angle).abs(), sn = math.sin(angle).abs();
          final scale = math.min(box.maxWidth / (w * c + h * sn),
              box.maxHeight / (w * sn + h * c));
          return Opacity(
            // Il s'efface à la fin de son quart de tour.
            opacity:
                1 - AppMotion.exitCurve.transform(((a - .6) / .4).clamp(0, 1)),
            child: OverflowBox(
              minWidth: 0,
              minHeight: 0,
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: Transform.scale(
                scale: scale,
                child: Transform.rotate(
                    angle: angle,
                    child: SizedBox.fromSize(size: ticket.size, child: ticket)),
              ),
            ),
          );
        }),
      );
}
