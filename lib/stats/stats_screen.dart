import 'package:auto_route/auto_route.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/letterboxd/letterboxd_import_dialog.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/profiles/servers/open_elsewhere.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_item_resolver.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/seerr_api_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/ratings/kinos_rating_button.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/dashboard/recommendation_tile.dart';
import 'package:kinos/upcoming/entity/entity_search.dart';
import 'package:kinos/upcoming/upcoming_models.dart';
import 'package:kinos/screens/shared/user_icon.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';
import 'package:kinos/util/kinos_image.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';

import 'history/history_section.dart';
import 'bulk_marks.dart';
import 'viewing_backfill.dart';
import 'viewing_log.dart';
import 'viewing_recorder.dart';
import 'viewing_stats.dart';
import 'wrapped/wrapped_media.dart' show wrappedTintsProvider;
import 'wrapped/wrapped_screen.dart' show wrappedAvailable, wrappedOpeningDay;

/// Toutes les séances du journal du profil actif.
final viewingEventsProvider =
    FutureProvider.autoDispose<List<ViewingEvent>>((ref) async {
  final store = ref.watch(viewingLogStoreProvider);
  if (store == null) return const <ViewingEvent>[];
  final profile = ref.watch(currentProfileProvider);
  final events = await store.all();
  return profile == null
      ? events
      : atRealPace(withoutBulkMarks(events, profile), profile);
});

/// Les fiches Jellyfin de tous les films du journal (affiches, images de
/// fond), demandées une fois à l'ouverture de la page par paquets de
/// cent : changer d'année ne déclenche plus aucune requête.
final statsItemsProvider = FutureProvider.autoDispose
    .family<List<ItemBaseModel>, String>((ref, key) async {
  ref.watch(serverSessionProvider);
  if (key.isEmpty) return const [];
  final ids = key.split(',');
  final api = ref.read(jellyApiProvider);
  final items = <ItemBaseModel>[];
  for (var i = 0; i < ids.length; i += 100) {
    final response = await api.usersUserIdItemsGet(
        ids: ids.sublist(i, (i + 100).clamp(0, ids.length)),
        enableUserData: true);
    for (final dto in response.body?.items ?? const <BaseItemDto>[]) {
      items.add(ItemBaseModel.fromBaseDto(dto, ref));
    }
  }
  ref.keepAlive();
  return items;
});

/// Le film à l'affiche d'une période : le mieux noté qui est dans une
/// bibliothèque du profil, sinon le plus revu, sinon le plus long.
ViewingEvent? _bannerOf(ViewingStats stats, ServerItemResolver resolver) => [
      for (final t in stats.topRated) t.event,
      if (stats.mostSeen case final seen?) seen.event,
      if (stats.longestFilm case final film?) film,
    ]
        .where(
            (e) => resolver.knownId(e) != null || resolver.originOf(e) != null)
        .firstOrNull;

/// Les affiches TMDB (par Seerr) des mieux notés absents de la
/// bibliothèque : « 1,2,3 » → id TMDB → URL.
final _statsRequestPostersProvider = FutureProvider.autoDispose
    .family<Map<int, String>, String>((ref, ids) async {
  if (ids.isEmpty) return const {};
  final api = ref.read(seerrApiProvider);
  final posters = <int, String>{};
  await Future.wait([
    for (final id in ids.split(',').map(int.parse))
      api.movieDetails(tmdbId: id).then((response) {
        final path = response.body?.internalPosterPath;
        if (path != null && path.isNotEmpty) {
          posters[id] = 'https://image.tmdb.org/t/p/w500$path';
        }
      }).catchError((_) {}),
  ]);
  return posters;
});

/// La teinte du film à l'affiche, extraite de son image de fond.
final _bannerPaletteProvider = FutureProvider.autoDispose
    .family<HeroPalette, ({String id, ImageProvider image})>((ref, key) => ref
        .read(paletteServiceProvider)
        .forItem(itemId: key.id, image: key.image));

/// La couleur des données (barres, calendrier) : la teinte du film à
/// l'affiche, éclaircie pour se lire sur le fond. Blanc pour une teinte
/// grise (repli sans image).
Color statsDataColor(Color tint) {
  final hsl = HSLColor.fromColor(tint);
  if (hsl.saturation < AppStatsLayout.dataMinTintSaturation) {
    return AppColors.textPrimary;
  }
  return hsl
      .withLightness(AppStatsLayout.dataLightness)
      .withSaturation(hsl.saturation.clamp(
          AppStatsLayout.dataSaturationMin, AppStatsLayout.dataSaturationMax))
      .toColor();
}

/// « 412 h », « 35 min ».
String formatHours(int seconds) {
  final hours = seconds ~/ 3600;
  if (hours >= 1) return '${NumberFormat.decimalPattern('fr').format(hours)} h';
  return '${seconds ~/ 60} min';
}

