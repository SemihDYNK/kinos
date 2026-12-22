import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:kinos/letterboxd/home/letterboxd_home_sections.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/providers/dashboard/catalog_navigation_provider.dart';
import 'package:kinos/providers/dashboard/genre_browse_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/recommendations/adapters/justification_label.dart'
    show ratingLabel;
import 'package:kinos/screens/dashboard/genre_hero.dart';
import 'package:kinos/widgets/shared/appear_in.dart';
import 'package:sliver_tools/sliver_tools.dart';
import 'package:kinos/screens/dashboard/recommendation_tile.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/widgets/shared/scroll_pinned_back_button.dart';

/// La teinte de la page, prise dans l'image du genre.
final _genreTintProvider = FutureProvider.autoDispose
    .family<Color, ({String id, ImageProvider image})>((ref, key) async =>
        (await ref
                .read(paletteServiceProvider)
                .forItem(itemId: key.id, image: key.image))
            .tint);

/// « 124 titres · 38 vus · le mieux noté : Collateral, 5 sur 5 ».
String genreLine(GenreFacts facts) => [
      '${facts.count} ${facts.count > 1 ? 'titres' : 'titre'}',
      '${facts.seen} ${facts.seen > 1 ? 'vus' : 'vu'}',
      if (facts.rated.firstOrNull case final best?)
        'votre mieux noté : ${best.item.name}, ${ratingLabel(best.rating)} sur 5',
    ].join(' · ');

/// Ouvre la page du genre [genre] dans la portée [scope]. Une vraie page du
/// routeur : le logo, la barre du haut et le menu latéral la quittent comme
/// n'importe quelle autre.
Future<void> openGenrePage(
        BuildContext context, CatalogScope scope, BrowseGenre genre,
        {String? origin}) =>
    context.router.push(GenrePageRoute(
        label: genre.label,
        names: genre.names,
        kind: scope.kind,
        libraryId: scope.libraryId,
        image: genre.image,
        origin: origin));

/// Page d'un genre : grand titre sur une image du genre, puis des rangées
/// (mieux notés, récents, pas encore vus, films et séries séparés sur
/// « À la une », Letterboxd, une par décennie), et l'accès à tout le genre
/// dans la recherche. Échap ou la flèche reviennent à l'accueil.
@RoutePage()
class GenrePageScreen extends ConsumerWidget {
  const GenrePageScreen({
    required this.label,
    required this.names,
    this.kind,
    this.libraryId,
    this.image,
    this.origin,
    super.key,
  });
  final String label;
  final List<String> names;
  final BaseItemKind? kind;
  final String? libraryId;
  final ImageData? image;

  /// Repère de l'élément d'où la page s'ouvre (cf. [genreRowOrigin]) ;
  /// `null` pour une tuile de la rangée « Genres ».
  final String? origin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CatalogScope scope = (kind: kind, libraryId: libraryId);
    final key = genrePageKey(scope, names);
    final page = ref.watch(genrePageProvider(key));
    final facts = ref.watch(genreFactsProvider(key));
    final tint = switch (image) {
      final image? => ref.watch(_genreTintProvider(
          (id: image.key, image: image.imageProvider))).valueOrNull,
      null => null,
    };
    final padding = AdaptiveLayout.adaptivePadding(context,
        horizontalPadding: AppSpacing.screenPadding);
    final bannerHeight = (MediaQuery.sizeOf(context).height *
            AppGenrePage.bannerHeightFraction)
        .clamp(AppGenrePage.bannerMinHeight, AppGenrePage.bannerMaxHeight);

    List<RecommendationTile> tiles(List<ItemBaseModel> items) =>
        [for (final item in items) RecommendationTile.jellyfin(item: item)];

    void seeAll() => context.router.push(LibrarySearchRoute(
          recursive: true,
          genres: {for (final name in names) name: true},
          types: kind == null
              ? null
              : {
                  kind == BaseItemKind.movie
                      ? KinosItemType.movie
                      : KinosItemType.series: true
                },
        ));

    Widget row(String title, List<ItemBaseModel> items) => items.isEmpty
        ? const SliverToBoxAdapter(child: SizedBox.shrink())
        : SliverPadding(
            padding: const EdgeInsets.only(top: AppSpacing.xl),
            sliver: RecommendationRowGrid(
                title: title, tiles: tiles(items), contentPadding: padding),
          );

