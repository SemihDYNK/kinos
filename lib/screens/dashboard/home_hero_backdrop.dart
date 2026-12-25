import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kinos/util/bounded_image.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/providers/theme/app_theme_provider.dart';
import 'package:kinos/screens/dashboard/hero_scroll_depth.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/kinos_image.dart';

/// Image limitée au bandeau ; le dégradé de couleur appartient à la section.
class HomeHeroBackdrop extends StatefulWidget {
  const HomeHeroBackdrop(
      {required this.image,
      this.fallback,
      this.cinematic = false,
      this.early = false,
      super.key});
  final ImageData? image;
  final ImageData? fallback;
  final bool cinematic;

  /// L'image s'efface plus haut ([AppDetailLayout.seriesImageStops]) : des
  /// textes et des vignettes sont posés sur son bas.
  final bool early;

  @override
  State<HomeHeroBackdrop> createState() => _HomeHeroBackdropState();
}

class _HomeHeroBackdropState extends State<HomeHeroBackdrop> {
  late ImageData? _shown = widget.fallback ?? widget.image;
  ImageProvider? _requested;
  bool get cinematic => widget.cinematic;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(HomeHeroBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    _load();
  }

  void _load() {
    // Le carrousel conserve son préchargement et son fondu existants.
    if (!cinematic && widget.fallback == null) {
      _shown = widget.image;
      return;
    }
    final image = widget.image;
    final provider = image?.imageProvider;
    if (provider == _requested) return;
    _requested = provider;
    if (image == null || provider == null) {
      _shown = widget.fallback;
      return;
    }
    if (provider == _shown?.imageProvider) return;
    var failed = false;
    unawaited(
        precacheImage(provider, context, onError: (_, __) => failed = true)
            .then((_) {
      if (!mounted || failed || provider != _requested) return;
      setState(() => _shown = image);
    }));
  }

  @override
  // Le ShaderMask (dstIn) ne couvre qu'une fraction de la dernière rangée
  // de pixels quand le bord de son calque est fractionnaire (40 % par
  // exemple) : il y laisse passer 60 % de l'image assombrie, d'où une ligne
  // sombre au bas du bandeau, plus ou moins visible selon le défilement.
  // Le calque masqué dépasse donc de [AppHeroLayout.seamGuard] sous le
  // contenu visible : son bord fractionnaire tombe hors du clip, et le
  // dégradé reste identique sur la zone affichée.
  Widget build(BuildContext context) {
    final imageWidget = KinosImage(
        key: ValueKey(_shown?.key),
        image: _shown,
        alignment: AppHeroLayout.imageAlignment,
        disableBlur: true);
    const guard = AppHeroLayout.seamGuard;
    final bleed = _shown?.imageProvider;
    return ClipRect(
      child: Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
        // Le flou de couleur : sous l'image, ses couleurs étirées qui
        // continuent quand elle s'efface, puis se fondent dans la teinte.
        // Comme l'image : le calque dépasse de [guard] sous la zone affichée,
        // pour que le bord fractionnaire du masque tombe hors du clip (sans
        // quoi sa dernière rangée, assombrie, faisait une ligne).
        if (bleed != null)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: -guard,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (rect) {
                final visible = (rect.height - guard) / rect.height;
                final from = (widget.early
                        ? AppDetailLayout.seriesBleedStart
                        : cinematic
                            ? AppDetailLayout.movieImageFadeStart
                            : AppHeroLayout.imageFadeStart) *
                    AppHeroLayout.bleedFadeEnd *
                    visible;
                // Éteint un peu avant le bas : rien de sombre au raccord.
                final fade = easedFade(
                    from,
                    visible *
                        (widget.early
                            ? AppDetailLayout.seriesBleedEnd
                            : AppHeroLayout.bleedOutBy));
                return LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, ...fade.stops],
                  colors: [Colors.white, ...fade.colors],
                ).createShader(rect);
              },
              child: Stack(fit: StackFit.expand, children: [
                Image(
                  image: BoundedImage.resized(bleed,
                      width: AppHeroLayout.bleedDecodeWidth),
                  fit: BoxFit.cover,
                  alignment: AppHeroLayout.imageAlignment,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                ),
                ColoredBox(
                    color: AppColors.scrim
                        .withValues(alpha: AppHeroLayout.bleedScrim)),
                if (cinematic) _SideTint(series: widget.early),
              ]),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          bottom: -guard,
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) {
              // Fractions relatives à la zone affichée, pas à la garde.
              final visible = (rect.height - guard) / rect.height;
              if (widget.early) {
                return LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [
                    for (final stop in AppDetailLayout.seriesImageStops)
                      stop * visible
                  ],
                  colors: [
                    for (final left in AppDetailLayout.seriesImageLeft)
                      Colors.white.withValues(alpha: left)
                  ],
                ).createShader(rect);
              }
              // Un fondu en courbe : l'image s'efface d'abord à peine, puis
              // franchement, puis se dissout ; jamais de ligne de coupe.
              final start = (cinematic
                      ? AppDetailLayout.movieImageFadeStart
                      : AppHeroLayout.imageFadeStart) *
                  visible;
              final fade = easedFade(start, visible);
              return LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, ...fade.stops],
                colors: [Colors.white, ...fade.colors],
              ).createShader(rect);
            },
            child: Stack(fit: StackFit.expand, children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                bottom: guard,
                child: Stack(fit: StackFit.expand, children: [
                  // Profondeur au défilement (cf. [HeroScrollDepth]) : seule
                  // l'image se décale, sous le masque et les voiles fixés au
                  // bandeau, dont le fondu du bas reste intact.
                  ValueListenableBuilder<double>(
                    valueListenable: HeroScrollDepth.parallaxOf(context),
                    builder: (context, shift, child) => Transform.translate(
                        offset: Offset(0, shift), child: child),
                    child: AppMotion.enabled(context)
                        ? AnimatedSwitcher(
                            duration: cinematic
                                ? AppDurations.heroTint
                                : AppDurations.heroSlide,
                            reverseDuration: AppDurations.pageTransition,
                            switchInCurve: AppMotion.easeOut,
                            switchOutCurve: AppMotion.easeOut,
                            // Sans clé sur la transition : A → B → A peut garder deux sorties A.
                            // Carrousel : la nouvelle image se pose en reculant
                            // légèrement pendant son fondu, comme une mise au
                            // point ; la fiche (cinematic) garde un fondu simple.
                            transitionBuilder: (child, animation) =>
                                FadeTransition(
                                    opacity: animation,
                                    child: cinematic
                                        ? child
                                        : ScaleTransition(
                                            scale: Tween(
                                                    begin: 1 +
                                                        AppMotion
                                                            .heroImageSettle,
                                                    end: 1.0)
                                                .animate(animation),
                                            alignment:
                                                AppHeroLayout.imageAlignment,
                                            child: child)),
                            child: imageWidget,
                          )
                        : imageWidget,
                  ),
                  ColoredBox(
                      color: AppColors.scrim.withValues(
                          alpha: cinematic
                              ? AppDetailLayout.movieImageScrim
                              : AppHeroLayout.imageUniformScrimOpacity)),
                  DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [
                      0,
                      AppHeroLayout.imageUpperScrimStart,
                      cinematic
                          ? AppDetailLayout.movieReadingScrimStart
                          : AppHeroLayout.imageReadingScrimStart,
                      1
                    ],
                    colors: [
                      AppColors.scrim.withValues(alpha: 0),
                      AppColors.scrim.withValues(
                          alpha: AppHeroLayout.imageUpperScrimOpacity),
                      AppColors.scrim.withValues(
                          alpha: AppHeroLayout.imageReadingScrimOpacity),
                      // Le bas du voile finit sur la teinte même du fond
                      // (assez sombre pour le texte, vérifié) : l'image
                      // rejoint la page sans marche noire.
                      Color.lerp(
                          AppColors.scrim.withValues(
                              alpha: AppHeroLayout.imageScrimOpacity),
                          context.tokens.heroTint,
                          AppHeroLayout.scrimTintShare)!,
                    ],
                  ))),
                  if (cinematic) _SideTint(series: widget.early),
                ]),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Sur une fiche, l'image commence plus à droite : à gauche, la teinte de la
