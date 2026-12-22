import 'dart:async';
import 'package:kinos/upcoming/entity/entity_search.dart';
import 'package:kinos/upcoming/upcoming_models.dart'
    show UpcomingFollowKind, tmdbImage;
import 'package:kinos/upcoming/upcoming_strings.dart' show EntityStrings;
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:kinos/widgets/shared/glass_tabs.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:kinos/providers/dashboard/catalog_navigation_provider.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/profiles/servers/server_passage.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/widgets/navigation_scaffold/components/profile_bubble.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/shared/media_navigation.dart';
import 'package:kinos/seerr/seerr_models.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';
import 'package:kinos/providers/theme/app_theme_provider.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/kinos_image.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';
import 'package:kinos/widgets/shared/scroll_glass.dart';

/// Le verre de la barre, pour les tests.
@visibleForTesting
const topGlassKey = ValueKey('top-glass');

final _capsuleKey = GlobalKey(debugLabel: 'CatalogCapsule');

class CatalogNavigationBar extends ConsumerStatefulWidget {
  const CatalogNavigationBar({required this.child, super.key});
  final Widget child;

  @override
  ConsumerState<CatalogNavigationBar> createState() =>
      _CatalogNavigationBarState();
}

class _CatalogNavigationBarState extends ConsumerState<CatalogNavigationBar> {
  /// Les pages défilées, par route et par onglet : en y revenant, la barre
  /// retrouve tout de suite son verre.
  final _scrolled = <(String, CatalogScope)>{};

  /// Celles dont l'image n'est plus à l'écran : la lueur devient neutre.
  final _past = <(String, CatalogScope)>{};

  /// La page ouverte ; null sur une fiche, qui n'a pas de barre.
  (String, CatalogScope)? _page;
  bool _searching = false;

  bool _onMetrics(ScrollMetrics metrics, int depth) {
    final page = _page;
    if (page == null || depth != 0 || metrics.axis != Axis.vertical) {
      return false;
    }
    final scrolled = metrics.pixels > AppNavigation.scrollThreshold;
    final past =
        metrics.pixels > metrics.viewportDimension * AppNavigation.imageGone;
    if (scrolled != _scrolled.contains(page) || past != _past.contains(page)) {
      setState(() {
        scrolled ? _scrolled.add(page) : _scrolled.remove(page);
        past ? _past.add(page) : _past.remove(page);
      });
    }
    return false;
  }

