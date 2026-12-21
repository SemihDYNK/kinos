import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:chopper/chopper.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/image_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/stats/other_servers_backfill.dart'
    show accountApiProvider;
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

/// La photo du profil, enregistrée sur Jellyfin : chez le compte d'origine,
/// ou à défaut sur le serveur ouvert.
class ProfilePhotoService {
  ProfilePhotoService(this.ref);
  final Ref ref;

  /// Faux si le serveur refuse.
  Future<bool> upload(Uint8List jpeg) => _change((api, account) {
        final client = api.client;
        return client.send(Request(
          'POST',
          Uri.parse('/UserImage'),
          client.baseUrl,
          parameters: {'userId': account.id},
          body: base64Encode(jpeg),
          headers: {'Content-Type': 'image/jpeg'},
        ));
      });

  Future<bool> remove() =>
      _change((api, account) => api.userImageDelete(userId: account.id));

  Future<bool> _change(
      Future<Response<dynamic>> Function(
              JellyfinOpenApi api, AccountModel account)
          send) async {
    final user = ref.read(userProvider);
    if (user == null) return false;
    final owner = await _owner(user);
    final response = await send(
        owner == null
            ? ref.read(jellyApiProvider).api
            : ref.read(accountApiProvider)(owner),
        owner ?? user);
    if (response.isSuccessful) await _refresh(user, owner);
    return response.isSuccessful;
  }

  /// Le compte d'origine quand un autre serveur est ouvert ; null sinon, ou
  /// s'il n'est plus relié.
  Future<AccountModel?> _owner(AccountModel user) async {
    final profile = ref.read(currentProfileProvider);
    if (profile == null || KinosProfile.single(user).id == profile.id) {
      return null;
    }
    final accounts = await ref.read(sharedUtilityProvider).getAccounts();
    return accounts
        .where((a) =>
            KinosProfile.single(a).id == profile.id &&
            a.credentials.token.isNotEmpty)
        .firstOrNull;
  }

  /// L'adresse de la photo ne change pas : il faut vider les caches et
  /// donner aux widgets une adresse neuve.
  Future<void> _refresh(AccountModel user, AccountModel? owner) async {
    final url = owner == null
        ? ref.read(imageUtilityProvider).getUserImageUrl(user.id)
        : owner.avatar.split('?').first;
    for (final old in {url, user.avatar, owner?.avatar ?? ''}) {
      await CachedNetworkImage.evictFromCache(old,
          cacheManager: CustomCacheManager.instance);
    }
    PaintingBinding.instance.imageCache.clear();
    final fresh = '$url?v=${DateTime.now().millisecondsSinceEpoch}';
    if (owner == null) {
      ref.read(userProvider.notifier).updateUser(user.copyWith(avatar: fresh));
    } else {
      await ref.read(sharedUtilityProvider).updateAccounts((saved) => [
            for (final account in saved)
              account.sameIdentity(owner)
                  ? account.copyWith(avatar: fresh)
                  : account
          ]);
    }
    final profile = ref.read(currentProfileProvider);
    if (profile != null && profile.servers.length > 1) {
      await ref
          .read(profilesProvider.notifier)
          .save(profile.copyWith(avatar: fresh));
    }
  }
}

final profilePhotoProvider = Provider(ProfilePhotoService.new);
