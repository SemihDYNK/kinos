import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kinos/providers/theme/app_theme_provider.dart';
import 'package:sliver_tools/sliver_tools.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/screens/dashboard/continue_watching_section.dart';
import 'package:kinos/screens/dashboard/hero_carousel.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/widgets/shared/mesh_spots.dart';

/// Dégradé limité à la hauteur réelle bandeau + reprise, sans débordement.
class HomeHeroSection extends ConsumerWidget {
  const HomeHeroSection(
      {required this.heroItems,
      required this.resumeItems,
      required this.contentPadding,
      this.actionsBuilder,
      this.metaBuilder,
      this.titleScale = 1,
      this.footerSliver,
      super.key});
  final List<ItemBaseModel> heroItems;
  final List<ItemBaseModel> resumeItems;
  final EdgeInsets contentPadding;
  final Widget? footerSliver;
  final Widget Function(BuildContext context, ItemBaseModel item)?
      actionsBuilder;
  final String Function(ItemBaseModel item)? metaBuilder;
  final double titleScale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sidebar = AdaptiveLayout.of(context).sideBarWidth;
    if (heroItems.isEmpty) {
      return ContinueWatchingSection(
          items: resumeItems, contentPadding: contentPadding);
    }
    final tint =
        ref.watch(heroPaletteProvider.select((palette) => palette.tint));
    final accents = ref.watch(homeHeroAccentsProvider);
    final motion = AppMotion.enabled(context);
    return SliverStack(children: [
      // Le fond teinté et ses taches changent avec la diapo, en fondu : la
      // teinte et les couleurs d'appoint glissent vers celles de la suivante.
      SliverPositioned.fill(
          child: RepaintBoundary(
              child: TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: tint),
                  duration: motion ? AppDurations.heroSlide : Duration.zero,
                  curve: AppMotion.easeOut,
                  builder: (context, tint, _) =>
                      TweenAnimationBuilder<List<Color>>(
                          tween: MeshAccentsTween(end: accents),
                          duration:
                              motion ? AppDurations.heroSlide : Duration.zero,
                          curve: AppMotion.easeOut,
                          builder: (context, accents, _) => CustomPaint(
                              painter: HomeMeshPainter(
                                  tint: tint!, accents: accents)))))),
      SliverMainAxisGroup(slivers: [
        SliverToBoxAdapter(
            child: HeroCarousel(
                items: heroItems,
                contentStart: sidebar,
                actionsBuilder: actionsBuilder,
                metaBuilder: metaBuilder,
                titleScale: titleScale)),
        if (footerSliver != null) footerSliver!,
        if (resumeItems.isNotEmpty)
          SliverPadding(
              padding: const EdgeInsets.only(
                  top: AppSpacing.lg, bottom: AppSpacing.lg),
              sliver: ContinueWatchingSection(
                  items: resumeItems, contentPadding: contentPadding)),
      ]),
    ]);
  }
}

/// Le fond de la zone teintée de l'accueil : la teinte de la diapo, pleine
/// sous le bandeau puis résorbée dans le noir de l'app, et de petites
/// taches de ses couleurs d'appoint semées sur la largeur, éteintes avant la fin de « Continuer
/// à regarder ».
@visibleForTesting
class HomeMeshPainter extends CustomPainter {
  HomeMeshPainter({required this.tint, required this.accents});
  final Color tint;
  final List<Color> accents;

  @override
  void paint(Canvas canvas, Size size) {
    final zone = Offset.zero & size;
    canvas.drawRect(
        zone,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [tint, tint, AppColors.background],
            stops: const [0, AppHeroLayout.imageFadeStart, 1],
          ).createShader(zone));
    paintMeshSpots(canvas, zone,
        spots: [
          if (accents.isNotEmpty)
            for (var i = 0; i < AppHeroLayout.meshSpots.length; i++)
              if (AppHeroLayout.meshSpots[i] case (final x, final y, final r))
                (
                  color: accents[i % accents.length].withValues(
                      alpha: accents[i % accents.length].a *
                          AppHeroLayout.meshStrength),
                  center: Offset(size.width * x, size.height * y),
                  radius: size.width * r,
                ),
        ],
        maskStops: AppHeroLayout.meshMaskStops,
        maskOpacities: AppHeroLayout.meshMaskOpacities);
  }

  @override
  bool shouldRepaint(HomeMeshPainter old) =>
      old.tint != tint || !sameColors(old.accents, accents);
}