  /// La barre latérale suit : elle perd la couleur de l'image avec elle.
  void _tell({required bool scrolled, required double veil}) {
    if (ref.read(pageScrolledProvider) == scrolled &&
        ref.read(topVeilProvider) == veil) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(pageScrolledProvider.notifier).state = scrolled;
      ref.read(topVeilProvider.notifier).state = veil;
    });
  }

  @override
  Widget build(BuildContext context) {
    final child = NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => _onMetrics(n.metrics, n.depth),
      child: NotificationListener<ScrollNotification>(
          onNotification: (n) => _onMetrics(n.metrics, n.depth),
          child: widget.child),
    );
    final route = context.router.current.name;
    final visible = !{
      DetailsRoute.name,
      SeerrDetailsRoute.name,
      ArrTitleDetailsRoute.name,
      EntityRoute.name,
      PhotoViewerRoute.name,
      LiveTvRoute.name,
    }.contains(route);
    // La même place dans l'arbre avec ou sans capsule : un passage d'un
    // serveur à l'autre continue quand la page change.
    if (!visible) {
      _page = null;
      _tell(scrolled: false, veil: 0);
      return Stack(
          fit: StackFit.passthrough,
          children: [ServerPassageView(child: child)]);
    }
    final scope = ref.watch(catalogScopeProvider);
    _page = (route, scope);
    // En haut de page, ni verre ni fond : la barre se lit sur la page même.
    final scrolled = _scrolled.contains(_page);
    final veil = veilStrength(
        // Le bandeau des statistiques n'a pas de palette.
        route == StatsRoute.name
            ? null
            : ref.watch(heroPaletteProvider.select((p) => p.edges?.top)),
        ground: AppNavigation.topInkGround,
        atInk: AppNavigation.topVeilAtInk,
        max: AppNavigation.topVeil);
    _tell(scrolled: _past.contains(_page), veil: scrolled ? 0 : veil);
    final glass = scrolled || _searching;
    final configured = ref.watch(userProvider
        .select((user) => user?.seerrCredentials?.isConfigured ?? false));
    void select(CatalogScope value) {
      ref.read(catalogScopeProvider.notifier).state = value;
      context.router.navigate(const DashboardRoute());
    }

    Widget tab(String label, bool active, VoidCallback action) => FocusRing(
          onActivate: action,
          borderRadius: AppTopNavigation.tabBorder,
          child: SizedBox(
            height: AppNavigation.rowHeight,
            child: Stack(alignment: Alignment.center, children: [
              Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  child: Text(label,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: active
                              ? AppColors.textPrimary
                              : AppColors.textPrimary
                                  .withValues(alpha: AppNavigation.idleTab)))),
            ]),
          ),
        );
    final Widget page;
    if ({
      DashboardRoute.name,
      SeerrSearchRoute.name,
      GenrePageRoute.name,
      UpcomingRoute.name,
      CollectionRoute.name,
      StatsRoute.name,
    }.contains(route)) {
      page = child;
    } else if ({
      LibrarySearchRoute.name,
      ArrHomeRoute.name,
      SeerrRoute.name,
      SettingsRoute.name
    }.contains(route)) {
      page = AdaptiveLayout(
        data: AdaptiveLayout.of(context).copyWith(
            topBarHeight: AdaptiveLayout.of(context).topBarHeight +
                AppTopNavigation.contentInset),
        child: child,
      );
    } else {
      page = Padding(
          padding: const EdgeInsets.only(top: AppTopNavigation.contentInset),
          child: child);
    }
    final top = MediaQuery.paddingOf(context).top + AppSpacing.sm;
    // Le premier onglet s'aligne sur les titres de la page ; la barre ne passe
    // jamais sous la bulle.
    final start = AdaptiveLayout.of(context).sideBarWidth +
        AppSpacing.screenPadding -
        AppSpacing.md -
        AppSpacing.xxs -
        FocusRing.contentInset(context);
    const end = AppSpacing.screenPadding +
        AppTopNavigation.capsuleHeight +
        AppSpacing.sm;
    final glow = _past.contains(_page) || route != DashboardRoute.name
        ? AppColors.textPrimary
        : ref.watch(heroPaletteProvider.select((p) => p.light.withValues(
            alpha: glowShare(p.edges?.top, p.light,
                ground: AppNavigation.topInkGround,
                ceiling: AppNavigation.topGlowCeiling))));
    return Stack(fit: StackFit.passthrough, children: [
      ServerPassageView(child: page),
      Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: AppNavigation.topVeilExtent,
          child: AnimatedOpacity(
              opacity: scrolled ? 0 : 1,
              duration: AppMotion.enabled(context)
                  ? AppDurations.scrollGlass
                  : Duration.zero,
              child:
                  NavigationVeil(from: Alignment.topCenter, strength: veil))),
      PositionedDirectional(
          end: AppSpacing.screenPadding,
          top: top,
          child: ProfileBubble(glass: glass)),
      PositionedDirectional(
        start: start,
        end: end,
        top: top,
        child: Align(
            alignment: AlignmentDirectional.topStart,
            child: Stack(key: _capsuleKey, clipBehavior: Clip.none, children: [
              Positioned.fill(
                  child: ScrollGlass(
                      key: topGlassKey,
                      visible: glass,
                      borderRadius: AppTopNavigation.capsuleBorder,
                      child: const SizedBox.expand())),
              Material(
                  type: MaterialType.transparency,
                  // Même retrait partout : la pastille de l'onglet actif suit
                  // la courbe de la capsule.
                  child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xxs),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(
                            child: GlowRoom(
                                child: SingleChildScrollView(
                                    clipBehavior: Clip.none,
                                    scrollDirection: Axis.horizontal,
                                    child: GlassTabs(
                                        glow: glow,
                                        activeIndex: route ==
                                                DashboardRoute.name
                                            ? scope == allCatalog
                                                ? 0
                                                : scope.libraryId == null &&
                                                        scope.kind ==
                                                            BaseItemKind.movie
                                                    ? 1
                                                    : scope.libraryId == null &&
                                                            scope.kind ==
                                                                BaseItemKind
                                                                    .series
                                                        ? 2
                                                        : null
                                            : configured &&
                                                    route ==
                                                        SeerrSearchRoute.name
                                                ? 3
                                                : null,
                                        children: [
                                          tab(
                                              'À la une',
                                              route == DashboardRoute.name &&
                                                  scope == allCatalog,
                                              () => select(allCatalog)),
                                          tab(
                                              'Films',
                                              route == DashboardRoute.name &&
                                                  scope.kind ==
                                                      BaseItemKind.movie &&
                                                  scope.libraryId == null,
                                              () => select((
                                                    kind: BaseItemKind.movie,
                                                    libraryId: null
                                                  ))),
                                          tab(
                                              'Séries',
                                              route == DashboardRoute.name &&
                                                  scope.kind ==
                                                      BaseItemKind.series &&
                                                  scope.libraryId == null,
                                              () => select((
                                                    kind: BaseItemKind.series,
                                                    libraryId: null
                                                  ))),
                                          if (configured)
                                            tab(
                                                'Découvrir',
                                                route == SeerrSearchRoute.name,
                                                () => context.router.navigate(
                                                    SeerrSearchRoute(
                                                        mode: SeerrSearchMode
                                                            .search))),
                                        ])))),
                        const SizedBox(width: AppSpacing.xs),
                        _CatalogSearchButton(
                            pageContext: context,
                            anchorKey: _capsuleKey,
                            onActiveChanged: (active) =>
                                setState(() => _searching = active)),
                      ]))),
            ])),
      ),
    ]);
  }
}

