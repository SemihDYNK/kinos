import 'package:kinos/screens/shared/media_navigation.dart';
import 'package:kinos/widgets/shared/animated_media_icon.dart';
import 'package:kinos/theme/app_icons.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sliver_tools/sliver_tools.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/providers/server_capabilities_provider.dart';
import 'package:kinos/providers/theme/app_theme_provider.dart';
import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/providers/window_title_provider.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/router_extension.dart';
import 'package:kinos/util/sliver_list_padding.dart';
import 'package:kinos/screens/dashboard/home_hero_backdrop.dart';
import 'package:kinos/screens/shared/media_hero_title.dart';
import 'package:kinos/widgets/shared/item_actions.dart';
import 'package:kinos/widgets/shared/modal_bottom_sheet.dart';
import 'package:kinos/widgets/shared/pull_to_refresh.dart';
import 'package:kinos/widgets/shared/scroll_pinned_back_button.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';
import 'package:kinos/widgets/shared/appear_in.dart';
import 'package:kinos/widgets/shared/glass_button.dart';
import 'package:kinos/widgets/shared/baked_ground.dart';
import 'package:kinos/widgets/shared/mesh_spots.dart';
import 'package:kinos/widgets/shared/page_motion.dart';
import 'package:kinos/theme/light_mode.dart';

/// Écran de détail film/série (et fiche Seerr, cf. `SeerrDetailsScreen`) —
/// même langage visuel que le tableau de bord : bandeau plein cadre teinté
/// par [PaletteService], contenu du reste de l'écran sur
/// [AppColors.background] pur.
///
/// Volontairement séparé de `DetailScaffold` (l'ancien écran générique,
/// encore utilisé par les écrans musique/Live TV/livres/photos, hors
/// périmètre — cf. CLAUDE.md § Périmètre) : cette réécriture ne devait
/// affecter que films, séries et Seerr, pas ces écrans-là.
class MediaDetailScaffold extends ConsumerStatefulWidget {
  /// Item côté données — sert uniquement à dériver la teinte du bandeau
  /// (identité du cache palette) ; tout le contenu affiché passe par les
  /// autres paramètres, explicites.
  final ItemBaseModel? item;

  /// Identité de repli pour le cache de teinte quand il n'y a pas
  /// d'[ItemBaseModel] Jellyfin (ex. fiche Seerr d'un titre pas encore
  /// présent dans la bibliothèque) — sans elle, [item] étant `null`, le
  /// bandeau resterait sur la couleur de repli plutôt que la teinte de
  /// l'image. Ignorée si [item] est fourni.
  final String? paletteId;
  final String label;
  final String? windowTitle;
  final ImagesData? backDrops;
  final Future<void> Function()? onRefresh;

  final String title;
  final String? originalTitle;
  final bool useTitleLogo;

  /// Lien contextuel sous le titre — ex. la série parente d'un épisode.
  /// Absent (défaut) pour un film ou une série, qui n'en ont pas.
  final ({String label, VoidCallback onTap})? parentLink;

  /// Optional movie-specific reading block directly below hero actions.
  final Widget? heroContent;

  /// Un bloc juste sous le bandeau, devant la teinte : il ne grandit pas
  /// l'image (le bandeau garde sa hauteur). Il se peint là où le bas du
  /// bandeau le mettrait s'il en faisait partie, sous le contenu du héros.
  final Widget Function(EdgeInsets padding)? afterHero;
  final bool cinematic;
  final bool seriesLayout;
  final String metaLine;
  final VoidCallback? onPlay;

  /// Icône du bouton principal — celle d'une lecture par défaut ; une
  /// fiche Seerr (bouton "Demander", pas de lecture) passe autre chose.
  final IconData playIcon;

  /// Libellé du bouton principal — "Lire" (`context.localized.playLabel`)
  /// si absent. Un épisode identifié (série, épisode ouvert directement)
  /// passe un libellé contextuel : "Lire S1 E1" / "Reprendre S1 E3" (cf.
  /// `ItemBaseModel.playButtonLabel`).
  final String? playLabel;

  final bool isFavourite;
  final VoidCallback? onToggleFavourite;
  final bool isPlayed;
  final VoidCallback? onTogglePlayed;

