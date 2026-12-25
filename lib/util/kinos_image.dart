import 'package:flutter/material.dart';
import 'package:kinos/util/bounded_image.dart';
import 'package:kinos/theme/app_theme.dart';

import 'package:flutter_blurhash/flutter_blurhash.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:transparent_image/transparent_image.dart';

import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/providers/arguments_provider.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';

class KinosImage extends ConsumerWidget {
  final ImageData? image;
  final Widget Function(BuildContext context, Widget child, int? frame, bool wasSynchronouslyLoaded)? frameBuilder;
  final Widget Function(BuildContext context, Object object, StackTrace? stack)? imageErrorBuilder;
  final Widget? placeHolder;
  final StackFit stackFit;
  final BoxFit fit;
  final BoxFit? blurFit;
  final AlignmentGeometry? alignment;
  final bool disableBlur;
  final bool blurOnly;
  final int decodeHeight;
  final bool cachedImage;
  const KinosImage({
    required this.image,
    this.frameBuilder,
    this.imageErrorBuilder,
    this.placeHolder,
    this.stackFit = StackFit.expand,
    this.fit = BoxFit.cover,
    this.blurFit,
    this.alignment,
    this.disableBlur = false,
    this.blurOnly = false,
    this.decodeHeight = 520,
    this.cachedImage = true,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useBluredPlaceHolder = ref.watch(clientSettingsProvider.select((value) => value.blurPlaceHolders));
    final newImage = image;
    final imageProvider = cachedImage ? image?.imageProvider : image?.nonCachedImageProvider;

    final leanBackMode = ref.watch(argumentsStateProvider.select((value) => value.leanBackMode));

    if (newImage == null) {
      return placeHolder ?? Container();
    } else {
      return Stack(
        key: Key(newImage.key),
        fit: stackFit,
        children: [
          if (!disableBlur && useBluredPlaceHolder && newImage.hash.isNotEmpty || blurOnly && newImage.hash.isNotEmpty)
            // En attendant l'image : une case unie de sa couleur moyenne
            // (décodée sur un pixel), plutôt qu'un aperçu flou qui « saute »
            // quand l'image nette arrive.
            Image(
              image: BlurHashImage(
                newImage.hash,
                decodingHeight: 1,
                decodingWidth: 1,
              ),
              fit: BoxFit.fill,
              filterQuality: FilterQuality.none,
            ),
          if (!blurOnly && imageProvider != null)
            FadeInImage(
              placeholder: MemoryImage(kTransparentImage),
              fadeInDuration: AppDurations.imageIn,
              fadeInCurve: AppMotion.enterCurve,
              // Le fondu de l'image vide d'attente : instantané (zéro est
              // refusé par `FadeInImage`).
              fadeOutDuration: const Duration(milliseconds: 1),
              fit: fit,
              placeholderFit: fit,
              alignment: alignment ?? Alignment.center,
              imageErrorBuilder: imageErrorBuilder,
              image: leanBackMode
                  ? BoundedImage.resized(
                      imageProvider,
                      height: decodeHeight,
                    )
                  : imageProvider,
            )
        ],
      );
    }
  }
}