/// Pilote la recherche de la barre du haut depuis l'extérieur, pour que le
/// raccourci global (Ctrl K) ouvre le même champ que le bouton.
class CatalogSearchController {
  _CatalogSearchButtonState? _state;

  /// Vrai tant que la barre du haut, et donc son champ, est affichée.
  bool get isAttached => _state != null;
  // Différé à la fin de la frame : le raccourci peut arriver pendant une
  // mise en page en cours, où changer la taille du bouton est interdit.
  void open() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _state?._activate());
    WidgetsBinding.instance.ensureVisualUpdate();
  }
}

final catalogSearchController = CatalogSearchController();

/// Ouvre la recherche rapide dans la barre du haut. Hors des écrans qui
/// l'affichent (fiches détail…), bascule sur la page de recherche de la
/// bibliothèque.
void showCatalogSearch(BuildContext context) {
  if (catalogSearchController.isAttached) {
    catalogSearchController.open();
  } else {
    context.router.push(LibrarySearchRoute());
  }
}

/// Bouton « Rechercher » de la barre du haut : activé, il devient lui-même
/// le champ de saisie, et les résultats pendent dessous dans un voile ancré.
class _CatalogSearchButton extends StatefulWidget {
  const _CatalogSearchButton(
      {required this.pageContext,
      required this.anchorKey,
      required this.onActiveChanged});
  final BuildContext pageContext;
  final ValueChanged<bool> onActiveChanged;

  /// La capsule entière : les résultats pendent sous son bord, alignés à
  /// droite, plutôt que sous le seul champ.
  final GlobalKey anchorKey;

  @override
  State<_CatalogSearchButton> createState() => _CatalogSearchButtonState();
}

