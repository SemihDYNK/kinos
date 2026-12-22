import 'dart:math' as math;

import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/arr/arr_strings.dart';
import 'package:kinos/upcoming/upcoming_providers.dart';
import 'package:kinos/upcoming/upcoming_strings.dart';
import 'package:kinos/screens/shared/kinos_icon.dart';
import 'package:kinos/screens/shared/mark_light.dart';
import 'package:kinos/screens/shared/startup_aurora.dart';

import 'package:flutter/material.dart';
import 'package:kinos/arr/models/arr_service.dart';
import 'package:kinos/arr/providers/arr_providers.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/settings/client_settings_model.dart';
import 'package:kinos/models/view_model.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:kinos/providers/views_provider.dart';
import 'package:kinos/models/media_playback_model.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/dashboard/catalog_navigation_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/routes/auto_router.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';
import 'package:kinos/providers/theme/app_theme_provider.dart';
import 'package:kinos/widgets/shared/scroll_glass.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/navigation_scaffold/components/navigation_body.dart';

/// Cible d'échappement clavier depuis le contenu : GridFocusTraveler et
/// FocusRow y renvoient le focus quand on sort par la gauche (flèche
/// gauche depuis le bord d'une grille ou d'une rangée). Rattachée ici à
/// l'item actif de la barre — cf. [SideNavigationRail._railItems].
final navBarNode = FocusNode();

/// Le verre de la barre, pour les tests.
@visibleForTesting
const railGlassKey = ValueKey('rail-glass');

/// Repli forcé de la barre pendant la lecture, indépendant du réglage
/// persisté ([ClientSettingsModel.expandSideBar]).
///
/// Entièrement dérivé de [mediaPlaybackProvider] plutôt que basculé à la
/// main : redevient faux exactement quand l'état repasse à
/// [VideoPlayerState.disposed] (lecture réellement quittée), jamais avant —
/// donc jamais en `minimized` (lecture réduite, barre flottante) ni en
/// `fullScreen`. C'est ce qui garantit qu'elle ne réapparaît pas tant qu'on
/// n'a pas quitté la lecture. Couvre aussi le lecteur audio plein écran, qui
/// partage le même état : effet de bord accepté plutôt que dupliquer le
/// mécanisme pour un cas hors périmètre (cf. CLAUDE.md § Périmètre).
final sideBarForceCollapsedProvider = Provider<bool>((ref) {
  final state = ref.watch(mediaPlaybackProvider.select((value) => value.state));
  return state != VideoPlayerState.disposed;
});

class _RailDestination {
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool selected;
  final VoidCallback onTap;
  const _RailDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.onTap,
  });
}

const _veilSteps = 48;

