import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_images.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/user_provider.dart';

const _defaultHeight = 576;
const _defaultWidth = 384;
const _defaultQuality = 90;

/// L'image d'un titre à une adresse donnée, quel que soit le serveur ouvert.
/// [plex] : c'est un serveur Plex.
String itemImageUrl(String address, String itemId, {bool backdrop = false, bool plex = false}) {
  if (plex) {
    return plexImageUrl(address, itemId,
        type: backdrop ? ImageType.backdrop : ImageType.primary,
        width: backdrop ? 2000 : 600,
        height: backdrop ? 1125 : 900);
  }
  final size = backdrop ? const (2000, 2000) : const (600, 900);
  return buildServerUriFromBase(
        address,
        pathSegments: [
          'Items',
          itemId,
          'Images',
          if (backdrop) ...['Backdrop', '0'] else 'Primary',
        ],
        queryParameters: {
          'fillHeight': '${size.$2}',
          'fillWidth': '${size.$1}',
          'quality': '$_defaultQuality',
        },
      )?.toString() ??
      '';
}

final imageUtilityProvider = Provider<ImageNotifier>((ref) {
  return ImageNotifier(ref: ref);
});

class ImageNotifier {
  final Ref ref;
  ImageNotifier({
    required this.ref,
  });

  String get currentServerUrl {
    return ref.read(serverUrlProvider) ?? "";
  }

  /// Kinos : le serveur ouvert est un Plex. Ses images ont d'autres adresses,
  /// portées par leur étiquette (`tag`).
  bool get isPlex => isPlexServer(ref.read(userProvider)?.credentials.serverId);

  String _plexUrl(String itemId, ImageType type, String? tag, [int? width, int? height]) {
    final user = ref.read(userProvider);
    if (user != null) {
      PlexImageAccess.remember(currentServerUrl,
          token: user.credentials.token, deviceId: user.credentials.deviceId);
    }
    return plexImageUrl(currentServerUrl, itemId, type: type, tag: tag, width: width, height: height);
  }

  String getUserImageUrl(String id) {
    // Son adresse vient de plex.tv, avec le compte.
    if (isPlex) return ref.read(userProvider)?.avatar ?? '';
    final typeValue = ImageType.primary.value ?? 'Primary';
    return buildServerUrl(ref, pathSegments: ['Users', id, 'Images', typeValue]);
  }

  String getItemsImageUrl(String? itemId,
      {ImageType type = ImageType.primary,
      int maxHeight = _defaultHeight,
      int maxWidth = _defaultWidth,
      int quality = _defaultQuality,
      String? tag}) {
    try {
      if (itemId == null) return "";
      if (isPlex) return _plexUrl(itemId, type, tag, maxWidth, maxHeight);
      final typeValue = type.value ?? 'Primary';

      return buildServerUrl(
        ref,
        pathSegments: ['Items', itemId, 'Images', typeValue],
        queryParameters: {
          'fillHeight': maxHeight.toString(),
          'fillWidth': maxWidth.toString(),
          'quality': quality.toString(),
        },
      );
    } catch (e) {
      return "";
    }
  }

  String getItemsOrigImageUrl(String? itemId, {ImageType type = ImageType.primary, String? tag}) {
    try {
      if (itemId == null) return "";
      if (isPlex) return _plexUrl(itemId, type, tag);
      final typeValue = type.value ?? 'Primary';
      return buildServerUrl(ref, pathSegments: ['Items', itemId, 'Images', typeValue]);
    } catch (e) {
      return "";
    }
  }

  String getBackdropOrigImage(
    String itemId,
    int index,
    String hash,
  ) {
    try {
      if (isPlex) return _plexUrl(itemId, ImageType.backdrop, hash);
      return buildServerUrl(
        ref,
        pathSegments: ['Items', itemId, 'Images', 'Backdrop', index.toString()],
        queryParameters: {
          'tag': hash,
        },
      );
    } catch (e) {
      return "";
    }
  }

  String getBackdropImage(
    String itemId,
    int index,
    String hash, {
    int maxHeight = _defaultHeight,
    int maxWidth = _defaultWidth,
    int quality = _defaultQuality,
  }) {
    try {
      // Un fond est en 16/9 : un carré demanderait bien plus grand.
      if (isPlex) return _plexUrl(itemId, ImageType.backdrop, hash, maxWidth, maxWidth * 9 ~/ 16);
      return buildServerUrl(
        ref,
        pathSegments: ['Items', itemId, 'Images', 'Backdrop', index.toString()],
        queryParameters: {
          'tag': hash,
          'fillHeight': maxHeight.toString(),
          'fillWidth': maxWidth.toString(),
          'quality': quality.toString(),
        },
      );
    } catch (e) {
      return "";
    }
  }

  String getChapterUrl(String itemId, int index,
      {ImageType type = ImageType.primary,
      int maxHeight = _defaultHeight,
      int maxWidth = _defaultWidth,
      int quality = _defaultQuality,
      String? tag}) {
    try {
      if (isPlex) return tag == null ? '' : _plexUrl(itemId, type, tag, maxWidth, maxHeight);
      return buildServerUrl(
        ref,
        pathSegments: ['Items', itemId, 'Images', 'Chapter', index.toString()],
        queryParameters: {
          'fillHeight': maxHeight.toString(),
          'fillWidth': maxWidth.toString(),
          'quality': quality.toString(),
        },
      );
    } catch (e) {
      return "";
    }
  }
}