class _CatalogSearchButtonState extends State<_CatalogSearchButton> {
  final _popover = AnchoredPopoverController();
  final _text = TextEditingController();
  final _buttonFocus = FocusNode(debugLabel: 'CatalogSearchButton');
  final _fieldFocus = FocusNode(debugLabel: 'CatalogSearchField');
  final _firstResultFocus = FocusNode(debugLabel: 'CatalogSearchFirstResult');
  Timer? _debounce;
  bool _active = false;
  bool _typing = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    catalogSearchController._state = this;
    _fieldFocus.addListener(_onFieldFocus);
  }

  @override
  void dispose() {
    if (catalogSearchController._state == this) {
      catalogSearchController._state = null;
    }
    _debounce?.cancel();
    _text.dispose();
    _buttonFocus.dispose();
    _fieldFocus.dispose();
    _firstResultFocus.dispose();
    super.dispose();
  }

  void _activate() {
    if (_active) {
      _fieldFocus.requestFocus();
      return;
    }
    setState(() => _active = true);
    widget.onActiveChanged(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _active) _fieldFocus.requestFocus();
    });
  }

  /// Referme le champ. [restoreFocus] rend le focus au bouton — sauf
  /// quand on part vers une autre page, qui gère le sien.
  void _deactivate({bool restoreFocus = true}) {
    if (!_active) return;
    _debounce?.cancel();
    _text.clear();
    _popover.hide();
    setState(() {
      _active = false;
      _typing = false;
      _query = '';
    });
    widget.onActiveChanged(false);
    if (restoreFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _buttonFocus.canRequestFocus) {
          _buttonFocus.requestFocus();
        }
      });
    }
  }

  // Un champ vide qu'on quitte se referme ; un champ avec une saisie reste
  // ouvert tant que ses résultats ont le focus.
  void _onFieldFocus() {
    if (!_fieldFocus.hasFocus && _text.text.trim().isEmpty && _active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_fieldFocus.hasFocus && _text.text.trim().isEmpty) {
          _deactivate(restoreFocus: false);
        }
      });
    }
  }

  void _changeQuery(String value) {
    _debounce?.cancel();
    final hasText = value.trim().isNotEmpty;
    setState(() => _typing = hasText);
    if (hasText) {
      _popover.show();
    } else {
      _popover.hide();
      setState(() => _query = '');
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() {
          _query = value.trim();
          _typing = false;
        });
      }
    });
  }

  void _open(void Function(BuildContext page) navigate) {
    _deactivate(restoreFocus: false);
    if (widget.pageContext.mounted) navigate(widget.pageContext);
  }

  KeyEventResult _onFieldKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _deactivate();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown &&
        _firstResultFocus.context != null) {
      _firstResultFocus.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // Pas d'AnimatedSize à durée nulle : Flutter le redessinerait pendant sa
  // propre mise en page. Sans mouvement (clavier, mouvement réduit), le
  // bouton change de taille d'un coup.
  Widget _animatedSize(bool motion, Widget child) => motion
      ? AnimatedSize(
          duration: AppDurations.popover,
          curve: AppMotion.easeOut,
          alignment: AlignmentDirectional.centerEnd,
          child: child)
      : child;

  @override
  Widget build(BuildContext context) {
    final motion = AppMotion.enabled(context);
    return AnchoredPopover(
      controller: _popover,
      manageFocus: false,
      gap: AppTopNavigation.searchPopoverGap,
      anchorKey: widget.anchorKey,
      unroll: true,
      preferredDirection: AxisDirection.down,
      alignEnd: true,
      constraints: BoxConstraints(
          minWidth: AppTopNavigation.searchPopoverWidth,
          maxWidth: AppTopNavigation.searchPopoverWidth,
          maxHeight: MediaQuery.sizeOf(context).height *
              AppTopNavigation.searchPopoverHeightFraction),
      // Échap ou un clic à côté des résultats referme tout le champ.
      onOpenChanged: (open) {
        if (!open && _text.text.trim().isNotEmpty) _deactivate();
      },
      popoverBuilder: (_, __) => _CatalogSearchResults(
        query: _query,
        typing: _typing,
        firstResultFocus: _firstResultFocus,
        onBackToField: _fieldFocus.requestFocus,
        onOpen: _open,
      ),
      child: _animatedSize(
        motion,
        _active
            ? Container(
                // Même hauteur que la loupe : la capsule ne bouge pas
                // verticalement et le voile s'ancre sous son bord.
                height: AppTopNavigation.searchControlHeight,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.search, size: AppNavigation.iconSize),
                  const SizedBox(width: AppSpacing.xs),
                  SizedBox(
                    width: AppTopNavigation.searchFieldWidth,
                    child: Focus(
                      onKeyEvent: _onFieldKey,
                      skipTraversal: true,
                      child: TextField(
                        controller: _text,
                        focusNode: _fieldFocus,
                        onChanged: _changeQuery,
                        cursorColor: AppColors.textPrimary,
                        style: Theme.of(context).textTheme.bodyMedium,
                        textInputAction: TextInputAction.search,
                        // Un clic ailleurs referme un champ resté vide.
                        onTapOutside: (_) {
                          if (_text.text.trim().isEmpty) {
                            _deactivate(restoreFocus: false);
                          }
                        },
                        // Champ nu, posé dans la capsule : ni fond ni cadre
                        // du thème des champs, qui collaient au texte.
                        decoration: InputDecoration(
                            isDense: true,
                            filled: false,
                            contentPadding: EdgeInsets.zero,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            hintText: 'Rechercher un film ou une série…',
                            hintStyle: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: AppColors.textSecondary)),
                      ),
                    ),
                  ),
                  IconButton(
                      tooltip: 'Fermer · Échap',
                      visualDensity: VisualDensity.compact,
                      iconSize: AppNavigation.iconSize,
                      onPressed: _deactivate,
                      icon: const Icon(Icons.close)),
                ]),
              )
            : Tooltip(
                message: 'Rechercher · Ctrl K',
                child: FocusRing(
                    focusNode: _buttonFocus,
                    onActivate: _activate,
                    borderRadius: AppTopNavigation.capsuleBorder,
                    child: const Padding(
                        padding: EdgeInsets.all(AppSpacing.sm),
                        child: Icon(Icons.search,
                            size: AppNavigation.iconSize,
                            semanticLabel: 'Rechercher'))),
              ),
      ),
    );
  }
}