  /// Le menu de « Vu » (quand l'a-t-on vu, modifier la date, non vu) ; à la
  /// place de [onTogglePlayed] quand il est donné.
  final Widget Function(BuildContext context, VoidCallback close)? watchedMenu;

  /// La note Kinos, après « Vu » dans la rangée des actions.
  final Widget? rating;

  /// « Suivre », après la note : une série qui n'est pas terminée.
  final Widget? follow;

  /// Au bout de la ligne des boutons : les pistes d'une série.
  final Widget? tracks;

  /// Menu "..." — null si rien à proposer (masque le bouton).
  final List<ItemAction>? Function(BuildContext context)? actions;

  /// Slivers du corps, sous le bandeau — chacun gère son propre espacement
  /// (même convention que `dashboard_screen.dart`), peut inclure
  /// [SingleRowSection] directement.
  final List<Widget> Function(BuildContext context, EdgeInsets padding) content;

  const MediaDetailScaffold({
    required this.label,
    this.windowTitle,
    this.item,
    this.paletteId,
    this.backDrops,
    this.onRefresh,
    required this.title,
    this.originalTitle,
    this.useTitleLogo = true,
    this.parentLink,
    required this.metaLine,
    this.heroContent,
    this.afterHero,
    this.cinematic = false,
    this.seriesLayout = false,
    this.onPlay,
    this.playIcon = AppIcons.play,
    this.playLabel,
    this.isFavourite = false,
    this.onToggleFavourite,
    this.isPlayed = false,
    this.onTogglePlayed,
    this.watchedMenu,
    this.rating,
    this.follow,
    this.tracks,
    this.actions,
    required this.content,
    super.key,
  });

  @override
  ConsumerState<MediaDetailScaffold> createState() =>
      _MediaDetailScaffoldState();
}

class _MediaDetailScaffoldState extends ConsumerState<MediaDetailScaffold> {
  ImageData? _lastPaletteImage;
  StateController<HeroPalette>? _palette;

  /// Les couleurs de l'image, à leur place, pour le fond maillé (cf.
  /// [pageMeshZones]).
  List<MeshZone> _zones = const [];
  late final HeroPalette _previousPalette;
  WindowTitleNotifier? _windowTitleNotifier;

  /// Le bandeau, mesuré après chaque image : la teinte reste pleine sur sa
  /// hauteur (et la marge dessous), le fond descend vers le sombre ensuite.
  final _headerKey = GlobalKey();
  double? _headerExtent;

  /// La hauteur du bandeau seul.
  double? _headerHeight;

  void _measureHeader() {
    if (!mounted) return;
    final box = _headerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    _headerHeight = box.size.height;
    // L'image d'une série descend plus bas que son bandeau : la teinte
    // reste pleine jusqu'à son pied, où elle se fond.
    final extent = math.max(box.size.height, _imageReach(context)) +
        (widget.cinematic
            ? (widget.seriesLayout
                ? AppDetailLayout.seriesTintTailHeight
                : AppDetailLayout.tintTailHeight)
            : 0);
    if (_headerExtent == null || (extent - _headerExtent!).abs() > 1) {
      setState(() => _headerExtent = extent);
    }
  }

  /// Jusqu'où descend l'image d'une série, depuis le haut de la fiche :
  /// aussi bas que celle d'un film. Son bandeau, plus court, laisse les
  /// saisons et les épisodes visibles à l'ouverture, posés sur le bas de
  /// l'image en fondu. Zéro ailleurs : l'image s'arrête avec le bandeau.
  double _imageReach(BuildContext context) => widget.seriesLayout
      ? MediaQuery.sizeOf(context).height *
          AppDetailLayout.movieViewportFraction
      : 0;

  Widget _backdrop(BuildContext context, ImageData? image) => MediaArtwork(
      child: HomeHeroBackdrop(
          image: image,
          fallback: switch (MediaNavigationScope.tagOf(context)) {
            MediaNavigationOrigin origin => origin.image,
            _ => null,
          },
          cinematic: widget.cinematic,
          early: widget.seriesLayout));