/// Vos statistiques : par année, par mois ou depuis toujours, d'après le
/// journal de visionnage (Kinos, Letterboxd, Jellyfin) et vos notes.
@RoutePage()
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  StatsPeriod _period = StatsPeriod(year: DateTime.now().year);
  bool _rebuilding = false;

  /// Le journal vide à l'ouverture est relu une fois : un import ou un
  /// historique Jellyfin d'avant la page ne l'a jamais rempli.
  bool _autoRebuilt = false;

  /// La dernière teinte connue du film à l'affiche.
  Color? _tint;
  bool _warmed = false;

  /// Une fois les fiches arrivées : les images de fond et les teintes des
  /// films à l'affiche de chaque année (et de « Depuis toujours ») sont
  /// préparées d'avance. Changer d'année n'attend plus rien.
  void _warm(List<ViewingEvent> events, Map<String, KinosRating> ratings,
      Map<String, ItemBaseModel> byId, ServerItemResolver resolver) {
    if (_warmed) return;
    _warmed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final years = {for (final e in events) e.at.year};
      for (final period in [
        for (final y in years) StatsPeriod(year: y),
        const StatsPeriod(),
      ]) {
        if (!mounted) return;
        final banner =
            _bannerOf(computeStats(events, ratings, period), resolver);
        if (banner == null) continue;
        final item = byId[resolver.knownId(banner)];
        final image = item == null
            ? resolver.originImage(banner, backdrop: true)
            : item.images?.backDrop?.firstOrNull;
        if (image == null) continue;
        await precacheImage(image.imageProvider, context, onError: (_, __) {});
        if (!mounted) return;
        // Calculée une fois, la teinte reste en cache pour la suite.
        await ref.read(paletteServiceProvider).forItem(
            itemId: item?.id ?? banner.localKey!, image: image.imageProvider);
      }
      // Puis le Wrapped de l'année, s'il est ouvert : données, images et
      // teintes sont prêtes avant qu'on clique sur « Voir votre année ».
      final year = DateTime.now().year;
      if (mounted && wrappedAvailable(year)) {
        _wrapped = ref.listenManual(wrappedTintsProvider(year), (_, __) {});
      }
    });
  }

  ProviderSubscription<Object?>? _wrapped;

  /// Le jour du ticket au focus dans l'historique : sa case s'allume dans
  /// « Jour par jour ».
  final _focusedDay = ValueNotifier<DateTime?>(null);

  @override
  void initState() {
    super.initState();
    _readServer();
  }

  /// Le journal s'affiche tout de suite, puis le serveur ouvert est relu :
  /// ce qu'on y a regardé ailleurs (télé, téléphone) arrive ici.
  Future<void> _readServer() async {
    final events = await ref.read(viewingEventsProvider.future);
    // Vide, il est déjà relu (cf. [_autoRebuilt]).
    if (events.isEmpty || !mounted) return;
    if (await ref.read(viewingBackfillProvider).rebuildIfStale() && mounted) {
      ref.invalidate(viewingEventsProvider);
    }
  }

  @override
  void dispose() {
    _wrapped?.close();
    _focusedDay.dispose();
    super.dispose();
  }

  Future<void> _rebuild() async {
    setState(() => _rebuilding = true);
    await ref.read(viewingBackfillProvider).rebuild();
    ref.invalidate(viewingEventsProvider);
    if (mounted) setState(() => _rebuilding = false);
  }

  @override
  Widget build(BuildContext context) {
    final events = ref.watch(viewingEventsProvider).valueOrNull;
    final ratings = ref.watch(kinosRatingsProvider);
    final user = ref.watch(profileUserProvider);
    final text = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).toString();
    final padding = AdaptiveLayout.adaptivePadding(context,
        horizontalPadding: AppSpacing.screenPadding);
    if (events != null && events.isEmpty && !_autoRebuilt) {
      _autoRebuilt = true;
      _rebuilding = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _rebuild();
      });
    }
    final stats =
        events == null ? null : computeStats(events, ratings, _period);
    final years = {...?stats?.years, DateTime.now().year}.toList()
      ..sort((a, b) => b.compareTo(a));

    Widget section(String title, {String? detail, required Widget child}) =>
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xl),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: title, style: text.headlineMedium),
              if (detail != null)
                TextSpan(
                    text: '  $detail',
                    style: text.bodySmall
                        ?.copyWith(color: AppColors.textSecondary)),
            ])),
            const SizedBox(height: AppSpacing.sm),
            child,
          ]),
        );

    final topRated = stats?.topRated ?? const [];
    // Un film vu sur un autre serveur : celui d'ici s'il y est, sinon ses
    // images là-bas.
    final resolver = ref.watch(serverItemResolverProvider);
    final bannerEvent = stats == null ? null : _bannerOf(stats, resolver);
    final allIds = events == null
        ? ''
        : ({
            for (final e in events)
              if (e.isMovie)
                if (resolver.knownId(e) case final id?) id
          }.toList()
              ..sort())
            .join(',');
    final posters =
        ref.watch(statsItemsProvider(allIds)).valueOrNull ?? const [];
    final byId = {for (final p in posters) p.id: p};
    ItemBaseModel? itemOf(ViewingEvent? e) =>
        e == null ? null : byId[resolver.knownId(e)];
    ImageData? imageOf(ViewingEvent e) {
      final item = itemOf(e);
      return item == null
          ? resolver.originImage(e, backdrop: true)
          : item.images?.backDrop?.firstOrNull ?? item.images?.primary;
    }

    if (posters.isNotEmpty && events != null) {
      _warm(events, ratings, byId, resolver);
    }
    final bannerItem = itemOf(bannerEvent);
    final bannerImage = bannerItem != null
        ? bannerItem.images?.backDrop?.firstOrNull
        : bannerEvent == null
            ? null
            : resolver.originImage(bannerEvent, backdrop: true);
    // Le film à l'affiche a une image, ici ou sur son serveur.
    final bannerTitle =
        bannerItem?.name ?? (bannerImage == null ? null : bannerEvent?.title);
    final bannerRating = [
      for (final t in topRated)
        if (t.event.identity == bannerEvent?.identity) t.rating
    ].firstOrNull;
    final palette = bannerEvent == null || bannerImage == null
        ? null
        : ref
            .watch(_bannerPaletteProvider((
              id: bannerItem?.id ??
                  bannerEvent.localKey ??
                  bannerEvent.identity,
              image: bannerImage.imageProvider
            )))
            .valueOrNull;
    // La teinte précédente tient le temps que la nouvelle arrive : jamais
    // de passage par le gris entre deux années.
    if (palette != null) _tint = palette.tint;
    final tint = bannerImage == null
        ? AppColors.heroFallback
        : palette?.tint ?? _tint ?? AppColors.heroFallback;
    Widget twoColumns(List<Widget> left, List<Widget> right) =>
        LayoutBuilder(builder: (context, constraints) {
          Widget column(List<Widget> children) => Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: children);
          if (constraints.maxWidth < AppStatsLayout.twoColumnsMinWidth) {
            return column([...left, ...right]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: column(left)),
            const SizedBox(width: AppSpacing.xl),
            Expanded(child: column(right)),
          ]);
        });

    final onImage = bannerImage != null;
    final dataColor = statsDataColor(tint);
    final wrappedYear = _period.year ?? DateTime.now().year;
    // L'en-tête : votre photo, votre nom, et le film à l'affiche.
    final header = Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      ClipRRect(
        borderRadius: AppRadii.cardBorder,
        child: SizedBox.square(
            dimension: AppStatsLayout.portraitSize,
            child: UserIcon(user: user, cornerRadius: AppRadii.card)),
      ),
      const SizedBox(width: AppSpacing.md),
      Expanded(
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Vos statistiques',
                  style: text.bodySmall?.copyWith(
                      color: onImage
                          ? AppColors.textPrimary.withValues(alpha: .75)
                          : AppColors.textSecondary)),
              Text(user?.name ?? '',
                  style: text.displaySmall
                      ?.copyWith(color: AppColors.textPrimary)),
            ]),
      ),
      if (bannerTitle != null && bannerRating != null)
        Flexible(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                    _period.year == null
                        ? 'Votre mieux noté'
                        : 'Votre mieux noté de ${_period.year}',
                    style: text.bodySmall?.copyWith(
                        color: AppColors.textPrimary.withValues(alpha: .75))),
                Text('$bannerTitle · ${formatStars(bannerRating)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleMedium
                        ?.copyWith(color: AppColors.textPrimary)),
              ]),
        ),
    ]);

    final body = <Widget>[
      Wrap(spacing: AppSpacing.xxs, runSpacing: AppSpacing.xxs, children: [
        for (final year in years)
          _Chip('$year',
              selected: _period.year == year,
              onTap: () => setState(() => _period = StatsPeriod(year: year))),
        _Chip('Depuis toujours',
            selected: _period.year == null,
            onTap: () => setState(() => _period = const StatsPeriod())),
      ]),
      if (_period.year != null) ...[
        const SizedBox(height: AppSpacing.xs),
        Wrap(spacing: AppSpacing.xxs, runSpacing: AppSpacing.xxs, children: [
          _Chip('Toute l\'année',
              selected: _period.month == null,
              onTap: () =>
                  setState(() => _period = StatsPeriod(year: _period.year))),
          for (var m = 1; m <= 12; m++)
            _Chip(
                toBeginningOfSentenceCase(
                    DateFormat('MMM', locale).format(DateTime(2000, m))),
                selected: _period.month == m,
                onTap: () => setState(
                    () => _period = StatsPeriod(year: _period.year, month: m))),
        ]),
      ],
      if (stats == null || (stats.isEmpty && _rebuilding))
        const Padding(
          padding: EdgeInsets.only(top: AppSpacing.xxl),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (stats.isEmpty)
        _Empty(
            rebuilding: _rebuilding,
            onRebuild: _rebuild,
            onImport: () => showLetterboxdImportDialog(context))
      else ...[
        const SizedBox(height: AppSpacing.xl),
        _Numbers(stats: stats),
        section('Activité',
            detail: _period.year == null
                ? 'heures devant l\'écran, année par année'
                : _period.month == null
                    ? 'heures devant l\'écran, mois par mois'
                    : 'heures devant l\'écran, jour par jour',
            child: _Bars(
                color: dataColor,
                values: stats.buckets,
                height: AppStatsLayout.barsHeight,
                highlight: stats.busiestBucket,
                valueLabel: formatHours,
                tooltip: (i) {
                  final hours = formatHours(stats.buckets[i]);
                  return _period.year == null
                      ? '${stats.years.last + i} · $hours'
                      : _period.month == null
                          ? '${toBeginningOfSentenceCase(DateFormat('MMMM y', locale).format(DateTime(_period.year!, i + 1)))} · $hours'
                          : '${DateFormat('EEEE d MMMM', locale).format(DateTime(_period.year!, _period.month!, i + 1))} · $hours';
                },
                labels: [
                  for (var i = 0; i < stats.buckets.length; i++)
                    _period.year == null
                        ? '${stats.years.last + i}'
                        : _period.month == null
                            ? toBeginningOfSentenceCase(
                                DateFormat('MMM', locale)
                                    .format(DateTime(2000, i + 1)))
                            : (i + 1) % 5 == 0 || i == 0
                                ? '${i + 1}'
                                : '',
                ])),
        if (_period.year != null && _period.month == null)
          section('Jour par jour',
              detail: 'une case par jour, plus claire quand vous avez '
                  'regardé davantage',
              child: _Calendar(
                  year: _period.year!,
                  days: stats.days,
                  color: dataColor,
                  highlight: _focusedDay)),
        HistorySection(
            // Un titre sans date n'a pas sa place dans une suite de jours.
            events: [
              for (final e in events!)
                if (e.knowsYear) e
            ],
            period: _period,
            items: byId,
            focusedDay: _focusedDay),
        if (stats.genres.isNotEmpty)
          section('Genres',
              detail: 'l\'image : votre mieux noté du genre',
              child: _GenreTiles(genres: stats.genres, images: {
                for (final g in stats.genres)
                  if (stats.genreFilms[g.name] case final film?)
                    if (imageOf(film) case final image?) g.name: image,
              })),
        twoColumns(
          [
            if (stats.directors.isNotEmpty)
              section('Réalisateurs', child: _People(stats.directors)),
          ],
          [
            if (stats.actors.isNotEmpty)
              section('Acteurs', child: _People(stats.actors)),
          ],
        ),
        twoColumns(
          [
            if (stats.average != null)
              section('Vos notes',
                  detail:
                      'moyenne ${stats.average!.toStringAsFixed(1).replaceAll('.', ',')}',
                  child: _Bars(
                      color: dataColor,
                      values: stats.ratings,
                      height: AppStatsLayout.ratingBarsHeight,
                      valueLabel: (count) => '$count',
                      tooltip: (i) =>
                          '${formatStars(i + 1)} · ${stats.ratings[i]} '
                          '${stats.ratings[i] > 1 ? 'films' : 'film'}',
                      labels: const [
                        '½',
                        '1',
                        '',
                        '2',
                        '',
                        '3',
                        '',
                        '4',
                        '',
                        '5'
                      ])),
          ],
          [
            section('Records',
                child: _Records(
                    stats: stats,
                    locale: locale,
                    color: dataColor,
                    imageOf: imageOf))
          ],
        ),
        section('Votre Wrapped $wrappedYear',
            detail: wrappedAvailable(wrappedYear)
                ? null
                : 'disponible le $wrappedOpeningDay décembre',
            child: wrappedAvailable(wrappedYear)
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: _Chip('Voir votre année $wrappedYear',
                        selected: true,
                        onTap: () => context.router.root
                            .push(YearWrappedRoute(year: wrappedYear))))
                : const SizedBox.shrink()),
      ],
    ];

    // Hors bibliothèque (vus au cinéma, ailleurs) : l'affiche TMDB par
    // Seerr, et la fiche Seerr au clic.
    final canRequest = ref.watch(
        userProvider.select((u) => u?.seerrCredentials?.isConfigured ?? false));
    final elsewhere = [
      for (final t in topRated)
        if (itemOf(t.event) == null &&
            resolver.originOf(t.event) == null &&
            t.event.tmdbId != null)
          t.event.tmdbId!
    ];
    final requestPosters = canRequest
        ? ref
                .watch(_statsRequestPostersProvider(elsewhere.join(',')))
                .valueOrNull ??
            const <int, String>{}
        : const <int, String>{};
    final tiles = [
      for (final t in topRated)
        if (itemOf(t.event) case final item?)
          RecommendationTile(
            identity: ('stats', item.id),
            previewImage: item.getPosters?.primary,
            title: item.name,
            subtitle: formatStars(t.rating),
            buildPoster: RecommendationTile.jellyfin(item: item).buildPoster,
            navigate: RecommendationTile.jellyfin(item: item).navigate,
          )
        else if (resolver.originOf(t.event) case final origin?)
          RecommendationTile(
            identity: ('stats', t.event.localKey),
            previewImage: resolver.originImage(t.event),
            title: t.event.title,
            subtitle: formatStars(t.rating),
            buildPoster: (context) =>
                KinosImage(image: resolver.originImage(t.event)),
            navigate: (context) => askOpenTitleOn(context, ref,
                title: origin, name: t.event.title),
          )
        else if (canRequest && t.event.tmdbId != null)
          (() {
            final request = RecommendationTile.request(
                tmdbId: t.event.tmdbId!,
                title: t.event.title,
                year: t.event.year,
                posterUrl: requestPosters[t.event.tmdbId]);
            return RecommendationTile(
              identity: ('stats', 'tmdb', t.event.tmdbId),
              previewImage: request.previewImage,
              title: t.event.title,
              subtitle: formatStars(t.rating),
              buildPoster: request.buildPoster,
              navigate: request.navigate,
            );
          })(),
    ];

    return Scaffold(
      backgroundColor: AppColors.background,
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Stack(children: [
            // La teinte du film à l'affiche, résorbée sous les chiffres.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: AppStatsLayout.bannerHeight + AppStatsLayout.tintTail,
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : AppDurations.heroTint,
                decoration: BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [
                      0,
                      AppStatsLayout.bannerHeight /
                          (AppStatsLayout.bannerHeight +
                              AppStatsLayout.tintTail),
                      1
                    ],
                        colors: [
                      tint,
                      tint,
                      AppColors.background
                    ])),
              ),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Banner(image: bannerImage, padding: padding, child: header),
              Padding(
                padding: padding.copyWith(top: AppSpacing.lg),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: body),
              ),
            ]),
          ]),
        ),
        if (tiles.isNotEmpty) ...[
          SliverPadding(
            padding:
                padding.copyWith(top: AppSpacing.xl, bottom: AppSpacing.sm),
            sliver: SliverToBoxAdapter(
                child: Text(
                    _period.year == null
                        ? 'Vos mieux notés'
                        : 'Vos mieux notés de ${_period.year}',
                    style: text.headlineMedium)),
          ),
          RecommendationTileGrid(tiles: tiles, contentPadding: padding),
        ],
        const SliverPadding(padding: EdgeInsets.only(bottom: AppSpacing.xxl)),
      ]),
    );
  }
}

