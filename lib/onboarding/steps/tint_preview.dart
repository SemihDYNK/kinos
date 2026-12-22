import 'package:flutter/material.dart';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/onboarding/onboarding_strings.dart';
import 'package:kinos/onboarding/steps/choice_card.dart';
import 'package:kinos/providers/dashboard/hero_items_provider.dart';
import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/screens/shared/media_detail_scaffold.dart'
    show DetailMeshPainter;
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';

typedef _Sample = ({
  ImageData? image,
  HeroPalette palette,
  List<MeshZone> zones
});

/// La teinte et les couleurs d'un film de la bibliothèque, bridées ou vives.
/// Sans film ou en échec : le repli neutre.
final _tintSampleProvider =
    FutureProvider.autoDispose.family<_Sample, bool>((ref, vivid) async {
  const none = (
    image: null,
    palette: HeroPalette.fallback,
    zones: <MeshZone>[],
  );
  try {
    final items = await ref.watch(heroItemsProvider.future);
    final item = items.firstOrNull;
    final image =
        item?.getPosters?.backDrop?.firstOrNull ?? item?.getPosters?.primary;
    if (item == null || image == null) return none;
    final service = ref.watch(paletteServiceProvider);
    final palette = await service.forItem(
        itemId: item.id, image: image.imageProvider, vivid: vivid);
    final zones = await service.zonesFor(
        itemId: item.id, image: image.imageProvider, vivid: vivid, page: true);
    return (image: image, palette: palette, zones: zones);
  } catch (_) {
    return none;
  }
});

/// Les deux réglages de teinte, chacun sur une fiche en réduction.
class TintChoice extends ConsumerWidget {
  const TintChoice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(detailTintVividProvider);
    return Wrap(
      spacing: AppOnboardingLayout.choiceSpacing,
      runSpacing: AppOnboardingLayout.choiceSpacing,
      children: [
        for (final vivid in [false, true])
          ChoiceCard(
            label: vivid
                ? OnboardingStrings.tintVivid
                : OnboardingStrings.tintDull,
            selected: selected == vivid,
            width: AppOnboardingLayout.tintCardWidth,
            onTap: () => setDetailTintVivid(ref, vivid),
            child: SizedBox(
                height: AppOnboardingLayout.tintCardHeight,
                child: TintPreview(vivid: vivid)),
          ),
      ],
    );
  }
}

/// Une fiche en réduction, dans la teinte bridée ou vive.
class TintPreview extends ConsumerWidget {
  const TintPreview({required this.vivid, super.key});

  final bool vivid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sample = ref.watch(_tintSampleProvider(vivid)).valueOrNull;
    final palette = sample?.palette ?? HeroPalette.fallback;
    final image = sample?.image;
    return LayoutBuilder(builder: (context, constraints) {
      final art = constraints.maxHeight *
          AppOnboardingLayout.tintCardArtHeight /
          AppOnboardingLayout.tintCardHeight;
      return Stack(fit: StackFit.expand, children: [
        CustomPaint(
          painter: DetailMeshPainter(
              tint: palette.tint,
              deep: Color.lerp(AppColors.background, palette.tint,
                  AppDetailLayout.pageTint)!,
              zones: sample?.zones ?? const [],
              hold: art,
              t: 1),
        ),
        if (image != null)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: art,
            // Le bas de l'image se fond dans la teinte, comme sur une fiche.
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.center,
                end: Alignment.bottomCenter,
                colors: [AppColors.textPrimary, Colors.transparent],
              ).createShader(bounds),
              child: Image(
                image: image.imageProvider,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
          ),
        Positioned(
          left: AppSpacing.sm,
          top: art + AppSpacing.xs,
          child: Container(
            width: AppOnboardingLayout.tintPillWidth,
            height: AppOnboardingLayout.tintPillHeight,
            decoration: BoxDecoration(
                color: palette.light, borderRadius: AppMaterial.pill),
          ),
        ),
      ]);
    });
  }
}