  void _pushTitle() {
    final isCurrent = ModalRoute.of(context)?.isCurrent ?? false;
    if (!isCurrent) return;
    final newTitle = widget.windowTitle ?? widget.label;
    if (newTitle.isNotEmpty) {
      ref.read(windowTitleProvider.notifier).updateTitle(this, newTitle);
    }
  }

  @override
  void initState() {
    super.initState();
    _palette = ref.read(heroPaletteProvider.notifier);
    _previousPalette = _palette!.state;
    _updateHeroPalette();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _windowTitleNotifier = ref.read(windowTitleProvider.notifier);
    _pushTitle();
  }

  @override
  void dispose() {
    _windowTitleNotifier?.removeTitle(this);
    // Un retour restaure aussi la teinte de la page conservée sous cette fiche.
    final palette = _palette;
    if (palette != null) {
      final previous = palette.mounted ? palette.state : null;
      scheduleMicrotask(() {
        if (palette.mounted && identical(palette.state, previous)) {
          palette.state = _previousPalette;
        }
      });
    }
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MediaDetailScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    _pushTitle();
    _updateHeroPalette();
  }

  /// Source d'image pour le bandeau — préfère un Backdrop (généralement
  /// large, pensé pour ce format) à un Thumb, lui-même préféré à la
  /// jaquette Primary (portrait, dernier recours).
  ImageData? _bannerImage() => widget.backDrops?.backDrop?.isNotEmpty == true
      ? widget.backDrops!.backDrop!.first
      : widget.backDrops?.thumb ?? widget.backDrops?.primary;

  /// Teinte extraite de la même image que celle affichée dans le bandeau
  /// (le backdrop, pas la jaquette) — cohérent avec le tableau de bord.
  Future<void> _updateHeroPalette() async {
    final image = _bannerImage();
    final itemId = widget.item?.id ?? widget.paletteId;
    if (image == null ||
        itemId == null ||
        identical(image, _lastPaletteImage)) {
      return;
    }
    _lastPaletteImage = image;

    final palette = await ref.read(paletteServiceProvider).forItem(
          itemId: itemId,
          image: image.imageProvider,
          vivid: ref.read(detailTintVividProvider),
        );

    if (!mounted || !identical(_lastPaletteImage, image)) return;
    _palette?.state = palette;
    if (palette.isFallback) {
      setState(() => _zones = const []);
      return;
    }
    final zones = await ref.read(paletteServiceProvider).zonesFor(
          itemId: itemId,
          image: image.imageProvider,
          vivid: ref.read(detailTintVividProvider),
          page: true,
        );
    if (!mounted || !identical(_lastPaletteImage, image)) return;
    setState(() => _zones = zones);
  }