class _Numbers extends StatelessWidget {
  const _Numbers({required this.stats});
  final ViewingStats stats;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Changer de période : les nombres défilent jusqu'à leur nouvelle
    // valeur, au lieu de sauter.
    Widget number(int value, String Function(int) format, String label) =>
        Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                  tween: Tween(end: value.toDouble()),
                  duration: AppMotion.enabled(context)
                      ? AppDurations.statsChange
                      : Duration.zero,
                  curve: AppMotion.enterCurve,
                  builder: (context, shown, _) => Text(format(shown.round()),
                      style: text.displayMedium
                          ?.copyWith(color: AppColors.textPrimary))),
              Text(label,
                  style:
                      text.bodySmall?.copyWith(color: AppColors.textSecondary)),
            ]);
    return Wrap(spacing: AppSpacing.xxl, runSpacing: AppSpacing.lg, children: [
      number(stats.films, (v) => '$v', stats.films > 1 ? 'films' : 'film'),
      number(stats.seconds, formatHours, 'devant l\'écran'),
      number(stats.episodes, (v) => '$v',
          'épisodes · ${stats.series} ${stats.series > 1 ? 'séries' : 'série'}'),
      if (stats.elsewhere > 0)
        number(stats.elsewhere, (v) => '$v', 'vus ailleurs (cinéma…)'),
    ]);
  }
}

