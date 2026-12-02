import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/letterboxd/letterboxd_import_controller.dart'
    show letterboxdDiscoveryClient;
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/dashboard/recommendation_tile.dart';
import 'package:kinos/screens/dashboard/single_row_section.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/upcoming/entity/entity_providers.dart';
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
      limit: 24);
  return [
    for (final dto in response.body?.items ?? const <BaseItemDto>[])
      if (dto.id != key.exclude) ItemBaseModel.fromBaseDto(dto, ref)
  ];
});

/// Sous la distribution d'un film : sa saga, puis les films de son
/// réalisateur. Le bas de la fiche donne envie de cliquer plutôt que de
/// finir sur du vide.
List<Widget> movieMoreSlivers(
    BuildContext context, WidgetRef ref, MovieModel movie, EdgeInsets padding) {
  final tmdb = int.tryParse(movie.overview.tmdbId ?? '');
  final sagaId =
      tmdb == null ? null : ref.watch(movieSagaIdProvider(tmdb)).valueOrNull;
  final saga = sagaId == null
      ? const <Widget>[]
      : _sagaSlivers(context, ref, sagaId, padding);
  final director = movie.overview.directors.firstOrNull;
  final others = director == null
      ? const <ItemBaseModel>[]
      : ref
              .watch(directorMoviesProvider(
                  (personId: director.id, exclude: movie.id)))
              .valueOrNull ??
          const <ItemBaseModel>[];
  return [
    ...saga,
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

List<Widget> _sagaSlivers(
    BuildContext context, WidgetRef ref, int sagaId, EdgeInsets padding) {
  final state = ref
      .watch(entityProvider((kind: UpcomingFollowKind.collection, id: sagaId)));
  final parts = state.catalogue;
  if (state.loading || parts.length < 2) return const [];
  final locale = Localizations.localeOf(context).toString();
  return [
    SliverPadding(
      padding: padding.copyWith(top: AppSpacing.xl, bottom: AppSpacing.sm),
      sliver: SliverToBoxAdapter(
          child: Text('Dans la même saga',
              style: Theme.of(context).textTheme.headlineMedium)),
    ),
    RecommendationTileGrid(
        tiles: [for (final t in parts) upcomingTile(t.toEntry(), locale)],
        contentPadding: padding),
  ];
}
