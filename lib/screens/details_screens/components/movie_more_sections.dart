import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/letterboxd/letterboxd_import_controller.dart'
    show letterboxdDiscoveryClient;
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/dashboard/recommendation_tile.dart';
import 'package:kinos/screens/dashboard/single_row_section.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/upcoming/entity/entity_providers.dart';
import 'package:kinos/widgets/shared/cross_axis_sliver_builder.dart';
import 'package:kinos/upcoming/entity/entity_models.dart';
import 'package:kinos/upcoming/upcoming_models.dart';
import 'package:kinos/upcoming/upcoming_screen.dart' show upcomingTile;

/// La saga d'un film (sa collection TMDB, par Seerr) ; null sans Seerr ou
/// sans saga.
final movieSagaIdProvider =
    FutureProvider.autoDispose.family<int?, int>((ref, tmdbId) async {
  final client =
      letterboxdDiscoveryClient(ref.read(userProvider)?.seerrCredentials);
  if (client == null) return null;
  try {
    final details = await client.get('movie/$tmdbId');
    final collection = details['collection'];
    return collection is Map && collection['id'] is int
        ? collection['id'] as int
        : null;
  } catch (_) {
    return null;
  } finally {
    client.close();
  }
});

/// Les films de la bibliothèque sortis les [years] d'une saga, par
/// identifiant TMDB : Seerr ne dit pas lesquels on a, la bibliothèque si.
/// Une seule requête (filtrée par année), puis la correspondance TMDB.
final libraryByTmdbProvider = FutureProvider.autoDispose
    .family<Map<int, ItemBaseModel>, String>((ref, years) async {
  final list = [
    for (final y in years.split(','))
      if (int.tryParse(y) case final year?) year
  ];
  if (list.isEmpty) return const {};
  final response = await ref.read(jellyApiProvider).usersUserIdItemsGet(
      recursive: true,
      includeItemTypes: [BaseItemKind.movie],
      years: list,
      fields: [ItemFields.providerids],
      enableUserData: true,
      limit: 500,
      enableTotalRecordCount: false);
  return {
    for (final dto in response.body?.items ?? const <BaseItemDto>[])
      if (ItemBaseModel.fromBaseDto(dto, ref) case final item)
        if (int.tryParse(item.overview.tmdbId ?? '') case final tmdb?)
          tmdb: item
  };
});

/// Les autres films du réalisateur dans la bibliothèque, du plus récent au
/// plus ancien.
final directorMoviesProvider = FutureProvider.autoDispose
    .family<List<ItemBaseModel>, ({String personId, String exclude})>(
        (ref, key) async {
  final response = await ref.read(jellyApiProvider).usersUserIdItemsGet(
      personIds: [key.personId],
      recursive: true,
      includeItemTypes: [BaseItemKind.movie],
      sortBy: [ItemSortBy.premieredate],
      sortOrder: [SortOrder.descending],
      enableUserData: true,
      limit: 24,
      enableTotalRecordCount: false);
  return [
    for (final dto in response.body?.items ?? const <BaseItemDto>[])
      if (dto.id != key.exclude) ItemBaseModel.fromBaseDto(dto, ref)
  ];
});

/// Sous la distribution d'un film : sa saga, puis les films de son
/// réalisateur (sans ceux déjà dans la saga). Le bas de la fiche donne
/// envie de cliquer plutôt que de finir sur du vide.
List<Widget> movieMoreSlivers(
    BuildContext context, WidgetRef ref, MovieModel movie, EdgeInsets padding) {
  final tmdb = int.tryParse(movie.overview.tmdbId ?? '');
  final sagaId =
      tmdb == null ? null : ref.watch(movieSagaIdProvider(tmdb)).valueOrNull;
  final saga = sagaId == null
      ? null
      : ref.watch(
          entityProvider((kind: UpcomingFollowKind.collection, id: sagaId)));
  final parts =
      saga == null || saga.loading ? const <EntityTitle>[] : saga.catalogue;
  final years = {
    for (final t in parts)
      if (t.date?.year case final y?) y
  }.toList()
    ..sort();
  final owned = parts.isEmpty
      ? const <int, ItemBaseModel>{}
      : ref.watch(libraryByTmdbProvider(years.join(','))).valueOrNull ??
          const <int, ItemBaseModel>{};
  final inSaga = {for (final t in parts) owned[t.id]?.id}.nonNulls.toSet();
  final director = movie.overview.directors.firstOrNull;
  final others = director == null
      ? const <ItemBaseModel>[]
      : [
          for (final item in ref
                  .watch(directorMoviesProvider(
                      (personId: director.id, exclude: movie.id)))
                  .valueOrNull ??
              const <ItemBaseModel>[])
            if (!inSaga.contains(item.id)) item
        ];
  final locale = Localizations.localeOf(context).toString();
  return [
    if (parts.length >= 2 && sagaId != null)
      // Un film de la saga qu'on a ouvre sa fiche ; les autres se
      // demandent.
      _SagaSection(
          sagaId: sagaId,
          name: saga?.header?.name,
          padding: padding,
          tiles: [
            for (final t in parts)
              if (owned[t.id] case final item?)
                RecommendationTile.jellyfin(item: item)
              else
                upcomingTile(t.toEntry(), locale)
          ]),
    if (others.isNotEmpty)
      SliverPadding(
        padding: const EdgeInsets.only(top: AppSpacing.xl),
        sliver: SingleRowSection(
          title: 'Du même réalisateur',
          items: others,
          contentPadding: padding,
        ),
      ),
  ];
}

/// La saga sur une seule ligne, comme les autres rangées de la fiche : ce
/// qui dépasse passe derrière « tout voir (n) », qui ouvre sa page.
class _SagaSection extends StatelessWidget {
  const _SagaSection(
      {required this.sagaId,
      required this.name,
      required this.padding,
      required this.tiles});
  final int sagaId;
  final String? name;
  final EdgeInsets padding;
  final List<RecommendationTile> tiles;

  @override
  Widget build(BuildContext context) =>
      CrossAxisSliverBuilder(builder: (context, crossAxisExtent) {
        final columns = context.tokens.density
            .columnsFor(crossAxisExtent - padding.horizontal);
        final hidden = tiles.length - columns;
        return SliverMainAxisGroup(slivers: [
          SliverPadding(
            padding:
                padding.copyWith(top: AppSpacing.xl, bottom: AppSpacing.sm),
            sliver: SliverToBoxAdapter(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(
                      child: Text('Dans la même saga',
                          style: Theme.of(context).textTheme.headlineMedium)),
                  if (hidden > 0) ...[
                    const SizedBox(width: AppSpacing.xs),
                    FocusRing(
                      borderRadius: AppRadii.controlBorder,
                      onActivate: () => context.router.push(EntityRoute(
                          kind: UpcomingFollowKind.collection.name,
                          id: sagaId,
                          name: name)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: AppSpacing.xxs),
                        child: Text('tout voir ($hidden) ›',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: AppColors.textPrimary)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          RecommendationTileGrid(
              tiles: tiles, contentPadding: padding, maxRows: 1),
        ]);
      });
}