/// Un histogramme : une barre par valeur, la plus haute à pleine hauteur,
/// sa valeur au-dessus ([values] lisibles via [valueLabel]) et le détail au
/// survol ([tooltip]). La mise en avant [highlight] est plus claire.
class _Bars extends StatelessWidget {
  const _Bars(
      {required this.color,
      required this.values,
      required this.height,
      required this.labels,
      this.valueLabel,
      this.tooltip,
      this.highlight});
  final Color color;
  final List<int> values;
  final double height;
  final List<String> labels;
  final String Function(int value)? valueLabel;
  final String Function(int index)? tooltip;
  final int? highlight;

  @override
  Widget build(BuildContext context) {
    final top = values.fold(0, (a, b) => a > b ? a : b);
    final meta = AppTypography.meta.copyWith(color: AppColors.textSecondary);
    return Column(children: [
      SizedBox(
        height:
            height + (valueLabel == null ? 0 : AppStatsLayout.labelRowHeight),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Tooltip(
                message: tooltip?.call(i) ?? '',
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppStatsLayout.dayGap),
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (valueLabel != null)
                          SizedBox(
                            height: AppStatsLayout.labelRowHeight,
                            child: values[i] == 0
                                ? null
                                : Text(valueLabel!(values[i]),
                                    maxLines: 1,
                                    overflow: TextOverflow.clip,
                                    style: meta.copyWith(
                                        color: i == highlight
                                            ? AppColors.textPrimary
                                            : AppColors.textSecondary)),
                          ),
                        // Les barres grandissent (ou rétrécissent) jusqu'à
                        // leur nouvelle hauteur, en léger décalage.
                        TweenAnimationBuilder<double>(
                          tween: Tween(
                              end: top == 0
                                  ? 0
                                  : height * (values[i] / top).clamp(.02, 1)),
                          duration: AppMotion.enabled(context)
                              ? AppDurations.statsChange +
                                  AppDurations.statsStagger * (i % 12)
                              : Duration.zero,
                          curve: AppMotion.enterCurve,
                          builder: (context, barHeight, child) => SizedBox(
                              height: barHeight,
                              width: double.infinity,
                              child: child),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                                color: color.withValues(
                                    alpha: i == highlight ? 1 : .55),
                                borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(AppSpacing.xxs))),
                          ),
                        ),
                      ]),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: AppSpacing.xxs),
      SizedBox(
          height: AppStatsLayout.labelRowHeight,
          child: Row(children: [
            for (final label in labels)
              Expanded(
                  child: Text(label,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: meta)),
          ])),
    ]);
  }
}