/// Barre latérale de navigation.
///
/// Ce n'est pas une colonne séparée : le contenu est peint plein cadre en
/// dessous ([AdaptiveLayout] y reporte la largeur courante via
/// `sideBarWidth` réserve l'espace des commandes du contenu). Repliée, elle
/// n'a aucun fond ; le verre se pose à mesure qu'elle se déplie.
class SideNavigationRail extends ConsumerWidget {
  final Widget child;
  const SideNavigationRail({required this.child, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textDirection = Directionality.of(context);

    final persistedExpanded = ref
        .watch(clientSettingsProvider.select((value) => value.expandSideBar));
    final forceCollapsed = ref.watch(sideBarForceCollapsedProvider);
    final expanded = persistedExpanded && !forceCollapsed;

    final safePadding = MediaQuery.paddingOf(context);
    final directionalPadding = EdgeInsetsDirectional.fromSTEB(
      safePadding.left,
      safePadding.top,
      safePadding.right,
      safePadding.bottom,
    ).resolve(textDirection);
    final startInset = directionalPadding.left;

    final layout = AdaptiveLayout.of(context);

    final fullScreenChildRoute =
        fullScreenRoutes.contains(context.router.current.name);

    final seerrAvailable = ref.watch(userProvider
        .select((value) => value?.seerrCredentials?.isConfigured ?? false));
    // Les téléchargements n'apparaissent que si Radarr ou Sonarr est configuré
    // (comme « Demandes » pour Seerr) ; on les configure dans les réglages.
    final arrAvailable = ArrService.values.any((service) =>
        ref.watch(arrCredentialsProvider(service)).valueOrNull?.isConfigured ??
        false);
    final toggle = ref.watch(clientSettingsProvider.select((value) =>
        value.currentShortcuts[GlobalHotKeys.toggleSideBar]?.label ?? ''));

    final destinations = _railDestinations(
      context: context,
      ref: ref,
      seerrAvailable: seerrAvailable,
      arrAvailable: arrAvailable,
      upcomingAvailable: ref.watch(upcomingAvailableProvider),
      views: ref
          .watch(viewsProvider)
          .views
          .where((view) => {CollectionType.movies, CollectionType.tvshows}
              .contains(view.collectionType))
          .toList(),
    );
    // navBarNode doit toujours pouvoir reprendre le focus : rattaché à
    // l'item actif, ou au premier par défaut si aucun ne correspond à la
    // route courante (ex. réglages, panneau de contrôle hors "Gestion").
    // Aucun pendant un changement de serveur : les médiathèques arrivent.
    final selectedIndex = destinations.indexWhere((d) => d.selected);
    final navBarNodeIndex = selectedIndex < 0 ? 0 : selectedIndex;

    final sideLight =
        ref.watch(heroPaletteProvider.select((p) => p.edges?.side));
    final sideVeil = veilStrength(sideLight,
        ground: AppNavigation.sideInkGround,
        atInk: AppNavigation.sideVeilAtInk,
        max: AppNavigation.sideVeil);
    // La couleur du film, tant que son image est à l'écran.
    final onImage = !ref.watch(pageScrolledProvider) &&
        const {DashboardRoute.name, DetailsRoute.name, SeerrDetailsRoute.name}
            .contains(context.router.current.name);
    // Le K prend les couleurs du film, comme à la fin de l'intro.
    final brand = onImage
        ? ref.watch(heroPaletteProvider
            .select((p) => p.isFallback ? null : brandColors(p.tint, p.edges)))
        : null;
    final glow = onImage
        ? ref.watch(heroPaletteProvider.select((p) => p.light.withValues(
            alpha: glowShare(p.edges?.side, p.light,
                ground: AppNavigation.sideInkGround,
                ceiling: AppNavigation.sideGlowCeiling))))
        : AppColors.textPrimary;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: expanded ? 1 : 0),
      duration: !AppMotion.enabled(context)
          ? Duration.zero
          : expanded
              ? AppDurations.navigationExpand
              : AppDurations.navigationCollapse,
      curve: AppMotion.navigationReveal,
      child: child,
      builder: (context, progress, content) {
        final animatedWidth = AppNavigation.collapsedWidth +
            (AppNavigation.expandedWidth - AppNavigation.collapsedWidth) *
                progress +
            startInset +
            AppNavigation.inset * 2;
        return Stack(
          children: [
            AdaptiveLayout(
              data: layout.copyWith(sideBarWidth: animatedWidth),
              child: content!,
            ),
            // Repliée, la barre n'a pas de fond : ce voile la garde lisible.
            PositionedDirectional(
              top: 0,
              bottom: 0,
              start: 0,
              width: AppNavigation.sideVeilExtent + startInset,
              child: Opacity(
                opacity:
                    fullScreenChildRoute ? 0 : (1 - progress).clamp(0.0, 1.0),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: ref.watch(topVeilProvider)),
                  duration: AppMotion.enabled(context)
                      ? AppDurations.scrollGlass
                      : Duration.zero,
                  builder: (_, topVeil, child) => ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (rect) => LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                for (var i = 0; i <= _veilSteps; i++)
                                  Colors.white.withValues(
                                      alpha: sideVeilShare(
                                          rect.height * i / _veilSteps,
                                          rect.height,
                                          top: topVeil,
                                          side: sideVeil)),
                              ]).createShader(rect),
                      child: child),
                  child: NavigationVeil(
                      from: AlignmentDirectional.centerStart,
                      curve: AppMotion.sideVeil,
                      strength: sideVeil),
                ),
              ),
            ),
            Positioned.fill(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: AnimatedOpacity(
                  duration: !AppMotion.enabled(context)
                      ? Duration.zero
                      : AppDurations.pageTransition,
                  opacity: fullScreenChildRoute ? 0 : 1,
                  child: IgnorePointer(
                    ignoring: fullScreenChildRoute,
                    child: FocusTraversalGroup(
                      policy: _RailTraversalPolicy(),
                      child: SizedBox(
                        width: animatedWidth,
                        child: Padding(
                          padding: EdgeInsetsDirectional.only(
                            start: startInset + AppNavigation.inset,
                            end: AppNavigation.inset,
                            top: directionalPadding.top + AppNavigation.inset,
                            bottom:
                                directionalPadding.bottom + AppNavigation.inset,
                          ),
                          // Le K dans le coin, à la hauteur de la barre du
                          // haut ; les pages au milieu du bord.
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.xs,
                                    vertical: AppSpacing.xs),
                                // Le K règle la largeur de la
                                // barre : l'accueil a son
                                // propre bouton.
                                child: RailHint(
                                    message: [
                                      expanded
                                          ? 'Replier la barre'
                                          : 'Déplier la barre',
                                      if (toggle.isNotEmpty) toggle
                                    ].join(' · '),
                                    child: FocusRing(
                                      borderRadius: AppNavigation.railPill,
                                      hoverOutline: false,
                                      onActivate: () => ref
                                          .read(clientSettingsProvider.notifier)
                                          .toggleSideBar(),
                                      child: _HoverVeil(
                                          child: SizedBox(
                                        height: AppNavigation.railRowHeight,
                                        child: Center(
                                            child: _BrandSwap(
                                                progress: progress,
                                                colors: brand)),
                                      )),
                                    )),
                              ),
                              Expanded(
                                child: CustomSingleChildLayout(
                                  delegate: _WindowCentered(
                                      AppNavigation.railRowHeight +
                                          AppSpacing.xs * 2 +
                                          FocusRing.boxInset(context)),
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Positioned.fill(
                                          child: BareGlass(
                                              key: railGlassKey,
                                              amount: progress,
                                              borderRadius:
                                                  AppNavigation.border,
                                              child: const SizedBox.expand())),
                                      Material(
                                        type: MaterialType.transparency,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: AppSpacing.xs),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Flexible(
                                                  child: GlowRoom(
                                                      child:
                                                          SingleChildScrollView(
                                                              clipBehavior:
                                                                  Clip.none,
                                                              child: Column(
                                                                mainAxisSize:
                                                                    MainAxisSize
                                                                        .min,
                                                                crossAxisAlignment:
                                                                    CrossAxisAlignment
                                                                        .stretch,
                                                                children: [
                                                                  for (var i =
                                                                          0;
                                                                      i <
                                                                          destinations
                                                                              .length;
                                                                      i++)
                                                                    Padding(
                                                                      padding: const EdgeInsets
                                                                          .symmetric(
                                                                          horizontal: AppSpacing
                                                                              .xs,
                                                                          vertical:
                                                                              2),
                                                                      child:
                                                                          RailHint(
                                                                        message:
                                                                            destinations[i].label,
                                                                        child:
                                                                            Semantics(
                                                                          label:
                                                                              destinations[i].label,
                                                                          selected:
                                                                              destinations[i].selected,
                                                                          button:
                                                                              true,
                                                                          child:
                                                                              FocusRing(
                                                                            borderRadius:
                                                                                AppNavigation.selection,
                                                                            hoverOutline:
                                                                                false,
                                                                            focusNode: i == navBarNodeIndex
                                                                                ? navBarNode
                                                                                : null,
                                                                            onActivate:
                                                                                destinations[i].onTap,
                                                                            child:
                                                                                _RailRow(
                                                                              icon: destinations[i].selected ? destinations[i].selectedIcon : destinations[i].icon,
                                                                              label: destinations[i].label,
                                                                              selected: destinations[i].selected,
                                                                              expansion: progress,
                                                                              glow: glow,
                                                                            ),
                                                                          ),
                                                                        ),
                                                                      ),
                                                                    ),
                                                                ],
                                                              )))),
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal:
                                                            AppSpacing.xs,
                                                        vertical: 2),
                                                child: RailHint(
                                                  message: context
                                                      .localized.settings,
                                                  child: FocusRing(
                                                    borderRadius:
                                                        AppNavigation.railPill,
                                                    hoverOutline: false,
                                                    onActivate: () =>
                                                        _openSettings(context),
                                                    child: _RailRow(
                                                      icon: AppIcons.settings,
                                                      label: context
                                                          .localized.settings,
                                                      selected: context
                                                          .router.current.name
                                                          .contains('Settings'),
                                                      expansion: progress,
                                                      glow: glow,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _openSettings(BuildContext context) {
    if (AdaptiveLayout.layoutModeOf(context) == LayoutMode.single) {
      context.router.push(const SettingsRoute());
    } else {
      context.router.push(const AppearanceSettingsRoute());
    }
  }

  /// L'accueil entier, quel que soit l'onglet choisi en haut.
  void _openHome(BuildContext context, WidgetRef ref) {
    ref.read(catalogScopeProvider.notifier).state = allCatalog;
    context.router.navigate(const DashboardRoute());
  }

  /// Seulement des pages : l'accueil, les bibliothèques du serveur, puis ce
  /// qui les entoure.
  List<_RailDestination> _railDestinations({
    required BuildContext context,
    required WidgetRef ref,
    required bool seerrAvailable,
    required bool arrAvailable,
    required bool upcomingAvailable,
    required List<ViewModel> views,
  }) {
    final currentRouteName = context.router.current.name;
    final args = context.router.current.args;
    return [
      _RailDestination(
        label: 'Accueil',
        icon: AppIcons.home,
        selectedIcon: AppIcons.homeSelected,
        selected: currentRouteName == DashboardRoute.name,
        onTap: () => _openHome(context, ref),
      ),
      for (final view in views)
        _RailDestination(
          label: view.name,
          icon: view.collectionType == CollectionType.movies
              ? AppIcons.films
              : AppIcons.series,
          selectedIcon: view.collectionType == CollectionType.movies
              ? AppIcons.filmsSelected
              : AppIcons.seriesSelected,
          selected: currentRouteName == LibrarySearchRoute.name &&
              args is LibrarySearchRouteArgs &&
              (args.parentId?.contains(view.id) ?? false),
          onTap: () => view.navigateToView(context),
        ),
      if (seerrAvailable)
        _RailDestination(
          label: 'Demandes',
          icon: AppIcons.requests,
          selectedIcon: AppIcons.requestsSelected,
          selected: currentRouteName == SeerrRoute.name,
          onTap: () => context.router.navigate(const SeerrRoute()),
        ),
      if (upcomingAvailable)
        _RailDestination(
          label: UpcomingStrings.title,
          icon: AppIcons.upcoming,
          selectedIcon: AppIcons.upcomingSelected,
          selected: currentRouteName == UpcomingRoute.name,
          onTap: () => context.router.navigate(const UpcomingRoute()),
        ),
      _RailDestination(
        label: 'Statistiques',
        icon: AppIcons.statistics,
        selectedIcon: AppIcons.statisticsSelected,
        selected: currentRouteName == StatsRoute.name ||
            currentRouteName == CollectionRoute.name,
        onTap: () => context.router.navigate(const StatsRoute()),
      ),
      if (arrAvailable)
        _RailDestination(
          label: arrTitle,
          icon: AppIcons.downloads,
          selectedIcon: AppIcons.downloadsSelected,
          selected: currentRouteName.startsWith('Arr'),
          onTap: () => context.router.push(const ArrHomeRoute()),
        ),
    ];
  }
}

/// Centre les pages sur la hauteur de la fenêtre, pas sur ce que le K laisse,
/// tant qu'elles ne le touchent pas.
class _WindowCentered extends SingleChildLayoutDelegate {
  const _WindowCentered(this.brand);

  /// La hauteur prise par le K.
  final double brand;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.copyWith(minHeight: 0);

  @override
  Offset getPositionForChild(Size size, Size child) =>
      Offset(0, math.max(0, (size.height - brand - child.height) / 2));

  @override
  bool shouldRelayout(_WindowCentered old) => old.brand != brand;
}

/// Le même libellé est disponible à la souris, au clavier et au lecteur d'écran.
class RailHint extends StatefulWidget {
  const RailHint({required this.message, required this.child, super.key});
  final String message;
  final Widget child;

  @override
  State<RailHint> createState() => _RailHintState();
}

class _RailHintState extends State<RailHint> {
  final _tooltip = GlobalKey<TooltipState>();
  final _focus = FocusNode(canRequestFocus: false);

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: _focus,
        onFocusChange: (focused) {
          if (focused) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _focus.hasFocus) {
                _tooltip.currentState?.ensureTooltipVisible();
              }
            });
          } else {
            Tooltip.dismissAllToolTips();
          }
        },
        child: Tooltip(
            key: _tooltip, message: widget.message, child: widget.child),
      );
}

/// Icône (+ libellé en mode déplié) d'un item de la barre. L'indicateur
/// d'item actif ([NavGlow] et icône `textPrimary`) reste le même dans les deux
/// états.
class _RailRow extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final double expansion;
  final Color glow;
  const _RailRow(
      {required this.icon,
      required this.glow,
      required this.label,
      required this.selected,
      required this.expansion});

  @override
  State<_RailRow> createState() => _RailRowState();
}

class _RailRowState extends State<_RailRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final icon = widget.icon;
    final label = widget.label;
    final expansion = widget.expansion;
    final foreground =
        // Sans fond, l'icône se pose sur l'image : jamais le gris des textes
        // secondaires, qui suppose un fond plat.
        selected || _hovered
            ? AppColors.textPrimary
            : AppColors.textPrimary.withValues(alpha: .88);
    final duration = AppMotion.enabled(context)
        ? AppDurations.navigationSelection
        : Duration.zero;
    return MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              minHeight:
                  AppNavigation.railRowHeight * context.tokens.density.scale),
          // L'élément actif : la même nappe de lumière que l'onglet actif de la
          // barre du haut ; plus faible au survol.
          child: Stack(
              clipBehavior: Clip.none,
              alignment: AlignmentDirectional.centerStart,
              children: [
                Positioned.fill(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(
                        end: selected
                            ? 1
                            : _hovered
                                ? AppNavigation.glowHover
                                : 0),
                    duration: duration,
                    curve: AppMotion.navigationReveal,
                    builder: (_, amount, __) => amount <= 0
                        ? const SizedBox.shrink()
                        : NavGlow(color: widget.glow, amount: amount),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  child: Row(children: [
                    SizedBox(
                        width: AppNavigation.collapsedWidth -
                            AppSpacing.xs * 4 -
                            FocusRing.boxInset(context),
                        child: Center(
                            child: Icon(icon,
                                color: foreground,
                                size: AppNavigation.iconSize))),
                    _RailLabel(
                        label: label, expansion: expansion, color: foreground),
                  ]),
                ),
              ]),
        ));
  }
}

