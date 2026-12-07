import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/letterboxd/letterboxd_import_controller.dart';
import 'package:kinos/providers/connectivity_provider.dart'
    show offlineStateProvider;
import 'package:kinos/providers/dashboard/home_row_random_seed_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/providers/recommendation_providers.dart';
import 'package:kinos/screens/dashboard/recommendation_tile.dart';
import 'package:kinos/seasonal/season.dart';
import 'package:kinos/seasonal/season_requests.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/poster_scroll_row.dart';

/// Films de la période à demander, cherchés une fois par session. Vide sans
/// Seerr sur le profil, ou en cas d'échec.
final seasonRequestsProvider = FutureProvider.family<List<SeasonRequest>,
    ({Season season, String language})>((ref, key) async {
  final credentials =
      ref.watch(userProvider.select((user) => user?.seerrCredentials));
  if (credentials?.isConfigured != true) return const [];
  final unwatchedFuture = ref.read(unwatchedLibraryProvider.future);
  final playedFuture = ref.read(playedItemsProvider.future);
  final library = [...await unwatchedFuture, ...await playedFuture];
  final client = letterboxdDiscoveryClient(credentials);
  if (client == null) return const [];
  try {
    return await seasonRequests(
      client,
      key.season,
      owned: {
        for (final item in library)
          if (int.tryParse(item.overview.tmdbId ?? '') case final id?) id
      },
      language: key.language,
      now: DateTime.now(),
    );
  } catch (_) {
    return const [];
  } finally {
    client.close();
  }
});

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

    final unwatched = ref.watch(unwatchedLibraryProvider).valueOrNull;
    final played = ref.watch(playedItemsProvider).valueOrNull;
    if (unwatched == null || played == null) return empty;

    final items = seasonalItems(
      season,
      [...unwatched, ...played],
      seed: ref.watch(homeRowRandomSeedProvider),
    );
    final requests = ref.watch(offlineStateProvider)
        ? const <SeasonRequest>[]
        : ref
                .watch(seasonRequestsProvider((
                  season: season,
                  language: Localizations.localeOf(context).languageCode,
                )))
                .valueOrNull ??
            const <SeasonRequest>[];

    if (items.isEmpty && requests.isEmpty) return empty;

    // Une seule catégorie, sur une ligne défilante : la bibliothèque d'abord,
    // puis les films à demander.
    final tiles = [
      for (final item in items) RecommendationTile.jellyfin(item: item),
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
