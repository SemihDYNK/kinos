import 'package:kinos/recommendations/library_index/library_index_provider.dart';
import 'package:kinos/update/update_dialog.dart';
import 'package:kinos/letterboxd/home/letterboxd_home_sections.dart';
import 'package:kinos/seasonal/seasonal_row_section.dart';
import 'package:kinos/screens/dashboard/genre_browse_section.dart';
import 'package:kinos/widgets/shared/page_motion.dart';
import 'dart:async';
import 'package:kinos/providers/dashboard/catalog_navigation_provider.dart';
import 'package:kinos/screens/dashboard/catalog_home_screen.dart';
import 'package:kinos/stats/follow_elsewhere.dart';
import 'package:kinos/stats/other_servers_backfill.dart';
import 'package:kinos/stats/wrapped/wrapped_home_card.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/media_playback_model.dart';
import 'package:kinos/models/settings/home_row_model.dart';
import 'package:kinos/providers/dashboard_mode_provider.dart';
import 'package:kinos/providers/dashboard_provider.dart';
import 'package:kinos/providers/dashboard/hero_items_provider.dart';
import 'package:kinos/providers/dashboard/home_freshness.dart';
import 'package:kinos/providers/settings/home_rows_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/profiles/servers/opening_server_view.dart';
import 'package:kinos/profiles/servers/server_passage.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/profiles/servers/server_switcher.dart';
import 'package:kinos/providers/views_provider.dart';
import 'package:kinos/screens/dashboard/home_hero_section.dart';
import 'package:kinos/screens/dashboard/home_row_section.dart';
import 'package:kinos/screens/dashboard/music_dashboard_screen.dart';
import 'package:kinos/screens/dashboard/catalog_inventory_section.dart';
import 'package:kinos/screens/dashboard/recently_added_section.dart';
import 'package:kinos/screens/dashboard/recommendation_row_section.dart';
import 'package:kinos/screens/dashboard/seed_row_section.dart';
import 'package:kinos/screens/dashboard/seerr_discovery_section.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/dashboard/thread_section.dart';
import 'package:kinos/screens/home_screen.dart';
import 'package:kinos/screens/shared/nested_scaffold.dart';
import 'package:kinos/screens/shared/nested_sliver_appbar.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/sliver_list_padding.dart';
import 'package:kinos/screens/shared/startup_home.dart';
import 'package:kinos/widgets/shared/pull_to_refresh.dart';

/// Types de collection dans le périmètre du projet — films et séries
/// uniquement (cf. CLAUDE.md § Périmètre).
const _dashboardCollectionTypes = {
  CollectionType.movies,
  CollectionType.tvshows,
  CollectionType.boxsets,
  CollectionType.homevideos,
};