class _RailLabel extends StatelessWidget {
  const _RailLabel(
      {required this.label, required this.expansion, required this.color});
  final String label;
  final double expansion;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final reveal =
        AppMotion.navigationLabels.transform(expansion.clamp(0.0, 1.0));
    final style =
        Theme.of(context).textTheme.bodyMedium?.copyWith(color: color);
    return Expanded(
        child: expansion == 0
            ? const SizedBox.shrink()
            : ClipRect(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  heightFactor: expansion,
                  child: OverflowBox(
                    alignment: AlignmentDirectional.centerStart,
                    fit: OverflowBoxFit.deferToChild,
                    minWidth: AppNavigation.expandedWidth -
                        AppNavigation.collapsedWidth,
                    maxWidth: AppNavigation.expandedWidth -
                        AppNavigation.collapsedWidth,
                    child: Opacity(
                        opacity: reveal,
                        child: Transform.translate(
                          offset: Offset(
                              (Directionality.of(context) == TextDirection.rtl
                                      ? -1
                                      : 1) *
                                  AppSpacing.xs *
                                  (1 - reveal),
                              0),
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(
                                start: AppSpacing.sm),
                            // Un mot seul se resserre plutôt que de se
                            // couper, en gros texte.
                            child: label.contains(' ')
                                ? Text(label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: style)
                                : FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Text(label, style: style)),
                          ),
                        )),
                  ),
                ),
              ));
  }
}

