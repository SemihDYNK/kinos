import 'package:kinos/screens/shared/media_navigation.dart';
import 'package:kinos/widgets/shared/glass_button.dart';
import 'package:kinos/widgets/shared/animated_media_icon.dart';
import 'package:kinos/theme/app_icons.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/providers/server_capabilities_provider.dart';
import 'package:kinos/providers/theme/app_theme_provider.dart';
import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/dashboard/hero_scroll_depth.dart';
import 'package:kinos/screens/dashboard/home_hero_backdrop.dart';
import 'package:kinos/screens/shared/media_hero_title.dart';
import 'package:kinos/screens/shared/startup_home.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';
import 'package:kinos/util/humanize_duration.dart';
import 'package:kinos/util/item_base_model/play_item_helpers.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/refresh_state.dart';

/// Carrousel manuel : l'image et la palette suivent la même diapo.
/// Les couleurs de l'image de la diapo courante, à leur place, pour le fond
/// maillé de l'accueil (cf. [HomeHeroSection]) ; vide sans image ou sans
/// couleur.
final homeHeroZonesProvider = StateProvider<List<MeshZone>>((ref) => const []);

class HeroCarousel extends ConsumerStatefulWidget {
  const HeroCarousel(
      {required this.items,
      this.onCurrentChanged,
      this.actionsBuilder,
      this.metaBuilder,
      this.titleScale = 1,
      this.rowOverlap = 0,
      this.contentStart = 0,
      super.key});

  final List<ItemBaseModel> items;
  final ValueChanged<ItemBaseModel>? onCurrentChanged;
  final double contentStart;
  final Widget Function(BuildContext context, ItemBaseModel item)?
      actionsBuilder;

  /// Remplace la ligne sous le titre (année, genre, durée) : la date de
  /// sortie d'un titre à venir.
  final String Function(ItemBaseModel item)? metaBuilder;

  /// Taille des titres écrits, pour des diapos sans logo (cf.
  /// [MediaHeroTitle.textScale]).
  final double titleScale;

  /// De combien la rangée suivante monte sur le bas de l'image ; ni l'image
  /// ni les textes ne bougent.
  final double rowOverlap;

  static double minHeightFor(AppDensity density) => density == AppDensity.couch
      ? AppHeroLayout.couchHeight
      : AppHeroLayout.minHeight;