@RoutePage()
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({
    super.key,
  });

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  late final Timer _timer;
  late final Timer _otherServers;
  final GlobalKey<RefreshIndicatorState> _refreshIndicatorKey =
      GlobalKey<RefreshIndicatorState>();

  @override
  void initState() {
    super.initState();
    // Un simple coup d'œil à l'horloge : les requêtes ne partent que si
    // quelque chose est à relire (cf. [HomeFreshness.due]).
    _timer =
        Timer.periodic(const Duration(seconds: 15), (_) => _refreshIfDue());
    Future.microtask(() => _enqueue(_open).ignore());
    // Les séances des autres serveurs du profil, une fois l'accueil servi.
    _otherServers = Timer(otherServersDelay,
        () => ref.read(otherServersBackfillProvider).run().ignore());
  }

  @override
  void dispose() {
    _timer.cancel();
    _otherServers.cancel();
    super.dispose();
  }

  /// Une relecture à la fois, dans l'ordre : deux en même temps
  /// s'annuleraient l'une l'autre.
  Future<void>? _running;
  Future<void>? _afterAction;

  Future<void> _enqueue(Future<void> Function() refresh) {
    final previous = _running;
    late final Future<void> next;
    next = () async {
      try {
        await previous;
      } catch (_) {
        // Déjà signalé à qui l'attendait.
      }
      try {
        if (mounted) await refresh();
      } finally {
        if (identical(_running, next)) _running = null;
      }
    }();
    return _running = next;
  }

  String? get _userId => ref.read(userProvider)?.id;

  /// Personne ne regarde l'accueil : lecture en cours, fenêtre réduite ou
  /// accueil caché sous une autre page.
  bool get _idle {
    final playback = ref.read(mediaPlaybackProvider);
    return playback.playing ||
        playback.state == VideoPlayerState.fullScreen ||
        !TickerMode.getValuesNotifier(context).value.enabled ||
        const {
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.detached,
        }.contains(WidgetsBinding.instance.lifecycleState);
  }

  void _refreshIfDue() {
    if (!mounted || _running != null) return;
    final due = ref
        .read(homeFreshnessProvider)
        .due(_userId, DateTime.now(), idle: _idle);
    switch (due) {
      case HomeRefresh.none:
        return;
      case HomeRefresh.lists:
        _enqueue(_refreshLists).ignore();
      case HomeRefresh.full:
        _enqueue(_refreshAll).ignore();
    }
  }

  /// Reprises et « à suivre » : ils bougent dès qu'une lecture se termine.
  List<String> _watching() {
    final dashboard = ref.read(dashboardProvider);
    return [
      for (final item in [...dashboard.resumeVideo, ...dashboard.nextUp])
        item.id
    ];
  }

  /// À l'ouverture : le démarrage a déjà lu les rangées, et la bibliothèque
  /// se synchronise d'elle-même à sa première lecture. Ne reste que le
  /// profil, et les médiathèques si leur réglage a changé entre-temps.
  Future<void> _open() async {
    try {
      await ref.read(startupHomeProvider.future);
    } catch (_) {
      // Relu ci-dessous ou au prochain passage.
    }
    if (!mounted) return;
    final freshness = ref.read(homeFreshnessProvider);
    final user = _userId;
    if (freshness.userId != user || freshness.lists == null) {
      return _refreshAll();
    }
    if (freshness.full != null) return;
    List<List<String>?> libraries() {
      final account = ref.read(userProvider);
      return [
        account?.latestItemsExcludes,
        account?.userConfiguration?.orderedViews,
      ];
    }

    final before = libraries();
    await ref.read(userProvider.notifier).updateInformation();
    if (!mounted) return;
    final after = libraries();
    if (ref.read(viewsProvider).views.isEmpty ||
        !listEquals(before[0], after[0]) ||
        !listEquals(before[1] ?? const [], after[1] ?? const [])) {
      await ref.read(viewsProvider.notifier).fetchViews();
      if (!mounted) return;
      await ref.read(dashboardProvider.notifier).fetchNextUpAndResume();
      if (!mounted) return;
    }
    _noteFull(user);
  }

  void _noteFull(String? user) => ref.read(homeFreshnessProvider).noteFull(
      user, DateTime.now(),
      complete: ref.read(viewsProvider).views.isNotEmpty);

  /// Tirer pour rafraîchir, F5, et toutes les dix minutes.
  Future<void> _refreshAll() async {
    final user = _userId;
    try {
      await ref.read(userProvider.notifier).updateInformation();
      if (!mounted) return;
      await ref.read(viewsProvider.notifier).fetchViews();
      if (!mounted) return;
      await ref.read(dashboardProvider.notifier).fetchNextUpAndResume();
    } finally {
      // Même en échec : le prochain essai attend son tour.
      if (mounted) _noteFull(user);
    }
    if (!mounted) return;
    ref.read(libraryIndexRefreshProvider.notifier).state++;
  }

  Future<void> _refreshLists() async {
    final user = _userId;
    final before = _watching();
    try {
      await ref.read(dashboardProvider.notifier).fetchNextUpAndResume();
    } finally {
      if (mounted) {
        ref.read(homeFreshnessProvider).noteLists(user, DateTime.now());
      }
    }
    if (!mounted) return;
    // Quelque chose a été regardé ailleurs : la bibliothèque suit.
    if (!listEquals(before, _watching())) scheduleLibrarySync(ref.read);
  }

  /// Après un marquage, un favori ou une lecture. Des actions rapprochées
  /// partagent la relecture qui attend son tour, et une seule synchro de la
  /// bibliothèque.
  Future<void> _refreshAfterAction() {
    scheduleLibrarySync(ref.read);
    return _afterAction ??= _enqueue(() async {
      _afterAction = null;
      final user = _userId;
      await ref.read(viewsProvider.notifier).fetchViews();
      if (!mounted) return;
      await ref.read(dashboardProvider.notifier).fetchNextUpAndResume();
      if (!mounted) return;
      ref.read(homeFreshnessProvider).noteLists(user, DateTime.now());
    });
  }

  @override
  Widget build(BuildContext context) {
    // Une nouvelle version publiée : proposée une fois, depuis l'accueil.
    listenForUpdates(ref, () => this.context);
    // Un autre serveur du profil : tout l'accueil est à relire, sans attendre
    // ce qui était demandé à l'ancien.
    ref.listen(serverSessionProvider, (previous, next) {
      if (previous == null || next == null) return;
      _running = null;
      _afterAction = null;
      final refresh = _enqueue(_refreshAll);
      ref.read(serverPassageProvider).home = refresh;
      refresh.ignore();
    });
    final opening = ref.watch(serverSwitcherProvider);
    if (opening != null) return OpeningServerView(server: opening);
    final scope = ref.watch(catalogScopeProvider);
    final index = scope == allCatalog
        ? 0
        : scope.kind == BaseItemKind.movie
            ? 1
            : 2;
    return CatalogPageMotion(
        index: index,
        child: scope == allCatalog
            ? _buildDashboard(context)
            : CatalogHomeScreen(scope: scope, onAction: _refreshAfterAction));
  }

  Widget _buildDashboard(BuildContext context) {
    if (ref.watch(musicDashboardModeProvider)) {
      return const MusicDashboardScreen();
    }

    // horizontalPadding: AppSpacing.screenPadding — explicite, sinon
    // adaptivePadding retombe sur son défaut interne (12) : le bandeau
    // aligne son contenu sur AppSpacing.screenPadding, donc les titres de
    // section en dessous (qui partagent ce même `padding`) doivent viser la
    // même valeur pour rester alignés verticalement avec lui.
    final padding = AdaptiveLayout.adaptivePadding(context,
        horizontalPadding: AppSpacing.screenPadding);
    final dashboardData = ref.watch(dashboardProvider);
    final curtainUp = ref.watch(startupCurtainPhaseProvider) !=
        StartupCurtainPhase.none;
    final views = ref.watch(viewsProvider);
    final allRows = ref.watch(homeRowsProvider);
    final enabledRows = allRows.where((row) => row.enabled).toList();
    // Rangées de recommandation (lot B) séparées du reste : rendues plus
    // haut sur la page, entre "Continuer à regarder" et "Ajouts récents"
    // (cf. spec), pas après comme les rangées configurables classiques.
    // Toujours dans `homeRowsProvider`/`homeRows` (même activation,
    // même réordonnancement clavier/glisser-déposer que les autres) —
    // seule leur position d'affichage est différente, cf.
    // `HomeRowType.forYou`/`.setAside`.
    final recommendationRows = enabledRows
        .where((row) =>
            row.type == HomeRowType.forYou || row.type == HomeRowType.setAside)
        .toList();
    // Types catégorie du lot graines/inventaire (cf. le commentaire sur
    // `HomeRowType`) : comme les deux ci-dessus, activés/réordonnés via
    // `homeRowsProvider`, mais routés vers leurs propres sections
    // (`TasteSeedRowsSection`/`CatalogInventorySection`) plutôt que la
    // boucle générique ci-dessous — leur contenu réel (0 à N sous-rangées
    // dynamiques) ne vient jamais de `homeRowItemsProvider`.
    final enabledCatalogTypes = enabledRows.map((r) => r.type).toSet();
    final showTasteSeeds = enabledCatalogTypes.contains(HomeRowType.tasteSeeds);
    final homeRows = enabledRows
        .where((row) =>
            row.type != HomeRowType.forYou &&
            row.type != HomeRowType.setAside &&
            row.type != HomeRowType.tasteSeeds &&
            row.type != HomeRowType.seerrDiscovery &&
            row.type != HomeRowType.seasonal &&
            row.type != HomeRowType.thread &&
            row.type != HomeRowType.catalogWellRated &&
            row.type != HomeRowType.catalogNarrowGenres &&
            row.type != HomeRowType.catalogDecades &&
            row.type != HomeRowType.catalogLongFilms)
        .toList();

    final recentlyAdded = views.dashboardViews
        .where(
            (view) => _dashboardCollectionTypes.contains(view.collectionType))
        .expand((view) => view.recentlyAdded)
        .toList();

    final heroItems =
        ref.watch(heroItemsProvider).asData?.value ?? const <ItemBaseModel>[];
    // resumeVideo d'abord (déjà en cours), puis nextUp — dédoublonnés.
    final seenContinue = <String>{};
    // Et ce qui a été regardé sur un autre serveur du profil.
    final followed = ref.watch(followedElsewhereProvider).valueOrNull;
    final here = [...dashboardData.resumeVideo, ...dashboardData.nextUp]
        .where((item) => seenContinue.add(item.id))
        .toList();
    final continueWatching = followed?.applyTo(here) ?? here;

    return NestedScaffold(
      body: PullToRefresh(
        refreshKey: _refreshIndicatorKey,
        displacement: 80 + MediaQuery.of(context).viewPadding.top,
        refreshOnStart: false,
        onRefresh: () => _enqueue(_refreshAll),
        onAction: _refreshAfterAction,
        child: (context) => CustomScrollView(
          controller: AdaptiveLayout.scrollOf(context, HomeTabs.dashboard),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Sur desktop, le bandeau passe derrière le chrome translucide.
            // Sans bandeau, conserver l'espace de sécurité pour les rangées.
            if (heroItems.isEmpty || !AdaptiveLayout.isDesktop(context))
              const DefaultSliverTopBadding(),
            if (AdaptiveLayout.viewSizeOf(context) == ViewSize.phone)
              NestedSliverAppBar(
                route: LibrarySearchRoute(),
                parent: context,
              ),
            HomeHeroSection(
              heroItems: heroItems,
              resumeItems: continueWatching,
              contentPadding: padding,
            ),
            // Du 24 au 31 décembre, l'annonce du Wrapped de l'année, sous
            // « Continuer à regarder ».
            WrappedHomeCard(contentPadding: padding),
            // Tout ce qui suit est hors de l'écran à l'ouverture. Ces rangées
            // lancent leurs chargements en se construisant : construites sous
            // le rideau, leurs réponses tombaient en pleine ouverture et
            // occupaient le fil principal (le faisceau sautait des images).
            // Elles se construisent une fois le rideau retiré.
            if (!curtainUp) ...[
              if (enabledCatalogTypes.contains(HomeRowType.thread))
                ThreadSection(contentPadding: padding),
              // Une rangée de tuiles, chacune mène à la page de son genre.
              if (enabledCatalogTypes.contains(HomeRowType.catalogNarrowGenres))
                GenreBrowseSection(scope: allCatalog, contentPadding: padding),
              if (enabledCatalogTypes.contains(HomeRowType.seasonal))
                SeasonalRowSection(contentPadding: padding),
              // Entre "Continuer à regarder" et "Ajouts récents" (cf. spec)
              // — en dehors du SliverStack/FadingHeroBackdrop ci-dessus,
              // donc sur AppColors.background pur comme tout ce qui suit,
              // jamais teinté (cf. CLAUDE.md § Bandeau teinté : "la grille
              // Ajouts récents et tout ce qui suit restent sur #0A0A0A
              // pur").
              for (final row in recommendationRows)
                SliverPadding(
                  padding: const EdgeInsets.only(top: AppSpacing.xl),
                  sliver: switch (row.type) {
                    // Rangées Letterboxd juste après « Pour vous ».
                    HomeRowType.forYou => SliverMainAxisGroup(slivers: [
                        ForYouRowSection(row: row, contentPadding: padding),
                        LetterboxdHomeSections(
                          contentPadding: padding,
                          // « Après …, noté 5 sur 5 », sous la watchlist.
                          belowWatchlist: showTasteSeeds
                              ? TasteSeedRowsSection(contentPadding: padding)
                              : null,
                        ),
                      ]),
                    HomeRowType.setAside =>
                      SetAsideRowSection(row: row, contentPadding: padding),
                    _ => const SliverToBoxAdapter(child: SizedBox.shrink()),
                  },
                ),
              // Sans « Pour vous », les rangées Letterboxd ne sont pas là.
              if (showTasteSeeds &&
                  !enabledCatalogTypes.contains(HomeRowType.forYou))
                TasteSeedRowsSection(contentPadding: padding),
              for (final row in enabledRows
                  .where((row) => row.type == HomeRowType.seerrDiscovery)
                  .take(1))
                SeerrDiscoverySection(
                    key: ValueKey(row.id), row: row, contentPadding: padding),
              SliverPadding(
                padding: const EdgeInsets.only(top: AppSpacing.xl),
                sliver: CatalogInventorySection(
                  contentPadding: padding,
                  showWellRated:
                      enabledCatalogTypes.contains(HomeRowType.catalogWellRated),
                  showNarrowGenres: false,
                  showDecades:
                      enabledCatalogTypes.contains(HomeRowType.catalogDecades),
                  showLongFilms:
                      enabledCatalogTypes.contains(HomeRowType.catalogLongFilms),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.only(top: AppSpacing.xl),
                sliver: RecentlyAddedSection(
                  items: recentlyAdded,
                  contentPadding: padding,
                ),
              ),
              for (final row in homeRows)
                SliverPadding(
                  padding: const EdgeInsets.only(top: AppSpacing.xl),
                  sliver: HomeRowSection(
                    row: row,
                    contentPadding: padding,
                  ),
                ),
            ],
            const DefaultSliverBottomPadding(),
          ],
        ),
      ),
    );
  }
}