  void _showActions(BuildContext context) {
    final actions = widget.actions?.call(context) ?? const [];
    showBottomSheetPill(
      context: context,
      content: (context, scrollController) => ListView(
        controller: scrollController,
        shrinkWrap: true,
        children: actions.listTileItems(context, useIcons: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _palette ??= ref.read(heroPaletteProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureHeader());
    final sidebar = AdaptiveLayout.of(context).sideBarWidth;
    final padding = AdaptiveLayout.adaptivePadding(context,
        horizontalPadding: AppSpacing.screenPadding);
    final image = _bannerImage();
    return PullToRefresh(
      onRefresh: widget.onRefresh,
      refreshOnStart: true,
      // Toute la fiche prend l'ambiance de l'image : fond assombri de la
      // teinte, boutons de verre teintés, bouton Lire de sa teinte claire.
      child: (context) => GlassTint(
          child: Theme(
              // Les textes secondaires de la fiche prennent sa teinte.
              data: _tintedText(
                  Theme.of(context), context.tokens.heroTextSecondary),
              child: Scaffold(
                backgroundColor: context.tokens.heroDeep,
                // Le bouton retour glisse dans le coin de la fenêtre dès que la
                // fiche défile, comme sur la page d'un genre : il ne recouvre plus
                // le contenu qui passe dessous.
                body: ScrollPinnedBackButton(
                  restLeft: sidebar + AppSpacing.sm,
                  restTop: MediaQuery.paddingOf(context).top + AppSpacing.sm,
                  frostedAtRest: true,
                  onBack: () => context.router.popBack(),
                  child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        // Un seul fond, peint d'un bloc sous toute la fiche
                        // (deux fonds raccordés laissaient des jointures) :
                        // la teinte pleine sous le bandeau, où le bas de
                        // l'image se fond exactement, puis une descente en
                        // courbe vers le fond assombri.
                        SliverStack(children: [
                          SliverPositioned.fill(
                              child: RepaintBoundary(
                                  child: _MeshBackground(
                                      zones: _zones,
                                      hold: _headerExtent ??
                                          MediaQuery.sizeOf(context).height))),
                          // Sous le bandeau et la suite, pour que les saisons
                          // et les épisodes passent devant.
                          if (widget.seriesLayout)
                            SliverPositioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                height: math.max(
                                    _headerHeight ?? 0, _imageReach(context)),
                                child: _backdrop(context, image)),
                          SliverMainAxisGroup(slivers: [
                            SliverToBoxAdapter(child:
                                LayoutBuilder(builder: (context, constraints) {
                              final available = constraints.maxWidth - sidebar;
                              return ConstrainedBox(
                                  key: _headerKey,
                                  constraints: BoxConstraints(
                                      minHeight: (MediaQuery.sizeOf(context)
                                                  .height *
                                              (widget.seriesLayout
                                                  ? AppDetailLayout
                                                      .seriesViewportFraction
                                                  : widget.cinematic
                                                      ? AppDetailLayout
                                                          .movieViewportFraction
                                                      : AppDetailLayout
                                                          .viewportHeightFraction))
                                          .clamp(
                                              widget.seriesLayout
                                                  ? AppDetailLayout
                                                          .seriesMinHeight *
                                                      context
                                                          .tokens.density.scale
                                                  : widget.cinematic
                                                      ? AppDetailLayout
                                                              .movieMinHeight *
                                                          context.tokens.density
                                                              .scale
                                                      : AppDetailLayout
                                                          .minHeightFor(context
                                                              .tokens.density),
                                              double.infinity)),
                                  child: Stack(
                                      alignment: Alignment.bottomLeft,
                                      children: [
                                        // L'image d'une série est dans le
                                        // fond de la fiche, plus bas.
                                        if (!widget.seriesLayout)
                                          Positioned.fill(
                                              child: _backdrop(context, image)),
                                        Padding(
                                            padding:
                                                EdgeInsetsDirectional.fromSTEB(
                                                    sidebar +
                                                        AppSpacing
                                                            .screenPadding,
                                                    widget.seriesLayout
                                                        ? AppDetailLayout
                                                            .seriesTopPadding
                                                        : AppDetailLayout
                                                            .topPadding,
                                                    AppSpacing.screenPadding,
                                                    widget.seriesLayout
                                                        ? AppDetailLayout
                                                            .seriesBottomPadding
                                                        : widget.cinematic
                                                            ? AppDetailLayout
                                                                .movieBottomPadding
                                                            : AppHeroLayout
                                                                .titleBottomSpace),
                                            child: SizedBox(
                                                // La ligne des boutons d'une
                                                // série porte aussi ses
                                                // pistes : toute la largeur.
                                                width: widget.seriesLayout
                                                    ? null
                                                    : available *
                                                        (available <
                                                                AppHeroLayout
                                                                    .narrowWidth
                                                            ? AppHeroLayout
                                                                .narrowTextWidthFraction
                                                            : AppHeroLayout
                                                                .textWidthFraction),
                                                child: _TitleBlock(
                                                    widget: widget,
                                                    availableWidth: available,
                                                    readingWidth: widget
                                                            .seriesLayout
                                                        ? available *
                                                            (available <
                                                                    AppHeroLayout
                                                                        .narrowWidth
                                                                ? AppHeroLayout
                                                                    .narrowTextWidthFraction
                                                                : AppHeroLayout
                                                                    .textWidthFraction)
                                                        : null,
                                                    onMore: widget.actions ==
                                                            null
                                                        ? null
                                                        : () => _showActions(
                                                            context)))),
                                      ]));
                            })),
                            if (widget.afterHero case final after?)
                              SliverToBoxAdapter(
                                  // Remonté de la marge basse du bandeau : il
                                  // se peint où il se peignait dans le héros.
                                  child: Transform.translate(
                                      offset: Offset(
                                          0,
                                          -(widget.cinematic
                                              ? AppDetailLayout
                                                  .movieBottomPadding
                                              : AppHeroLayout
                                                  .titleBottomSpace)),
                                      child: after(padding))),
                            if (widget.cinematic)
                              SliverToBoxAdapter(
                                  child: SizedBox(
                                      key: const ValueKey('detail-tint-fade'),
                                      height: widget.seriesLayout
                                          ? AppDetailLayout.seriesTintTailHeight
                                          : AppDetailLayout.tintTailHeight)),
                            ...widget.content(context, padding),
                            const DefaultSliverBottomPadding(),
                          ]),
                        ]),
                      ]),
                ),
              ))),
    );
  }
}

