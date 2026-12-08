import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:chopper/chopper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/image_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/util/custom_cache_manager.dart';

/// Côté de la photo envoyée à Jellyfin.
const profilePhotoSize = 512;

/// Le carré retenu dans une image de [width] × [height] : [zoom] 1 prend le
/// plus grand possible ; il reste toujours dans l'image.
({double left, double top, double side}) profileCrop(
    double width, double height, double zoom, double centerX, double centerY) {
  final side = math.min(width, height) / zoom;
  return (
    left: (centerX - side / 2).clamp(0.0, width - side),
    top: (centerY - side / 2).clamp(0.0, height - side),
    side: side,
  );
}

/// Dimensions de l'image telle qu'elle s'affiche (orientation appliquée) ;
/// nul si le fichier n'est pas une image lisible.
({int width, int height})? readImageSize(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  final upright = img.bakeOrientation(decoded);
  return (width: upright.width, height: upright.height);
}

typedef CropRequest = ({Uint8List bytes, double left, double top, double side});

/// Découpe le carré et le réduit à [profilePhotoSize], en JPEG.
Uint8List cropProfilePhoto(CropRequest request) {
  final upright = img.bakeOrientation(img.decodeImage(request.bytes)!);
  final square = img.copyCrop(
    upright,
    x: request.left.round(),
    y: request.top.round(),
    width: request.side.round(),
    height: request.side.round(),
  );
  final size = math.min(profilePhotoSize, square.width);
  return img.encodeJpg(
      img.copyResize(square,
          width: size, height: size, interpolation: img.Interpolation.average),
      quality: 90);
}

/// La photo du profil actif, enregistrée sur Jellyfin.
class ProfilePhotoService {
  ProfilePhotoService(this.ref);
  final Ref ref;

  /// Faux si le serveur refuse.
  Future<bool> upload(Uint8List jpeg) async {
    final user = ref.read(userProvider);
    if (user == null) return false;
    final client = ref.read(jellyApiProvider).api.client;
    final response = await client.send(Request(
      'POST',
      Uri.parse('/UserImage'),
      client.baseUrl,
      parameters: {'userId': user.id},
      body: base64Encode(jpeg),
      headers: {'Content-Type': 'image/jpeg'},
    ));
    if (response.isSuccessful) await _refresh();
    return response.isSuccessful;
  }

  Future<bool> remove() async {
    final user = ref.read(userProvider);
    if (user == null) return false;
    final response =
        await ref.read(jellyApiProvider).api.userImageDelete(userId: user.id);
    if (response.isSuccessful) await _refresh();
    return response.isSuccessful;
  }

  /// L'adresse de la photo ne change pas : il faut vider les caches et
  /// donner aux widgets une adresse neuve.
  Future<void> _refresh() async {
    final user = ref.read(userProvider);
    if (user == null) return;
    final url = ref.read(imageUtilityProvider).getUserImageUrl(user.id);
    await CachedNetworkImage.evictFromCache(url,
        cacheManager: CustomCacheManager.instance);
    await CachedNetworkImage.evictFromCache(user.avatar,
        cacheManager: CustomCacheManager.instance);
    PaintingBinding.instance.imageCache.clear();
    ref.read(userProvider.notifier).updateUser(user.copyWith(
        avatar: '$url?v=${DateTime.now().millisecondsSinceEpoch}'));
  }
}

final profilePhotoProvider = Provider(ProfilePhotoService.new);