/// Le survol d'un élément de la barre : un voile léger de la forme des
/// pastilles, à la place du contour (gardé pour le focus clavier).
class _HoverVeil extends StatefulWidget {
  const _HoverVeil({required this.child});
  final Widget child;

  @override
  State<_HoverVeil> createState() => _HoverVeilState();
}

class _HoverVeilState extends State<_HoverVeil> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Stack(children: [
          Positioned.fill(
            child: AnimatedOpacity(
              opacity: _hovered ? 1 : 0,
              duration: AppMotion.enabled(context)
                  ? AppDurations.navigationSelection
                  : Duration.zero,
              child: const DecoratedBox(
                  decoration: BoxDecoration(
                      color: AppMaterial.hoverFill,
                      borderRadius: AppNavigation.railPill)),
            ),
          ),
          widget.child,
        ]),
      );
}

/// Parcours haut/bas au clavier au sein de la barre, et sortie vers le
/// contenu (flèche vers le sens de lecture) — cf. [GridFocusTravelerPolicy]
/// côté contenu pour le trajet inverse (flèche gauche depuis le bord d'une
/// grille, qui renvoie sur [navBarNode]).
class _RailTraversalPolicy extends ReadingOrderTraversalPolicy {
  _RailTraversalPolicy();

  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) {
    final isRtl = Directionality.of(currentNode.context!) == TextDirection.rtl;
    final toMainDirection =
        isRtl ? TraversalDirection.left : TraversalDirection.right;
    final awayFromMainDirection =
        isRtl ? TraversalDirection.right : TraversalDirection.left;

    if (direction == awayFromMainDirection) {
      return false;
    }
    if (direction == toMainDirection) {
      if (lastMainFocus != null && _isLaidOut(lastMainFocus!)) {
        lastMainFocus!.requestFocus();
        return true;
      } else {
        return super.inDirection(currentNode, direction);
      }
    }
    if (direction == TraversalDirection.up ||
        direction == TraversalDirection.down) {
      final scope = currentNode.enclosingScope;
      if (scope == null) {
        return false;
      }

      final candidates = scope.traversalDescendants
          .where((n) =>
              n.canRequestFocus &&
              FocusTraversalGroup.maybeOfNode(n) == this &&
              _isLaidOut(n))
          .toList();

      if (candidates.isEmpty) return false;

      final sorted = sortDescendants(candidates, currentNode).toList();

      var index = sorted.indexOf(currentNode);
      if (index == -1) {
        index = direction == TraversalDirection.down ? -1 : sorted.length;
      }

      final nextIndex =
          direction == TraversalDirection.down ? index + 1 : index - 1;

      if (nextIndex < 0 || nextIndex >= sorted.length) {
        return true;
      }

      requestFocusCallback(sorted[nextIndex]);
      return true;
    }
    return super.inDirection(currentNode, direction);
  }
}

