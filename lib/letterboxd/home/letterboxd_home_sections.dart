import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart';
import 'package:kinos/providers/connectivity_provider.dart'
    show offlineStateProvider;
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/dashboard/recommendation_tile.dart';
import 'package:kinos/theme/app_theme.dart';

import 'letterboxd_home_providers.dart';

/// Les quatre rangées Letterboxd de l'accueil, juste après « Pour vous » :
/// conseils des amis, watchlist disponible, watchlist à demander, tirage
/// du Top 500. Chacune n'apparaît que si elle a du contenu ; les films à
/// demander supposent un service Seerr sur le profil.
class LetterboxdHomeSections extends ConsumerStatefulWidget {
  const LetterboxdHomeSections(
      {required this.contentPadding, this.belowWatchlist, super.key});
  final EdgeInsets contentPadding;

  /// Rangées glissées sous la watchlist. Elles s'affichent aussi sans
  /// Letterboxd ou hors ligne.
  final Widget? belowWatchlist;

  @override
  ConsumerState<LetterboxdHomeSections> createState() => _SectionsState();
}

class _SectionsState extends ConsumerState<LetterboxdHomeSections> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(letterboxdHomeRefreshProvider.notifier).ensure();
      // Les films vus ailleurs depuis la dernière fois (au cinéma…).
      ref.read(letterboxdDiarySyncProvider.notifier).sync();
      ref.read(letterboxdFriendsSyncProvider.notifier).startup();
    });
  }

  @override
  Widget build(BuildContext context) {
    // Les notes des amis arrivent : les conseils peuvent enfin se calculer.
    ref.listen(letterboxdFriendsSyncProvider.select((s) => s.running),
        (was, running) {
      if (was == true && !running) {
        ref.read(letterboxdHomeRefreshProvider.notifier).ensure();
      }
    });
    ref.watch(letterboxdHeroPreloadProvider);
    final rows = ref.watch(offlineStateProvider)
        ? null
        : ref.watch(letterboxdHomeRowsProvider).valueOrNull;
    final canRequest = ref.watch(
        userProvider.select((u) => u?.seerrCredentials?.isConfigured ?? false));

    List<RecommendationTile> tiles(List<LetterboxdHomeEntry> entries) =>
        letterboxdTiles(entries, canRequest: canRequest);

    void seeWatchlist() =>
        context.router.push(const LetterboxdWatchlistRoute());
    List<Widget> section(String title, List<LetterboxdHomeEntry>? entries,
        [VoidCallback? onSeeAll]) {
      final list = tiles(entries ?? const []);
      return [
        if (list.isNotEmpty)
          SliverPadding(
            key: ValueKey(title),
            padding: const EdgeInsets.only(top: AppSpacing.xl),
            sliver: RecommendationRowGrid(
                title: title,
                tiles: list,
                onSeeAll: onSeeAll,
                contentPadding: widget.contentPadding),
          ),
      ];
    }

    return SliverMainAxisGroup(slivers: [
      ...section('Vos amis conseillent', rows?.friends),
      ...section('Votre watchlist', rows?.watchlistLibrary, seeWatchlist),
      ...section(
          'Watchlist · à demander', rows?.watchlistRequest, seeWatchlist),
      if (widget.belowWatchlist case final below?)
        KeyedSubtree(key: const ValueKey('belowWatchlist'), child: below),
      ...section('Les grands films de Letterboxd', rows?.top),
    ]);
  }
}

/// Tuiles d'une rangée Letterboxd : la fiche de la bibliothèque quand le
/// film y est, sinon la tuile « À demander » (seulement si Seerr est
/// configuré).
List<RecommendationTile> letterboxdTiles(List<LetterboxdHomeEntry> entries,
        {required bool canRequest}) =>
    [
      for (final entry in entries)
        if (entry.item case final item?)
          RecommendationTile.jellyfin(item: item)
        else if (canRequest)
          if (int.tryParse(entry.film.tmdbId) case final tmdbId?)
            RecommendationTile.request(
                tmdbId: tmdbId,
                title: entry.film.title,
                year: entry.film.year,
                posterUrl: entry.film.posterUrl),
    ];

/// Rangées Letterboxd d'une page de genre : conseils des amis, watchlist
/// (disponible, à demander) et Top 500, limités au genre. Elles arrivent
/// quand elles sont prêtes, sans retarder le reste de la page.
class LetterboxdGenreSections extends ConsumerWidget {
  const LetterboxdGenreSections(
      {required this.label, required this.contentPadding, super.key});
  final String label;
  final EdgeInsets contentPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(offlineStateProvider)) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final rows = ref.watch(letterboxdGenreRowsProvider(label)).valueOrNull;
    if (rows == null) return const SliverToBoxAdapter(child: SizedBox.shrink());
    final canRequest = ref.watch(
        userProvider.select((u) => u?.seerrCredentials?.isConfigured ?? false));
    final sections = [
      ('Vos amis conseillent', letterboxdTiles(rows.friends, canRequest: canRequest)),
      ('Votre watchlist', letterboxdTiles(rows.watchlistLibrary, canRequest: canRequest)),
      ('Watchlist · à demander', letterboxdTiles(rows.watchlistRequest, canRequest: canRequest)),
      ('Les grands films de Letterboxd', letterboxdTiles(rows.top, canRequest: canRequest)),
    ];
    return SliverMainAxisGroup(slivers: [
      for (final (title, list) in sections)
        if (list.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.only(top: AppSpacing.xl),
            sliver: RecommendationRowGrid(
                key: ValueKey(title),
                title: title,
                tiles: list,
                contentPadding: contentPadding),
          ),
    ]);
  }
}