class _CatalogSearchResults extends ConsumerWidget {
  const _CatalogSearchResults({
    required this.query,
    required this.typing,
    required this.firstResultFocus,
    required this.onBackToField,
    required this.onOpen,
  });
  final String query;
  final bool typing;
  final FocusNode firstResultFocus;
  final VoidCallback onBackToField;
  final void Function(void Function(BuildContext page) navigate) onOpen;

  Widget _message(Widget child) => SizedBox(
      height: AppTopNavigation.searchPopoverEmptyHeight,
      child: Center(child: child));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final search = (
      query: query,
      language: Localizations.localeOf(context).toLanguageTag()
    );
    if (typing || query.isEmpty) {
      return _message(const CircularProgressIndicator());
    }
    // Personnes et studios (Seerr) : à part, sans retarder les titres.
    final entities =
        ref.watch(entitySearchProvider(search)).valueOrNull ?? const [];
    return ref.watch(quickSearchProvider(search)).when(
          loading: () => _message(const CircularProgressIndicator()),
          error: (_, __) => _message(TextButton(
              onPressed: () => ref.invalidate(quickSearchProvider(search)),
              child: const Text('Recherche indisponible · Réessayer'))),
          data: (found) => _list(context, found, entities),
        );
  }

  Widget _list(BuildContext context, QuickSearchResults found,
      List<EntityResult> entities) {
    final library = found.library;
    final outside = found.outside;
    if (library.isEmpty && outside.isEmpty && entities.isEmpty) {
      return _message(const Text('Aucun résultat'));
    }
    var first = true;
    FocusNode? firstFocus() {
      if (!first) return null;
      first = false;
      return firstResultFocus;
    }

    // Flèche haut depuis le premier résultat : retour au champ.
    return Focus(
      skipTraversal: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.arrowUp &&
            firstResultFocus.hasFocus) {
          onBackToField();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(AppSpacing.xs),
        children: [
          if (library.isNotEmpty) ...[
            _header(context, 'Dans la bibliothèque', first: true),
            for (final item in library)
              _row(
                context,
                focusNode: firstFocus(),
                image: item.getPosters?.primary,
                title: item.title,
                subtitle: item.subText ?? '',
                onActivate: () => onOpen(item.navigateTo),
              ),
            if (library.length >= 24)
              TextButton(
                  onPressed: () => onOpen((page) => page.router
                      .push(LibrarySearchRoute(query: query, recursive: true))),
                  child: const Text('Voir tous les résultats')),
          ],
          if (entities.isNotEmpty) ...[
            _header(context, EntityStrings.searchSection,
                first: library.isEmpty),
            for (final entity in entities)
              _row(
                context,
                focusNode: firstFocus(),
                image: entity.image == null
                    ? null
                    : ImageData(
                        path: tmdbImage(entity.image!, size: 'w185'),
                        key: 'search:${entity.kind.name}:${entity.id}'),
                logo: entity.kind != UpcomingFollowKind.person,
                title: entity.name,
                subtitle: entity.detail,
                onActivate: () => onOpen((page) => page.router.push(EntityRoute(
                    kind: entity.kind.name, id: entity.id, name: entity.name))),
              ),
          ],
          if (outside.isNotEmpty) ...[
            _header(context, 'À demander',
                first: library.isEmpty && entities.isEmpty),
            for (final poster in outside)
              _row(
                context,
                focusNode: firstFocus(),
                image: poster.images.primary,
                title: poster.title,
                subtitle: [
                  poster.type == SeerrMediaType.tvshow ? 'Série' : 'Film',
                  if (poster.releaseYear case final year?) year,
                  if (poster.hasDisplayStatus)
                    poster.displayStatusLabel(context),
                ].join(' · '),
                onActivate: () => onOpen((page) => pushMediaRoute(
                    page,
                    SeerrDetailsRoute(
                      tag: MediaNavigationScope.tagOf(page),
                      mediaType: poster.type == SeerrMediaType.tvshow
                          ? 'tvshow'
                          : 'movie',
                      tmdbId: poster.tmdbId,
                      poster: poster,
                    ))),
              ),
          ],
        ],
      ),
    );
  }

  Widget _header(BuildContext context, String label, {required bool first}) =>
      Padding(
        padding: EdgeInsets.fromLTRB(
            AppSpacing.xs,
            first ? AppSpacing.xxs : AppSpacing.sm,
            AppSpacing.xs,
            AppSpacing.xxs),
        child: Text(label,
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: AppColors.textSecondary)),
      );

  Widget _row(
    BuildContext context, {
    required FocusNode? focusNode,
    required ImageData? image,
    required String title,
    required String subtitle,
    required VoidCallback onActivate,
    bool logo = false,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
        child: FocusRing(
          focusNode: focusNode,
          onActivate: onActivate,
          child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: Row(children: [
                SizedBox(
                    width: AppTopNavigation.resultPosterWidth,
                    height: AppTopNavigation.resultPosterWidth *
                        AppMedia.posterHeightRatio,
                    child: ClipRRect(
                        borderRadius: AppRadii.cardBorder,
                        // Un logo de studio, entier sur une plaque claire.
                        child: logo
                            ? ColoredBox(
                                color: AppColors.textPrimary,
                                child: Padding(
                                    padding:
                                        const EdgeInsets.all(AppSpacing.xxs),
                                    child: KinosImage(
                                        image: image, fit: BoxFit.contain)))
                            : KinosImage(image: image, fit: BoxFit.cover))),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall),
                    ])),
              ])),
        ),
      );
}