  @override
  ConsumerState<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends ConsumerState<HeroCarousel>
    with TickerProviderStateMixin {
  int _index = 0;
  // Sens de la dernière navigation (-1 précédent, 1 suivant, 0 sans
  // navigation) : le texte de la nouvelle diapo arrive de ce côté.
  int _direction = 0;
  ItemBaseModel? _paletteItem;
  late final _revealController = AnimationController(
      vsync: this, value: 1, duration: AppDurations.heroSlide);

  /// La sortie du titre et du texte avant un changement de diapo (0 :
  /// en place, 1 : sortis). À part de l'entrée, que d'autres réglages
  /// pilotent.
  late final _exitController =
      AnimationController(vsync: this, duration: AppDurations.exit);
  final Set<String> _favouriteOverrides = {};
  late final StateController<HeroPalette> _palette;
  late final StateController<List<MeshZone>> _zones;

  ItemBaseModel get _current =>
      widget.items[_index.clamp(0, widget.items.length - 1)];

  @override
  void initState() {
    super.initState();
    _palette = ref.read(heroPaletteProvider.notifier);
    _zones = ref.read(homeHeroZonesProvider.notifier);
    _schedulePalette();
    // Au lancement, le rideau de démarrage couvre l'accueil : le texte de
    // la première diapo attend, puis se pose pendant que le rideau s'ouvre.
    if (ref.read(startupCurtainPhaseProvider) != StartupCurtainPhase.none) {
      _revealController.value = 0;
      if (ref.read(startupCurtainPhaseProvider) ==
          StartupCurtainPhase.opening) {
        _revealAfterCurtain();
      }
      ref.listenManual(startupCurtainPhaseProvider, (previous, next) {
        if (next != StartupCurtainPhase.covering) _revealAfterCurtain();
      });
      // Secours : un rideau retiré sans signaler son ouverture ne doit pas
      // laisser le texte caché.
      Future.delayed(
          AppDurations.startupLoadTimeout + AppDurations.startupReveal,
          _revealAfterCurtain);
    }
  }

  bool _startupRevealScheduled = false;

  void _revealAfterCurtain() {
    if (_startupRevealScheduled) return;
    _startupRevealScheduled = true;
    Future.delayed(AppDurations.startupContentDelay, () {
      if (mounted && _revealController.value == 0) _restartReveal();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_revealController.isAnimating && !AppMotion.enabled(context)) {
      _revealController.value = 1;
    }
  }

  @override
  void didUpdateWidget(covariant HeroCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previousId = oldWidget.items.isEmpty
        ? null
        : oldWidget.items[_index.clamp(0, oldWidget.items.length - 1)].id;
    if (_index >= widget.items.length) _index = 0;
    if (previousId != null &&
        widget.items.isNotEmpty &&
        previousId != _current.id) {
      _direction = 0;
      _restartReveal();
    }
    _schedulePalette();
  }

  @override
  void dispose() {
    _revealController.dispose();
    _exitController.dispose();
    final previous = _palette.state;
    final previousZones = _zones.state;
    scheduleMicrotask(() {
      if (_palette.mounted && identical(_palette.state, previous)) {
        _palette.state = HeroPalette.fallback;
      }
      if (_zones.mounted && identical(_zones.state, previousZones)) {
        _zones.state = const [];
      }
    });
    super.dispose();
  }

  void _schedulePalette() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updatePalette();
    });
  }

  Future<void> _updatePalette() async {
    if (widget.items.isEmpty) {
      _paletteItem = null;
      _palette.state = HeroPalette.fallback;
      _zones.state = const [];
      return;
    }
    final item = _current;
    if (identical(item, _paletteItem)) return;
    _paletteItem = item;
    final image = _imageFor(item);
    widget.onCurrentChanged?.call(item);
    _precacheNeighbourArtwork();
    if (image == null) {
      _palette.state = HeroPalette.fallback;
      _zones.state = const [];
      return;
    }
    // Le même réglage que les fiches : un film garde sa couleur de
    // l'accueil à sa fiche.
    final palette = await ref.read(paletteServiceProvider).forItem(
          itemId: item.id,
          image: image.imageProvider,
          vivid: ref.read(detailTintVividProvider),
        );
    if (!mounted || !identical(_paletteItem, item)) return;
    _palette.state = palette;
    if (palette.isFallback) {
      _zones.state = const [];
      return;
    }
    final zones = await ref.read(paletteServiceProvider).zonesFor(
          itemId: item.id,
          image: image.imageProvider,
          vivid: ref.read(detailTintVividProvider),
        );
    if (!mounted || !identical(_paletteItem, item)) return;
    _zones.state = zones;
  }

  /// Un changement de diapo en cours de sortie : les clics suivants s'y
  /// ajoutent au lieu de couper la sortie.
  int _pendingDelta = 0;
  bool _exiting = false;

  /// Le côté vers lequel sortent le titre et le texte.
  int _exitDirection = 0;

  /// Le titre et le texte de la diapo sortent d'abord (vite, vers le côté
  /// opposé), puis l'image change et les nouveaux entrent : jamais deux
  /// titres en même temps.
  Future<void> _go(int delta) async {
    if (widget.items.length < 2) return;
    _pendingDelta += delta;
    if (_exiting) return;
    if (AppMotion.enabled(context)) {
      _exiting = true;
      _exitDirection = -delta.sign;
      // Une sortie interrompue n'empêche pas la diapo de changer.
      try {
        await _exitController.forward(from: 0).orCancel;
      } on TickerCanceled {
        // On change quand même.
      }
      _exiting = false;
      if (!mounted) return;
    }
    final step = _pendingDelta;
    _pendingDelta = 0;
    _exitController.value = 0;
    setState(() {
      _index = (_index + step) % widget.items.length;
      _direction = step.sign;
    });
    _restartReveal();
    _updatePalette();
  }

  void _precacheNeighbourArtwork() {
    if (widget.items.length < 2) return;
    for (final index in {
      (_index - 1) % widget.items.length,
      (_index + 1) % widget.items.length
    }) {
      final neighbour = widget.items[index];
      final logo = neighbour.tvPosterLogo;
      for (final image in [
        _imageFor(neighbour),
        if (logo?.key.endsWith('_logo_null') != true) logo,
      ]) {
        if (image == null || image.path.isEmpty) continue;
        unawaited(
            precacheImage(image.imageProvider, context, onError: (_, __) {}));
      }
    }
  }

  void _restartReveal() {
    if (AppMotion.enabled(context)) {
      _revealController.forward(from: 0);
    } else {
      _revealController.value = 1;
    }
  }

  Widget _reveal(Widget child, Interval interval, String role) =>
      AnimatedBuilder(
          animation: Listenable.merge([_revealController, _exitController]),
          child: child,
          builder: (_, child) {
            final out = AppMotion.exitCurve.transform(_exitController.value);
            final progress =
                interval.transform(_revealController.value) * (1 - out);
            final remaining = 1 - progress;
            // Navigation : le texte glisse depuis le côté d'où vient la
            // diapo. Sinon (premier affichage, liste renouvelée), il monte.
            return Opacity(
                key: ValueKey(role),
                // Jamais tout à fait zéro : un enfant à opacité nulle n'est
                // pas dessiné, et le grand titre préparait alors toutes ses
                // lettres à sa première image visible, en pleine ouverture
                // du rideau (images perdues). À ce seuil, il reste
                // invisible mais prêt.
                opacity: math.max(progress, AppMotion.hiddenButPainted),
                child: Transform.translate(
                    offset: out > 0
                        ? Offset(
                            _exitDirection *
                                AppMotion.heroTextSlideTravel *
                                out,
                            0)
                        : _direction == 0
                            ? Offset(0, AppMotion.heroTextTravel * remaining)
                            : Offset(
                                _direction *
                                    AppMotion.heroTextSlideTravel *
                                    remaining,
                                0),
                    child: child));
          });

  ImageData? _imageFor(ItemBaseModel item) =>
      item.getPosters?.backDrop?.firstOrNull ??
      item.getPosters?.primary ??
      item.getPosters?.thumb;

  bool _isFavourite(ItemBaseModel item) => _favouriteOverrides.contains(item.id)
      ? !item.userData.isFavourite
      : item.userData.isFavourite;

  Future<void> _toggleFavourite(ItemBaseModel item) async {
    setState(() => _favouriteOverrides.contains(item.id)
        ? _favouriteOverrides.remove(item.id)
        : _favouriteOverrides.add(item.id));
    try {
      await ref
          .read(userProvider.notifier)
          .setAsFavorite(_isFavourite(item), item.id);
    } finally {
      if (mounted) context.refreshData();
    }
  }

  String _metaLine(ItemBaseModel item) =>
      widget.metaBuilder?.call(item) ??
      [
        item.overview.yearAired?.toString(),
        item.overview.genreItems.firstOrNull?.name ??
            item.overview.genres.firstOrNull,
        item.overview.runTime?.humanize,
      ].nonNulls.join(' · ');

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final item = _current;
    final density = context.tokens.density;
    final secondary =
        AppColors.textPrimary.withValues(alpha: AppHeroLayout.secondaryOpacity);
    return MediaNavigation(
        previewImage: _imageFor(item),
        builder: (context) => LayoutBuilder(builder: (context, constraints) {
              final contentWidth = constraints.maxWidth - widget.contentStart;
              final textWidth = contentWidth *
                  (contentWidth < AppHeroLayout.narrowWidth
                      ? AppHeroLayout.narrowTextWidthFraction
                      : AppHeroLayout.textWidthFraction);
              return ConstrainedBox(
                constraints: BoxConstraints(
                    minHeight: (MediaQuery.sizeOf(context).height *
                                AppHeroLayout.viewportHeightFraction)
                            .clamp(HeroCarousel.minHeightFor(density),
                                double.infinity) -
                        widget.rowOverlap),
                child: Stack(
                    alignment: Alignment.bottomLeft,
                    clipBehavior: Clip.none,
                    children: [
                      // L'image garde sa hauteur, sous la rangée qui la suit.
                      Positioned.fill(
                          bottom: -widget.rowOverlap,
                          child: HeroScrollDepth(
                              layer: HeroDepthLayer.image,
                              child: MediaArtwork(
                                  child: HomeHeroBackdrop(
                                      image: _imageFor(item))))),
                      HeroScrollDepth(
                          layer: HeroDepthLayer.text,
                          child: Padding(
                            padding: EdgeInsetsDirectional.fromSTEB(
                                widget.contentStart + AppSpacing.screenPadding,
                                AppSpacing.xxl,
                                AppSpacing.screenPadding,
                                AppHeroLayout.titleBottomSpace -
                                    widget.rowOverlap),
                            child: SizedBox(
                                width: textWidth,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _reveal(
                                        MediaArtwork(
                                            title: true,
                                            child: MediaHeroTitle(
                                                title: item.title,
                                                logo: item.tvPosterLogo,
                                                availableWidth: contentWidth,
                                                textScale: widget.titleScale)),
                                        AppMotion.heroTitleReveal,
                                        'hero-title-reveal'),
                                    const SizedBox(height: AppSpacing.md),
                                    _reveal(
                                        Column(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(_metaLine(item),
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                          color: secondary)),
                                              if (item.overview.summary
                                                  .isNotEmpty) ...[
                                                const SizedBox(
                                                    height: AppSpacing.sm),
                                                ConstrainedBox(
                                                    constraints:
                                                        const BoxConstraints(
                                                            maxWidth: AppHeroLayout
                                                                .synopsisWidth),
                                                    child: Text(
                                                        item.overview.summary,
                                                        maxLines: 3,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .bodyMedium
                                                            ?.copyWith(
                                                                color: AppColors
                                                                    .textPrimary))),
                                              ],
                                            ]),
                                        AppMotion.heroSynopsisReveal,
                                        'hero-synopsis-reveal'),
                                    const SizedBox(height: AppSpacing.lg),
                                    GlassTint(
                                        child: widget.actionsBuilder
                                                ?.call(context, item) ??
                                            Wrap(
                                                spacing: AppSpacing.sm,
                                                runSpacing: AppSpacing.xs,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  FocusRing(
                                                      borderRadius:
                                                          AppMaterial.pill,
                                                      onActivate: () => item
                                                          .play(context, ref),
                                                      child: ExcludeFocus(
                                                          child: FilledButton.icon(
                                                              onPressed: () =>
                                                                  item.play(
                                                                      context,
                                                                      ref),
                                                              icon: const Icon(
                                                                  AppIcons
                                                                      .play),
                                                              label: Text(context
                                                                  .localized
                                                                  .playLabel)))),
                                                  FocusRing(
                                                      focusNode: MediaNavigationScope.focusOf(
                                                          context),
                                                      borderRadius: AppRadii
                                                          .controlBorder,
                                                      onActivate: () =>
                                                          openMediaDetails(
                                                              context, item),
                                                      child: ExcludeFocus(
                                                          child: OutlinedButton.icon(
                                                              onPressed: () =>
                                                                  openMediaDetails(
                                                                      context, item),
                                                              icon: const Icon(Icons
                                                                  .info_outline),
                                                              label: Text(context
                                                                  .localized
                                                                  .showDetails)))),
                                                  if (ref
                                                      .watch(
                                                          serverCapabilitiesProvider)
                                                      .favourites)
                                                    FocusRing(
                                                        borderRadius:
                                                            AppMaterial.pill,
                                                        onActivate: () =>
                                                            _toggleFavourite(
                                                                item),
                                                        child: ExcludeFocus(
                                                            child: IconButton
                                                                .outlined(
                                                                    // Le verre des autres
                                                                    // boutons ronds.
                                                                    style:
                                                                        glassIconButtonStyle,
                                                                    tooltip: context
                                                                        .localized
                                                                        .favorite,
                                                                    onPressed: () =>
                                                                        _toggleFavourite(
                                                                            item),
                                                                    icon: AnimatedFavouriteIcon(
                                                                        selected:
                                                                            _isFavourite(item))))),
                                                ])),
                                  ],
                                )),
                          )),
                      if (widget.items.length > 1)
                        PositionedDirectional(
                            end: AppSpacing.screenPadding,
                            bottom: AppSpacing.md,
                            child: HeroScrollDepth(
                                layer: HeroDepthLayer.text,
                                child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _arrow(
                                          context,
                                          Icons.chevron_left_rounded,
                                          -1,
                                          MaterialLocalizations.of(context)
                                              .previousPageTooltip),
                                      Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: AppSpacing.sm),
                                          child: Text(
                                              '${_index + 1} / ${widget.items.length}',
                                              style: AppTypography.meta
                                                  .copyWith(
                                                      color: AppColors
                                                          .textPrimary))),
                                      _arrow(
                                          context,
                                          Icons.chevron_right_rounded,
                                          1,
                                          MaterialLocalizations.of(context)
                                              .nextPageTooltip),
                                    ]))),
                    ]),
              );
            }));
  }

  Widget _arrow(BuildContext context, IconData icon, int delta, String label) =>
      FocusRing(
          borderRadius: AppMaterial.pill,
          onActivate: () => _go(delta),
          child: ExcludeFocus(
              child: IconButton(
                  tooltip: label,
                  onPressed: () => _go(delta),
                  icon: Icon(icon))));
}