bool _isLaidOut(FocusNode node) {
  final ro = node.context?.findRenderObject();
  return ro is RenderBox && ro.hasSize;
}

/// [light] : la lumière derrière le logo, son opacité réduite sur une image
/// claire.
typedef BrandColors = ({Color top, Color bottom, Color light});

/// Les couleurs du logo sur l'image d'un film : le dégradé des lettres de
/// l'intro, éclairci autant qu'il faut pour rester lisible sur l'image.
BrandColors brandColors(Color tint, EdgeLight? edges) {
  // Le gris derrière le logo : l'image sous son voile, au plus clair des deux
  // bords ; le pire cas si on ne le connaît pas.
  final worst = AppNavigation.brandGround.r;
  final seen = edges == null
      ? worst
      : (math.max(edges.top, edges.side) *
              (1 - AppHeroLayout.imageUniformScrimOpacity))
          .clamp(AppColors.background.r, worst);
  final ground = Color.from(alpha: 1, red: seen, green: seen, blue: seen);
  Color readable(Color color) {
    for (var mix = 0.0; mix < 1; mix += .05) {
      final shown = Color.lerp(color, AppColors.textPrimary, mix)!;
      if (contrastRatio(shown, ground) >= AppNavigation.brandContrast) {
        return shown;
      }
    }
    return AppColors.textPrimary;
  }

  final letters = StartupAurora.letterColorsFor(tint);
  final light = readable(letters.last);
  return (
    top: readable(letters.first),
    bottom: light,
    light: light.withValues(
        alpha: glowShare(
            edges == null ? null : math.max(edges.top, edges.side), light,
            ground: AppNavigation.sideInkGround,
            ceiling: AppNavigation.sideGlowCeiling)),
  );
}