/// Le calendrier de l'année : une case par jour, en colonnes de semaines
/// (lundi en haut), plus claire quand on a regardé davantage, les mois
/// au-dessus et une légende en dessous.
class _Calendar extends StatelessWidget {
  const _Calendar(
      {required this.year,
      required this.days,
      required this.color,
      required this.highlight});
  final int year;
  final Color color;
  final Map<DateTime, int> days;

  /// Le jour du ticket au focus dans l'historique, entouré.
  final ValueListenable<DateTime?> highlight;

  /// Le jour [offset] après [from], en jours du calendrier : une Duration
  /// de 24 h glisse d'une heure aux changements d'heure et ne retombe plus
  /// sur minuit, la clé des jours.
  static DateTime _day(DateTime from, int offset) =>
      DateTime(from.year, from.month, from.day + offset);

  static double _alpha(int seconds, int top) =>
      seconds == 0 || top == 0 ? .06 : .2 + .75 * (seconds / top);

  @override
  Widget build(BuildContext context) {
    final first = DateTime(year);
    final start = _day(first, -(first.weekday - 1));
    final weeks =
        (DateTime(year + 1).difference(start).inHours / 24 / 7).ceil();
    final top = days.values.fold(0, (a, b) => a > b ? a : b);
    final meta = AppTypography.meta.copyWith(color: AppColors.textSecondary);
    const gap = AppStatsLayout.dayGap;
    return LayoutBuilder(builder: (context, constraints) {
      final size = ((constraints.maxWidth - gap * (weeks - 1)) / weeks)
          .clamp(2.0, AppStatsLayout.dayMaxSize);
      final width = weeks * size + (weeks - 1) * gap;
      Widget cell(double alpha) => SizedBox.square(
            dimension: size,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color.withValues(alpha: alpha),
                borderRadius: BorderRadius.circular(size / 5),
              ),
            ),
          );
      return SizedBox(
        width: width,
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Les mois, au-dessus de la semaine qui contient leur 1er.
              SizedBox(
                height: AppStatsLayout.labelRowHeight,
                child: Stack(clipBehavior: Clip.none, children: [
                  for (var m = 1; m <= 12; m++)
                    Positioned(
                      left: (DateTime(year, m).difference(start).inHours ~/
                              24 ~/
                              7) *
                          (size + gap),
                      child: Text(
                          toBeginningOfSentenceCase(DateFormat('MMM', 'fr')
                              .format(DateTime(year, m))),
                          style: meta),
                    ),
                ]),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var w = 0; w < weeks; w++)
                      Padding(
                        padding:
                            EdgeInsets.only(right: w == weeks - 1 ? 0 : gap),
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          for (var d = 0; d < 7; d++)
                            Builder(builder: (context) {
                              final day = _day(start, w * 7 + d);
                              final seconds = days[day] ?? 0;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: gap),
                                child: day.year != year
                                    ? SizedBox.square(dimension: size)
                                    : Tooltip(
                                        message:
                                            '${DateFormat('EEEE d MMMM', 'fr').format(day)}'
                                            '${seconds > 0 ? ' · ${formatHours(seconds)}' : ''}',
                                        child: ValueListenableBuilder(
                                          valueListenable: highlight,
                                          builder: (context, focused, child) =>
                                              focused == day
                                                  ? DecoratedBox(
                                                      position:
                                                          DecorationPosition
                                                              .foreground,
                                                      decoration: BoxDecoration(
                                                        border: Border.all(
                                                            color:
                                                                AppColors.focus,
                                                            width: 2),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(
                                                                    size / 5),
                                                      ),
                                                      child: child)
                                                  : child!,
                                          child: cell(_alpha(seconds, top)),
                                        ),
                                      ),
                              );
                            }),
                        ]),
                      ),
                  ]),
              const SizedBox(height: AppSpacing.xs),
              Align(
                alignment: Alignment.centerRight,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('Moins', style: meta),
                  const SizedBox(width: AppSpacing.xs),
                  for (final a in [.06, .2, .45, .7, .95]) ...[
                    cell(a),
                    const SizedBox(width: gap),
                  ],
                  const SizedBox(width: AppSpacing.xs - gap),
                  Text('Plus', style: meta),
                ]),
              ),
            ]),
      );
    });
  }
}

