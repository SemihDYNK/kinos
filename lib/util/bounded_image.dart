import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart';

/// Une image décodée à la taille où elle s'affiche, jamais plus grande.
///
/// Le serveur rend un fond de film en 3556 × 2000 : 28 Mo une fois décodé, pour
/// un cache d'images de 100 Mo. Quatre fonds le vidaient, et tout se relisait
/// sur le disque au défilement.
///
/// Deux [BoundedImage] de la même image sont égales : la tuile, son halo et
/// l'envol vers la fiche partagent le même décodage.
class BoundedImage extends ResizeImage {
  const BoundedImage(super.imageProvider, int side)
      : super(width: side, height: side, policy: ResizeImagePolicy.fit);

  /// Le plus grand côté d'une image plein cadre : celui de l'écran le plus
  /// grand. Lu une fois : une image ne change pas de taille en cours de route.
  static final int screenSide = _longestSide().clamp(1920, 3840).toInt();

  /// Le plus grand côté d'une tuile. Bien plus que ce qu'elle occupe : pendant
  /// l'envol, la fiche l'agrandit en attendant la sienne.
  static const int tileSide = 960;

  /// [image] réduite davantage. Flutter refuse un `ResizeImage` dans un autre :
  /// toujours passer par ici pour une image qui peut déjà être bornée.
  static ResizeImage resized(ImageProvider image, {int? width, int? height}) =>
      ResizeImage(image is BoundedImage ? image.imageProvider : image,
          width: width, height: height, policy: ResizeImagePolicy.fit);

  static double _longestSide() => PlatformDispatcher.instance.displays
      .fold(0, (side, d) => math.max(side, d.size.longestSide));

  @override
  bool operator ==(Object other) =>
      other is BoundedImage &&
      other.imageProvider == imageProvider &&
      other.width == width;

  @override
  int get hashCode => Object.hash(imageProvider, width);
}
