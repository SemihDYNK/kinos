import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kinos/providers/theme/app_theme_provider.dart';
import 'package:sliver_tools/sliver_tools.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/providers/dashboard/continue_hidden.dart';
import 'package:kinos/screens/dashboard/continue_watching_section.dart';
import 'package:kinos/screens/dashboard/hero_carousel.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/widgets/shared/baked_ground.dart';
import 'package:kinos/widgets/shared/mesh_spots.dart';
import 'package:kinos/theme/light_mode.dart';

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
    final resumeItems =
        withoutHidden(this.resumeItems, ref.watch(continueHiddenProvider));
    if (heroItems.isEmpty) {
      return ContinueWatchingSection(
          items: resumeItems, contentPadding: contentPadding);
    }
    final tint =
        ref.watch(heroPaletteProvider.select((palette) => palette.tint));
    // Mode léger : la teinte seule, sans maillage.
    final zones = ref.watch(lightModeProvider).calmImages
        ? const <MeshZone>[]
        : ref.watch(homeHeroZonesProvider);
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
                  builder: (context, tint, _) => TweenAnimationBuilder<
                          List<MeshZone>>(
                      tween: MeshZonesTween(end: zones),
                      duration: motion ? AppDurations.heroSlide : Duration.zero,
                      curve: AppMotion.easeOut,
                      builder: (context, zones, _) => BakedGround(
                          painter:
                              HomeMeshPainter(tint: tint!, zones: zones)))))),
      SliverMainAxisGroup(slivers: [
        SliverToBoxAdapter(
            child: HeroCarousel(
                items: heroItems,
                contentStart: sidebar,
                actionsBuilder: actionsBuilder,
                metaBuilder: metaBuilder,
                titleScale: titleScale,
                rowOverlap: resumeItems.isNotEmpty && footerSliver == null
                    ? AppHeroLayout.rowOverlap
                    : 0)),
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
/// sous le bandeau puis résorbée dans le noir de l'app, et les couleurs de
/// son image prolongées sous l'endroit où elles s'y trouvent, éteintes avant
/// la fin de « Continuer à regarder ».
@visibleForTesting
class HomeMeshPainter extends CustomPainter {
  HomeMeshPainter({required this.tint, required this.zones});
  final Color tint;
  final List<MeshZone> zones;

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
            stops: const [0, AppHeroLayout.tintHold, 1],
          ).createShader(zone));
    const top = AppHeroLayout.meshTop;
    const bottom = AppHeroLayout.meshBottom;
    const minRadius = AppHeroLayout.meshMinRadius;
    const maxRadius = AppHeroLayout.meshMaxRadius;
    const faint = AppHeroLayout.meshFaint;
    paintMeshSpots(canvas, zone,
        spots: [
          for (final z in zones)
            (
              color: z.color.withValues(
                  alpha: z.color.a *
                      AppHeroLayout.meshStrength *
                      (faint + (1 - faint) * z.strength)),
              center: Offset(
                  size.width * z.x, size.height * (top + (bottom - top) * z.y)),
              radius: size.width *
                  (minRadius + (maxRadius - minRadius) * z.strength),
              squash: AppHeroLayout.meshSquash,
            ),
        ],
        maskStops: AppHeroLayout.meshMaskStops,
        maskOpacities: AppHeroLayout.meshMaskOpacities);
  }

  @override
  bool shouldRepaint(HomeMeshPainter old) =>
      old.tint != tint || !listEquals(old.zones, zones);
}