/// Le logo suit la même progression que la barre : l'icône s'efface pendant
/// que le mot apparaît au même endroit, sans disparition intermédiaire.
class _BrandSwap extends StatelessWidget {
  const _BrandSwap({required this.progress, required this.colors});
  final double progress;

  /// Le haut et le bas du dégradé ; null : le logo est blanc.
  final BrandColors? colors;

  @override
  Widget build(BuildContext context) {
    final p = progress.clamp(0.0, 1.0);
    final wordmark = Curves.easeIn.transform(p);
    final icon = 1 - Curves.easeOut.transform(p);
    final duration =
        AppMotion.enabled(context) ? AppDurations.heroSlide : Duration.zero;
    Widget inked(Widget logo) => TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: colors?.top ?? AppColors.textPrimary),
          duration: duration,
          curve: AppMotion.easeOut,
          builder: (context, top, child) => TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: colors?.bottom ?? AppColors.textPrimary),
            duration: duration,
            curve: AppMotion.easeOut,
            builder: (context, bottom, child) => ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (bounds) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [top!, bottom!],
              ).createShader(bounds),
              child: child,
            ),
            child: child,
          ),
          child: logo,
        );
    final logo = ClipRect(
      child: inked(Stack(alignment: Alignment.center, children: [
        if (icon > 0)
          Opacity(
              opacity: icon, child: const KinosIcon(size: AppBrand.markSize)),
        if (wordmark > 0)
          OverflowBox(
              maxWidth: AppBrand.wordmarkWidth,
              child: Opacity(opacity: wordmark, child: const KinosWordmark())),
      ])),
    );
    Widget light(Size size, double shown, {required bool word}) => OverflowBox(
          maxWidth: size.width,
          child: Opacity(
            opacity: shown,
            child: RepaintBoundary(
              child: TweenAnimationBuilder<Color?>(
                tween: ColorTween(
                    end: colors?.light ??
                        AppColors.textPrimary.withValues(alpha: 0)),
                duration: duration,
                curve: AppMotion.easeOut,
                builder: (_, color, __) => CustomPaint(
                    size: size, painter: MarkLight(color: color!, word: word)),
              ),
            ),
          ),
        );
    return Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (icon > 0)
            light(const Size.square(AppBrand.markSize), icon, word: false),
          if (wordmark > 0)
            light(
                const Size(AppBrand.wordmarkWidth,
                    AppBrand.wordmarkWidth / AppBrand.wordmarkAspectRatio),
                wordmark,
                word: true),
          logo,
        ]);
  }
}