    return TweenAnimationBuilder<Color?>(
        tween: ColorTween(
            begin: AppColors.background, end: tint ?? AppColors.background),
        duration: AppMotion.enabled(context)
            ? AppDurations.heroSlide
            : Duration.zero,
        curve: AppMotion.easeOut,
        builder: (context, ground, _) => CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            context.router.maybePop(),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: AppColors.background,
          body: ScrollPinnedBackButton(
              restLeft: padding.left,
              // Sous les onglets, jamais dessus.
              restTop: MediaQuery.paddingOf(context).top +
                  AppTopNavigation.contentInset,
              child: CustomScrollView(slivers: [
            SliverToBoxAdapter(
              child: SizedBox(
                height: bannerHeight,
                child: Stack(fit: StackFit.expand, children: [
                  // Le bandeau est l'image de la tuile, arrivée en haut de la
                  // page (cf. genre_hero.dart).
                  genreBackdropHero(context,
                      tag: genreImageTag(kind, libraryId, label,
                          origin: origin),
                      image: image,
                      ground: ground!,
                      mix: 1),
                  Padding(
                    padding: padding.copyWith(bottom: AppSpacing.md),
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          genreTitleHero(context,
                              tag: genreTitleTag(kind, libraryId, label,
                                  origin: origin),
                              label: label,
                              big: true),
                          if (facts != null)
                            AppearIn(
                              child: Padding(
                                padding:
                                    const EdgeInsets.only(top: AppSpacing.xs),
                                child: Text(genreLine(facts),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.body.copyWith(
                                        color: AppColors.textPrimary
                                            .withValues(alpha: .75))),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ]),
              ),
            ),
            SliverStack(children: [
              // La teinte descend du bandeau et s'éteint d'elle-même.
              SliverPositioned(
                left: 0,
                right: 0,
                top: 0,
                height: AppGenrePage.tintFade,
                child: DecoratedBox(
                    decoration: BoxDecoration(
                        gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: _fadeStops,
                  colors: [
                    for (final at in _fadeStops)
                      Color.lerp(ground, AppColors.background,
                          Curves.easeInOutSine.transform(at))!
                  ],
                ))),
              ),
              SliverMainAxisGroup(slivers: [
            if (page.valueOrNull case final data?)
              _SliverReveal(sliver: SliverMainAxisGroup(slivers: [
              row('Vos préférés', genreFavourites(facts)),
              row('Les mieux notés', data.topRated),
              row('Ajoutés récemment', data.recent),
              row('Pas encore vus', data.unvisited),
              row('Films', data.movies),
              row('Séries', data.series),
              // Letterboxd ne parle que de films : rien sur un genre de séries.
              if (kind != BaseItemKind.series)
                LetterboxdGenreSections(label: label, contentPadding: padding),
              for (final MapEntry(key: decade, value: items)
                  in data.decades.entries)
                row('Les ${decade}s', items),
              SliverToBoxAdapter(
                child: Padding(
                  padding: padding.copyWith(top: AppSpacing.lg),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                        onPressed: seeAll, child: Text('Voir tout : $label')),
                  ),
                ),
              ),
            ]))
            else if (page.hasError)
              SliverToBoxAdapter(
                child: Padding(
                  padding: padding.copyWith(top: AppSpacing.xl),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                        onPressed: () => ref.invalidate(
                            genrePageProvider(genrePageKey(scope, names))),
                        child: const Text('Genre indisponible · Réessayer')),
                  ),
                ),
              )
            else
              const SliverPadding(
                padding: EdgeInsets.only(top: AppSpacing.xxl),
                sliver: SliverToBoxAdapter(
                    child: Center(child: CircularProgressIndicator())),
              ),
            const SliverPadding(
                padding: EdgeInsets.only(bottom: AppSpacing.xxl)),
              ]),
            ]),
          ])),
        ),
      ),
    ));
  }
}

const _fadeStops = [0.0, .125, .25, .375, .5, .625, .75, .875, 1.0];

/// Les rangées de la page entrent en fondu une fois le bandeau arrivé (fin
/// de la transition de route) ou dès qu'elles arrivent du serveur : jamais
/// d'apparition sèche sous un bandeau encore en vol.
class _SliverReveal extends StatefulWidget {
  const _SliverReveal({required this.sliver});
  final Widget sliver;

  @override
  State<_SliverReveal> createState() => _SliverRevealState();
}

class _SliverRevealState extends State<_SliverReveal>
    with SingleTickerProviderStateMixin {
  late final _controller =
      AnimationController(vsync: this, duration: AppDurations.heroSlide);
  late final _opacity =
      CurvedAnimation(parent: _controller, curve: AppMotion.easeOut);
  Animation<double>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppMotion.enabled(context)) {
      _controller.value = 1;
      return;
    }
    if (_route != null || _controller.value > 0) return;
    final route = ModalRoute.of(context)?.animation;
    if (route == null || route.isCompleted) {
      _controller.forward();
    } else {
      _route = route..addStatusListener(_onRouteStatus);
    }
  }

  void _onRouteStatus(AnimationStatus status) {
    if (status.isCompleted && mounted) _controller.forward();
  }

  @override
  void dispose() {
    _route?.removeStatusListener(_onRouteStatus);
    _opacity.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SliverFadeTransition(opacity: _opacity, sliver: widget.sliver);
}