/// Survol ou focus : l'image s'avance dans son cadre, comme les tuiles de
/// genre de l'accueil.
class _ZoomingImage extends StatefulWidget {
  const _ZoomingImage(
      {required this.onActivate, required this.label, required this.builder});
  final VoidCallback onActivate;
  final String label;
  final Widget Function(BuildContext context, double reveal) builder;

  @override
  State<_ZoomingImage> createState() => _ZoomingImageState();
}

class _ZoomingImageState extends State<_ZoomingImage> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final motion = AppMotion.enabled(context);
    final active = _hovered || _focused;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Semantics(
          button: true,
          label: widget.label,
          excludeSemantics: true,
          child: FocusRing(
            onActivate: widget.onActivate,
            pressMotion: true,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: motion && active ? 1 : 0),
              duration: !motion
                  ? Duration.zero
                  : active
                      ? AppDurations.posterHover
                      : AppDurations.hover,
              curve: AppMotion.posterReveal,
              builder: (context, reveal, _) => widget.builder(context, reveal),
            ),
          ),
        ),
      ),
    );
  }
}

/// Les genres en tuiles : l'image de votre mieux noté du genre, son nom,
/// le nombre de films et le rang. Ouvre la page du genre.
class _GenreTiles extends StatelessWidget {
  const _GenreTiles({required this.genres, required this.images});
  final List<Ranked> genres;
  final Map<String, ImageData?> images;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth < AppStatsLayout.genreNarrowWidth
          ? AppStatsLayout.genreNarrowColumns
          : AppStatsLayout.genreColumns;
      final width =
          (constraints.maxWidth - AppSpacing.sm * (columns - 1)) / columns;
      return Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: [
        for (final (rank, genre) in genres.indexed)
          SizedBox(
            width: width,
            child: AspectRatio(
              aspectRatio: AppStatsLayout.genreTileAspectRatio,
              child: _ZoomingImage(
                label: 'Genre ${genre.name}, ${genre.count} films',
                onActivate: () => context.router.push(GenrePageRoute(
                    label: genre.name,
                    names: [genre.name],
                    // Les statistiques comptent des films.
                    kind: BaseItemKind.movie,
                    image: images[genre.name])),
                builder: (context, reveal) => ClipRRect(
                  borderRadius: AppRadii.cardBorder,
                  child: Stack(fit: StackFit.expand, children: [
                    if (images[genre.name] case final image?)
                      Transform.scale(
                        scale: 1 + AppMotion.tileImageZoom * reveal,
                        child: KinosImage(image: image, disableBlur: true),
                      )
                    else
                      const ColoredBox(color: AppColors.surface),
                    // Le voile dépasse sous la tuile, coupée par son cadre :
                    // son bord bas fractionnaire laissait sinon voir une
                    // ligne claire de l'image.
                    Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        bottom: -AppHeroLayout.seamGuard,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              stops: const [0, .6],
                              colors: [
                                AppColors.scrim.withValues(alpha: .85),
                                AppColors.scrim.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        )),
                    Positioned(
                      top: AppSpacing.xs,
                      right: AppSpacing.sm,
                      child: Text('${rank + 1}',
                          style: AppTypography.meta.copyWith(
                              color: AppColors.textPrimary
                                  .withValues(alpha: .75))),
                    ),
                    Positioned(
                      left: AppSpacing.sm,
                      right: AppSpacing.sm,
                      bottom: AppSpacing.sm,
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(genre.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleMedium
                                    ?.copyWith(color: AppColors.textPrimary)),
                            Text(
                                '${genre.count} ${genre.count > 1 ? 'films' : 'film'}',
                                style: AppTypography.meta.copyWith(
                                    color: AppColors.textPrimary
                                        .withValues(alpha: .75))),
                          ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }
}

/// Une personne retrouvée par son nom dans TMDB (par Seerr) : sa photo et
/// sa page. `null` sans Seerr ou sans résultat.
final statsPersonProvider =
    FutureProvider.autoDispose.family<EntityResult?, String>((ref, name) async {
  final results = await ref
      .watch(entitySearchProvider((query: name, language: 'fr')).future);
  final people =
      results.where((r) => r.kind == UpcomingFollowKind.person).toList();
  return people
          .where((p) => p.name.toLowerCase() == name.toLowerCase())
          .firstOrNull ??
      people.firstOrNull;
});

/// Parmi les photos distantes d'une personne, la meilleure en portrait
/// (plus haute que large) venue de TMDB : d'abord celles qui ont des votes,
/// puis la mieux notée, puis la plus votée. Rend son chemin TMDB.
String? bestTmdbPortrait(Iterable<RemoteImageInfo> images) {
  const original = 'image.tmdb.org/t/p/original';
  final portraits = [
    for (final image in images)
      if ((image.url ?? '').contains(original) &&
          (image.height ?? 0) >= (image.width ?? 1))
        image
  ]..sort((a, b) {
      final voted = ((b.voteCount ?? 0) > 0 ? 1 : 0)
          .compareTo((a.voteCount ?? 0) > 0 ? 1 : 0);
      if (voted != 0) return voted;
      final rating = (b.communityRating ?? 0).compareTo(a.communityRating ?? 0);
      return rating != 0
          ? rating
          : (b.voteCount ?? 0).compareTo(a.voteCount ?? 0);
    });
  final url = portraits.firstOrNull?.url;
  return url?.substring(url.indexOf(original) + original.length);
}

/// Le portrait d'une personne, en chemin d'image TMDB : parmi les photos
/// que Jellyfin connaît d'elle (TMDB), la mieux notée par les votants. La
/// photo par défaut est parfois une photo de tournage ou de soirée, au
/// visage décentré. Sinon, la photo de TMDB trouvée par Seerr.
final statsPortraitProvider =
    FutureProvider.autoDispose.family<String?, String>((ref, name) async {
  try {
    final api = ref.read(jellyApiProvider).api;
    final id = (await api.personsNameGet(name: name)).body?.id;
    if (id != null) {
      final remote = await api.itemsItemIdRemoteImagesGet(
          itemId: id,
          type: ItemsItemIdRemoteImagesGetType.primary,
          includeAllLanguages: true);
      if (bestTmdbPortrait(remote.body?.images ?? const []) case final path?) {
        ref.keepAlive();
        return path;
      }
    }
  } catch (_) {}
  final found = await ref.watch(statsPersonProvider(name).future);
  ref.keepAlive();
  return found?.image;
});

/// Réalisateurs ou acteurs en portraits, du premier (plus grand) au
/// cinquième, avec le nombre de films.
class _People extends StatelessWidget {
  const _People(this.people);
  final List<Ranked> people;

  @override
  Widget build(BuildContext context) {
    final shown = people.take(AppStatsLayout.peopleCount).toList();
    return LayoutBuilder(builder: (context, constraints) {
      final units = AppStatsLayout.personLeadScale + shown.length - 1;
      final width =
          ((constraints.maxWidth - AppSpacing.sm * (shown.length - 1)) / units)
              .clamp(0.0, AppStatsLayout.personMaxWidth);
      return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            for (final (rank, person) in shown.indexed)
              _PersonCard(
                  person: person,
                  width: rank == 0
                      ? width * AppStatsLayout.personLeadScale
                      : width),
          ]);
    });
  }
}

class _PersonCard extends ConsumerWidget {
  const _PersonCard({required this.person, required this.width});
  final Ranked person;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final found = ref.watch(statsPersonProvider(person.name)).valueOrNull;
    final photo = ref.watch(statsPortraitProvider(person.name)).valueOrNull;
    final initials = person.name
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return SizedBox(
      width: width,
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: AppStatsLayout.personAspectRatio,
              child: _ZoomingImage(
                label: '${person.name}, ${person.count} films',
                onActivate: () => found == null
                    ? context.router.push(
                        LibrarySearchRoute(query: person.name, recursive: true))
                    : context.router.push(EntityRoute(
                        kind: found.kind.name, id: found.id, name: found.name)),
                builder: (context, reveal) => ClipRRect(
                  borderRadius: AppRadii.cardBorder,
                  child: Stack(fit: StackFit.expand, children: [
                    ColoredBox(
                      color: AppColors.surface,
                      child: Center(
                          child: Text(initials,
                              style: text.titleMedium
                                  ?.copyWith(color: AppColors.textSecondary))),
                    ),
                    if (photo != null)
                      Transform.scale(
                        scale: 1 + AppMotion.tileImageZoom * reveal,
                        child: KinosImage(
                            image: ImageData(
                                path: tmdbImage(photo, size: 'w185'),
                                key: 'stats:person:$photo'),
                            alignment: AppStatsLayout.portraitAlignment,
                            disableBlur: true),
                      ),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(person.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodyMedium?.copyWith(color: AppColors.textPrimary)),
            Text('${person.count} ${person.count > 1 ? 'films' : 'film'}',
                style: AppTypography.meta
                    .copyWith(color: AppColors.textSecondary)),
          ]),
    );
  }
}

/// Les records en grille de cartes (trois par rangée), à la hauteur exacte
/// du graphe des notes posé à côté.
class _Records extends StatelessWidget {
  const _Records(
      {required this.stats,
      required this.locale,
      required this.color,
      required this.imageOf});
  final ViewingStats stats;
  final String locale;
  final Color color;
  final ImageData? Function(ViewingEvent film) imageOf;

  /// La hauteur du graphe des notes : valeurs, barres, écart, étiquettes.
  static const height = AppStatsLayout.ratingBarsHeight +
      AppStatsLayout.labelRowHeight * 2 +
      AppSpacing.xxs;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    String day(DateTime d) => DateFormat('d MMMM', locale).format(d);
    final cards = <(String, String, ImageData?)>[
      if (stats.longestFilm case final film?)
        (
          'Plus long film',
          '${film.title} · ${formatHours(film.runtimeSeconds ?? 0)}',
          imageOf(film)
        ),
      if (stats.mostSeen case final seen?)
        (
          'Le plus revu',
          '${seen.event.title} · ${seen.times} fois',
          imageOf(seen.event)
        ),
      if (stats.busiestDay case final busy?)
        (
          'Journée la plus chargée',
          '${day(busy.day)} · ${busy.titles} '
              '${busy.titles > 1 ? 'titres' : 'titre'} · ${formatHours(busy.seconds)}',
          null
        ),
      if (stats.streak case final streak?)
        (
          'Plus longue série',
          '${streak.days} jours d\'affilée · dès le ${day(streak.start)}',
          null
        ),
      if (stats.longestNight case final night?)
        (
          'Plus longue soirée',
          '${night.episodes} épisodes · ${day(night.day)}',
          null
        ),
      if (stats.oldestFilm case final film?)
        ('Le plus ancien', '${film.title} · ${film.year}', imageOf(film)),
      if (stats.decade case final decade?)
        (
          'Décennie préférée',
          'Années ${decade.decade} · ${decade.films} '
              '${decade.films > 1 ? 'films' : 'film'}',
          null
        ),
    ].take(6).toList();
    if (cards.isEmpty) {
      return Text('Pas encore de record.',
          style: text.bodySmall?.copyWith(color: AppColors.textSecondary));
    }
    final rows = [
      for (var i = 0; i < cards.length; i += 3)
        cards.sublist(i, (i + 3).clamp(0, cards.length))
    ];
    // Verre dépoli sur l'image du film du record, ou sur un lavis de la
    // couleur des données pour les records sans film.
    Widget card((String, String, ImageData?) record) => ClipRRect(
          borderRadius: AppRadii.cardBorder,
          child: Stack(fit: StackFit.expand, children: [
            if (record.$3 case final image?)
              KinosImage(image: image, disableBlur: true)
            else
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      color.withValues(alpha: AppStatsLayout.recordWashAlpha),
                      color.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            FrostedSurface(
              borderRadius: AppRadii.cardBorder,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(record.$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(
                              color: AppColors.textPrimary
                                  .withValues(alpha: .75))),
                      const SizedBox(height: AppSpacing.xxs),
                      Tooltip(
                        message: record.$2,
                        child: Text(record.$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodyMedium
                                ?.copyWith(color: AppColors.textPrimary)),
                      ),
                    ]),
              ),
            ),
          ]),
        );
    return SizedBox(
      height: height,
      child: Column(children: [
        for (final (index, row) in rows.indexed) ...[
          if (index > 0) const SizedBox(height: AppSpacing.sm),
          Expanded(
            child:
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.sm),
                Expanded(
                    child: i < row.length ? card(row[i]) : const SizedBox()),
              ],
            ]),
          ),
        ],
      ]),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(
      {required this.rebuilding,
      required this.onRebuild,
      required this.onImport});
  final bool rebuilding;
  final VoidCallback onRebuild;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xxl),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Rien sur cette période.', style: text.headlineSmall),
        const SizedBox(height: AppSpacing.xs),
        Text(
            'Chaque film lu dans Kinos est noté ici. Pour le passé, importez '
            'votre historique Letterboxd, ou relisez celui de Jellyfin.',
            style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
        const SizedBox(height: AppSpacing.md),
        Wrap(spacing: AppSpacing.xs, children: [
          _Chip('Importer depuis Letterboxd', selected: false, onTap: onImport),
          _Chip(
              rebuilding ? 'Lecture de l\'historique…' : 'Relire l\'historique',
              selected: false,
              onTap: rebuilding ? () {} : onRebuild),
        ]),
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.label, {required this.selected, required this.onTap});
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