/// page, par un fondu sans bord. Un dégradé peint, jamais un masque de plus.
class _SideTint extends ConsumerWidget {
  const _SideTint({required this.series});

  /// Plus légère et moins étendue, sauf sur une image claire.
  final bool series;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tint = context.tokens.heroTint;
    Widget paint(List<double> stops, List<double> parts) => DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              stops: stops,
              colors: [for (final part in parts) tint.withValues(alpha: part)],
            ),
          ),
        );
    const stops = AppDetailLayout.movieSideStops;
    const parts = AppDetailLayout.movieSideTint;
    if (!series) return paint(stops, parts);
    final light = ref.watch(heroPaletteProvider.select((p) => p.edges?.text));
    const range = AppDetailLayout.seriesSideLight;
    final full = light == null
        ? 1.0
        : ((light - range.from) / (range.to - range.from)).clamp(0.0, 1.0);
    List<double> mix(List<double> calm, List<double> film, double t) =>
        [for (final (i, a) in calm.indexed) a + (film[i] - a) * t];
    return TweenAnimationBuilder<double>(
      tween: Tween(end: full),
      duration:
          AppMotion.enabled(context) ? AppDurations.heroTint : Duration.zero,
      curve: AppMotion.easeOut,
      builder: (context, t, _) => paint(
          mix(AppDetailLayout.seriesSideStops, stops, t),
          mix(AppDetailLayout.seriesSideTint, parts, t)),
    );
  }
}

/// Un fondu adouci de l'opaque au transparent entre [start] et [end]
/// (fractions) : une courbe en S plutôt qu'une ligne droite, dont l'œil
/// verrait le début et la fin.
({List<double> stops, List<Color> colors}) easedFade(double start, double end) {
  const n = AppHeroLayout.fadeSteps;
  final stops = <double>[];
  final colors = <Color>[];
  for (var i = 0; i <= n; i++) {
    final t = i / n;
    stops.add(start + (end - start) * t);
    colors.add(
        Colors.white.withValues(alpha: 1 - Curves.easeInOutCubic.transform(t)));
  }
  return (stops: stops, colors: colors);
}