ThemeData _tintedText(ThemeData theme, Color secondary) {
  final text = theme.textTheme;
  return theme.copyWith(
      textTheme: text.copyWith(
    bodySmall: text.bodySmall?.copyWith(color: secondary),
    labelMedium: text.labelMedium?.copyWith(color: secondary),
    labelSmall: text.labelSmall?.copyWith(color: secondary),
  ));
}

class _TitleBlock extends ConsumerWidget {
  const _TitleBlock(
      {required this.widget,
      required this.availableWidth,
      required this.onMore,
      this.readingWidth});
  final MediaDetailScaffold widget;
  final double availableWidth;
  final VoidCallback? onMore;

  /// La largeur du titre et des textes, quand la ligne des boutons va plus
  /// loin qu'eux.
  final double? readingWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final secondary =
        AppColors.textPrimary.withValues(alpha: AppHeroLayout.secondaryOpacity);
    // Le verre des boutons ronds, teinté par la fiche ([GlassTint]).
    const iconStyle = glassIconButtonStyle;
    Widget action(Widget icon, String tooltip, VoidCallback callback) =>
        FocusRing(
            borderRadius: AppMaterial.pill,
            onActivate: callback,
            child: ExcludeFocus(
                child: IconButton.outlined(
                    style: iconStyle,
                    tooltip: tooltip,
                    onPressed: callback,
                    // Les icônes prennent la teinte claire de la fiche.
                    icon: GlassInk(child: icon))));
    // Le cercle du « vu », agrandi sans grossir le bouton.
    Widget watched() => Builder(
        builder: (context) => SizedBox.square(
            dimension: IconTheme.of(context).size ?? AppNavigation.iconSize,
            child: OverflowBox(
                maxWidth: AppDetailLayout.watchedIconSize,
                maxHeight: AppDetailLayout.watchedIconSize,
                child: AnimatedWatchedIcon(
                    selected: widget.isPlayed,
                    size: AppDetailLayout.watchedIconSize))));
    final parent = widget.parentLink;
    Widget reading(Widget child) => readingWidth == null
        ? child
        : ConstrainedBox(
            constraints: BoxConstraints(maxWidth: readingWidth!), child: child);
    final series = widget.seriesLayout;
    final rating = widget.rating;
    final favourite = widget.onToggleFavourite != null &&
            ref.watch(serverCapabilitiesProvider).favourites
        ? action(AnimatedFavouriteIcon(selected: widget.isFavourite),
            context.localized.favorite, widget.onToggleFavourite!)
        : null;
    // Le bloc est ancré au bas du bandeau : ce qui arrive en différé en
    // dessous (pistes, amis Letterboxd…) le ferait sauter vers le haut. Sa
    // hauteur suit en douceur, et les nouveaux éléments entrent en fondu.
    return SmoothSize(
        // Un logo de titre peut déborder de son cadre (reflet, ombre) : rien
        // n'est découpé, les nouveaux éléments entrent déjà en fondu.
        clipBehavior: Clip.none,
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              reading(MediaArtwork(
                  title: true,
                  child: MediaHeroTitle(
                      title: widget.title,
                      low: series,
                      logo: widget.useTitleLogo && widget.parentLink == null
                          ? widget.backDrops?.logo ?? widget.item?.tvPosterLogo
                          : null,
                      availableWidth: availableWidth))),
              if (parent != null)
                Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: FocusRing(
                        borderRadius: AppMaterial.pill,
                        onActivate: parent.onTap,
                        child: ExcludeFocus(
                            child: TextButton.icon(
                                onPressed: parent.onTap,
                                icon: const Icon(
                                    Icons.subdirectory_arrow_right_rounded),
                                label: Text(parent.label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis))))),
              if (widget.originalTitle?.trim().isNotEmpty == true &&
                  widget.originalTitle!.toLowerCase() !=
                      widget.title.toLowerCase())
                AppearIn(
                    child: Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(widget.originalTitle!,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: secondary)))),
              if (widget.metaLine.isNotEmpty)
                RouteEntrance(
                    step: 0,
                    child: AppearIn(
                        child: reading(Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.md),
                            child: Text(widget.metaLine,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: secondary)))))),
              SizedBox(height: series ? AppSpacing.md : AppSpacing.lg),
              RouteEntrance(
                  step: 1,
                  child: Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (widget.onPlay != null)
                          FocusRing(
                              borderRadius: AppMaterial.pill,
                              autofocus:
                                  AdaptiveLayout.inputDeviceOf(context) ==
                                      InputDevice.dPad,
                              onActivate: widget.onPlay,
                              child: ExcludeFocus(
                                  child: FilledButton.icon(
                                      onPressed: widget.onPlay,
                                      icon: Icon(widget.playIcon),
                                      label: Text(widget.playLabel ??
                                          context.localized.playLabel)))),
                        if (series) ...[
                          if (rating != null) rating,
                          if (widget.follow case final follow?) follow,
                        ] else if (favourite != null)
                          favourite,
                        if (widget.watchedMenu case final menu?)
                          _PopoverAction(
                              popoverBuilder: menu,
                              builder: (toggle) => action(
                                  watched(),
                                  widget.isPlayed
                                      ? 'Vu · modifier la date'
                                      : context.localized.markAsWatched,
                                  toggle))
                        else if (widget.onTogglePlayed != null)
                          action(
                              watched(),
                              widget.isPlayed
                                  ? context.localized.markAsUnwatched
                                  : context.localized.markAsWatched,
                              widget.onTogglePlayed!),
                        if (series) ...[
                          if (favourite != null) favourite,
                        ] else if (rating != null)
                          rating,
                        if (onMore != null)
                          action(const Icon(AppIcons.more),
                              context.localized.moreOptions, onMore!),
                      ])),
              // Les pistes : toujours leur propre ligne, même quand elles
              // tiendraient à côté des boutons. Elles arrivent parfois après
              // la fiche.
              if (widget.tracks case final tracks?)
                RouteEntrance(step: 1, child: AppearIn(child: tracks)),
              if (widget.heroContent != null) ...[
                const SizedBox(height: AppSpacing.md),
                RouteEntrance(
                    step: 2,
                    child: AppearIn(child: reading(widget.heroContent!))),
              ],
            ]));
  }
}

