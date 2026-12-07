import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/providers/connectivity_provider.dart'
    show offlineStateProvider;
import 'package:kinos/screens/dashboard/recommendation_tile.dart';
import 'package:kinos/seasonal/season.dart';
import 'package:kinos/seasonal/season_requests.dart';
import 'package:kinos/seasonal/season_row.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/poster_scroll_row.dart';

/// La rangée « Du moment » : les films de la bibliothèque, puis ceux à
/// demander. Silencieuse hors période ou sans rien à montrer.
class SeasonalRowSection extends ConsumerWidget {
  final EdgeInsets contentPadding;

  const SeasonalRowSection({required this.contentPadding, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const empty = SliverToBoxAdapter(child: SizedBox.shrink());
    final season = Season.at(DateTime.now());
    if (season == null) return empty;

    final row = ref
        .watch(seasonRowProvider((
          season: season,
          language: Localizations.localeOf(context).languageCode,
        )))
        .valueOrNull;
    if (row == null) return empty;
    final requests = ref.watch(offlineStateProvider)
        ? const <SeasonRequest>[]
        : row.requests;
    if (row.library.isEmpty && row.cached.isEmpty && requests.isEmpty) {
      return empty;
    }

    // Une seule catégorie, sur une ligne défilante : la bibliothèque d'abord,
    // puis les films à demander.
    final tiles = [
      for (final item in row.library) RecommendationTile.jellyfin(item: item),
      for (final film in row.cached)
        RecommendationTile.cachedJellyfin(
          itemId: film.id,
          title: film.title,
          year: film.year,
          image: film.image,
          isMovie: true,
        ),
      for (final film in requests.take(20))
        RecommendationTile.request(
          tmdbId: film.tmdbId,
          title: film.title,
          year: film.year,
          posterUrl: film.posterPath == null
              ? null
              : 'https://image.tmdb.org/t/p/w500${film.posterPath}',
        ),
    ];
    return SliverPadding(
      padding: contentPadding.copyWith(top: AppSpacing.xl),
      sliver: SliverToBoxAdapter(
        child: PosterScrollRow(
          key: ValueKey(season),
          title: season.title,
          itemCount: tiles.length,
          itemBuilder: (index, focusNode) => RecommendationTileCard(
              key: ValueKey(tiles[index].identity),
              tile: tiles[index],
              focusNode: focusNode),
        ),
      ),
    );
  }
}
