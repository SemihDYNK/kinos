import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/glass_button.dart';

/// La teinte claire du titre en lecture, tirée de son image de fond ; blanc
/// tant qu'elle n'est pas connue, ou si l'image n'en donne pas.
final playerLightProvider = FutureProvider.autoDispose<Color>((ref) async {
  final item = ref.watch(playBackModel.select((value) => value?.item));
  // Un épisode n'a souvent qu'une vignette, une scène : elle convient aussi.
  final images = item?.images;
  final image = images?.backDrop?.firstOrNull ??
      item?.getPosters?.backDrop?.firstOrNull ??
      images?.thumb ??
      images?.primary;
  if (item == null || image == null) return AppColors.textPrimary;
  final palette = await ref
      .watch(paletteServiceProvider)
      .forItem(itemId: item.id, image: image.imageProvider, vivid: true);
  return palette.light;
});

/// Donne aux commandes du lecteur la teinte du film : le halo du survol et du
/// focus, le bouton « Lire maintenant ». Jamais la barre de progression.
class PlayerHalo extends ConsumerWidget {
  const PlayerHalo({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final light =
        ref.watch(playerLightProvider).valueOrNull ?? AppColors.textPrimary;
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(extensions: [
        ...theme.extensions.values.where((e) => e is! AppTokens),
        context.tokens.copyWith(heroLight: light),
      ]),
      child: GlassTint(child: child),
    );
  }
}