/// Un bouton de la rangée des actions qui ouvre un menu ancré sous lui.
class _PopoverAction extends StatefulWidget {
  const _PopoverAction({required this.builder, required this.popoverBuilder});
  final Widget Function(VoidCallback toggle) builder;
  final Widget Function(BuildContext context, VoidCallback close)
      popoverBuilder;

  @override
  State<_PopoverAction> createState() => _PopoverActionState();
}

class _PopoverActionState extends State<_PopoverAction> {
  final _popover = AnchoredPopoverController();

  @override
  Widget build(BuildContext context) => AnchoredPopover(
        controller: _popover,
        preferredDirection: AxisDirection.down,
        popoverBuilder: widget.popoverBuilder,
        child: widget.builder(_popover.toggle),
      );
}

/// Le fond de la fiche, maillé : sous la descente de la teinte, les
/// couleurs d'appoint de l'image en grandes taches qui s'y fondent. Elles
/// arrivent en fondu quand l'image a été lue, et s'éteignent avec la
/// descente vers le fond assombri.
class _MeshBackground extends StatelessWidget {
  const _MeshBackground({required this.zones, required this.hold});
  final List<MeshZone> zones;
  final double hold;

  @override
  Widget build(BuildContext context) {
    final tint = context.tokens.heroTint;
    final deep = context.tokens.heroDeep;
    return TweenAnimationBuilder<double>(
      key: ValueKey(Object.hashAll(zones)),
      tween: Tween(begin: AppMotion.enabled(context) ? 0 : 1, end: 1),
      duration: AppDurations.heroTint,
      curve: AppMotion.easeOut,
      builder: (context, t, _) => BakedGround(
          painter: DetailMeshPainter(
              tint: tint,
              deep: deep,
              // Mode léger : la descente de la teinte seule.
              zones: LightModeScope.of(context).calmImages ? const [] : zones,
              hold: hold,
              t: t)),
    );
  }
}