/// Le bandeau : l'image de fond du film à l'affiche, qui se dissout dans
/// sa teinte (peinte derrière par la page), l'en-tête posé en bas. Sans
/// image, l'en-tête seul sur la teinte de repli.
class _Banner extends StatelessWidget {
  const _Banner(
      {required this.image, required this.padding, required this.child});
  final ImageData? image;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    if (image == null) {
      return Padding(
        padding: padding.copyWith(
            top: top + AppTopNavigation.contentInset + AppSpacing.lg),
        child: child,
      );
    }
    return SizedBox(
      height: AppStatsLayout.bannerHeight,
      child: ClipRect(
          child: Stack(fit: StackFit.expand, children: [
        // Le calque masqué dépasse sous le bandeau, coupé par le ClipRect :
        // le bord fractionnaire du ShaderMask laisserait sinon une ligne
        // sombre au défilement (cf. HomeHeroBackdrop).
        Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: -AppHeroLayout.seamGuard,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, AppStatsLayout.bannerFadeStart, 1],
                colors: [Colors.white, Colors.white, Colors.transparent],
              ).createShader(rect),
              child: Stack(fit: StackFit.expand, children: [
                // D'une année à l'autre, une image se fond dans la suivante.
                AnimatedSwitcher(
                  duration: AppDurations.heroTint,
                  child: KinosImage(
                      key: ValueKey(image!.key),
                      image: image,
                      alignment: AppHeroLayout.imageAlignment,
                      disableBlur: true),
                ),
                // Le voile de lecture, sous l'en-tête.
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      stops: const [0, .6],
                      colors: [
                        AppColors.scrim.withValues(alpha: .85),
                        AppColors.scrim.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ]),
            )),
        Positioned(
          left: padding.left,
          right: padding.right,
          bottom: AppSpacing.lg,
          child: child,
        ),
      ])),
    );
  }
}