/// Le fond d'une fiche ; le tutoriel en montre une réduction.
class DetailMeshPainter extends CustomPainter {
  DetailMeshPainter(
      {required this.tint,
      required this.deep,
      required this.zones,
      required this.hold,
      required this.t});
  final Color tint;
  final Color deep;
  final List<MeshZone> zones;
  final double hold;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final page = Offset.zero & size;
    // Une fiche courte finit sa descente avant son bas : au rebond du
    // défilement (macOS), le fond de la fenêtre est le même sombre.
    final fade = math.min(AppDetailLayout.pageFadeLength,
        math.max(size.height - hold, AppSpacing.lg));
    canvas.drawRect(
        page,
        Paint()
          ..shader = _pageGradient(tint, deep,
                  hold: hold, fade: fade, length: size.height)
              .createShader(page));
    if (zones.isEmpty || t == 0) return;

    final zone = Rect.fromLTWH(0, 0, size.width, hold + fade);
    // Les taches s'éteignent avec la descente : rien ne déborde sur le
    // fond assombri.
    final top = hold / zone.height;
    final end = (hold + fade * AppDetailLayout.meshFadeShare) / zone.height;
    const minRadius = AppDetailLayout.meshMinRadius;
    const maxRadius = AppDetailLayout.meshMaxRadius;
    const faint = AppDetailLayout.meshFaint;
    paintMeshSpots(canvas, zone, spots: [
      // L'image se reflète sous elle-même : son bas juste sous le bandeau,
      // son haut plus loin dans la descente, chaque couleur à son abscisse.
      for (final (i, z) in zones.indexed)
        (
          color: z.color.withValues(
              alpha: z.color.a *
                  AppDetailLayout.meshStrength *
                  (faint + (1 - faint) * z.strength) *
                  t),
          center: Offset(
              size.width * z.x,
              hold +
                  fade *
                      AppDetailLayout.meshDepth *
                      ((i < TintLimits.meshColumns ? 0 : 1) + 1 - z.y) /
                      2),
          radius:
              size.width * (minRadius + (maxRadius - minRadius) * z.strength),
          squash: AppDetailLayout.meshSquash,
        ),
    ], maskStops: [
      0,
      top,
      (top + end) / 2,
      end
    ], maskOpacities: const [
      1,
      1,
      .5,
      0
    ]);
  }

  @override
  bool shouldRepaint(DetailMeshPainter old) =>
      old.tint != tint ||
      old.deep != deep ||
      old.hold != hold ||
      old.t != t ||
      !listEquals(old.zones, zones);
}

/// Le fond de toute la fiche : la teinte pleine sur les [hold] premiers
/// pixels (le bandeau), puis une descente en courbe vers le fond assombri
/// sur [AppDetailLayout.pageFadeLength] pixels, puis le sombre ; [length]
/// est la hauteur de la page.
LinearGradient _pageGradient(Color tint, Color deep,
    {required double hold, required double fade, required double length}) {
  const n = AppHeroLayout.fadeSteps;
  if (length <= 0) return LinearGradient(colors: [tint, tint]);
  final start = (hold / length).clamp(0.0, 1.0);
  final end = ((hold + fade) / length).clamp(start, 1.0);
  return LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [0, for (var i = 0; i <= n; i++) start + (end - start) * i / n, 1],
    colors: [
      tint,
      for (var i = 0; i <= n; i++)
        Color.lerp(tint, deep, Curves.easeInOutCubic.transform(i / n))!,
      deep,
    ],
  );
}
