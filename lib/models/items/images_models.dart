import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;

import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart' as enums;
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart' as dto;
import 'package:kinos/providers/image_provider.dart';
import 'package:kinos/util/bounded_image.dart';
import 'package:kinos/util/custom_cache_manager.dart';

class ImagesData {
  final ImageData? primary;
  final ImageData? thumb;
  final List<ImageData>? backDrop;
  final ImageData? logo;
  ImagesData({
    this.primary,
    this.thumb,
    this.backDrop,
    this.logo,
  });

  /// Kinos : le même pour toute la session, sans mélanger la liste. La fiche
  /// ouvre sur le premier fond : le tirage lui en changeait l'ordre.
  ImageData? get randomBackDrop {
    final images = backDrop;
    if (images == null || images.isEmpty) return primary;
    return images[(images.first.key.hashCode ^ _session) % images.length];
  }

  static final _session = Random().nextInt(1 << 30);

  /// Kinos : l'image large d'une tuile. Le premier fond, celui de la fiche :
  /// l'envol ne change pas d'image, et elle est déjà sur le disque.
  ImageData? get wide => thumb ?? backDrop?.firstOrNull;

  static ImagesData? fromBaseItem(
    dto.BaseItemDto item,
    Ref ref, {
    Size backDrop = const Size(2000, 2000),
    Size thumb = const Size(1200, 1200),
    Size logo = const Size(500, 500),
    Size primary = const Size(600, 600),
    bool getOriginalSize = false,
  }) {
    final itemid = item.id;
    if (itemid == null) return null;
    final imageProvider = ref.read(imageUtilityProvider);
    // Kinos : l'image d'origine n'est pas la réduite. Sous la même clé, la
    // photo d'un acteur restait celle, petite, de la distribution.
    final original = getOriginalSize ? '_original' : '';

    final newImgesData = ImagesData(
      primary: item.imageTags?['Primary'] != null
          ? ImageData(
              path: getOriginalSize
                  ? imageProvider.getItemsOrigImageUrl(
                      itemid,
                      type: enums.ImageType.primary,
                    tag: item.imageTags?['Primary'],
                    )
                  : imageProvider.getItemsImageUrl(
                      itemid,
                      type: enums.ImageType.primary,
                      tag: item.imageTags?['Primary'],
                      maxHeight: primary.height.toInt(),
                      maxWidth: primary.width.toInt(),
                    ),
              key: "${itemid}_primary${original}_${item.imageTags?['Primary']}",
              hash: item.imageBlurHashes?.primary?[item.imageTags?['Primary']] ?? "",
            )
          : null,
      thumb: item.imageTags?['Thumb'] != null
          ? ImageData(
              path: getOriginalSize
                  ? imageProvider.getItemsOrigImageUrl(
                      itemid,
                      type: enums.ImageType.thumb,
                    tag: item.imageTags?['Thumb'],
                    )
                  : imageProvider.getItemsImageUrl(
                      itemid,
                      type: enums.ImageType.thumb,
                      tag: item.imageTags?['Thumb'],
                      maxHeight: thumb.height.toInt(),
                      maxWidth: thumb.width.toInt(),
                    ),
              key: "${itemid}_thumb${original}_${item.imageTags?['Thumb']}",
              hash: item.imageBlurHashes?.thumb?[item.imageTags?['Thumb']] ?? "",
            )
          : null,
      // Plex dit quand un titre n'a pas de logo : rien à demander.
      logo: imageProvider.isPlex && item.imageTags?['Logo'] == null ? null : ImageData(
          path: getOriginalSize
              ? imageProvider.getItemsOrigImageUrl(
                  itemid,
                  type: enums.ImageType.logo,
                tag: item.imageTags?['Logo'],
                )
              : imageProvider.getItemsImageUrl(
                  itemid,
                  type: enums.ImageType.logo,
                  tag: item.imageTags?['Logo'],
                  maxHeight: logo.height.toInt(),
                  maxWidth: logo.width.toInt(),
                ),
          key: "${itemid}_logo${original}_${item.imageTags?['Logo']}",
          hash: item.imageTags?['Logo'] != null ? (item.imageBlurHashes?.logo?[item.imageTags?['Logo']] ?? "") : ""),
      backDrop: (item.backdropImageTags ?? [])
          .mapIndexed(
            (index, backdrop) {
              final image = ImageData(
                path: getOriginalSize
                    ? imageProvider.getBackdropOrigImage(
                        itemid,
                        index,
                        backdrop,
                      )
                    : imageProvider.getBackdropImage(
                        itemid,
                        index,
                        backdrop,
                        maxHeight: backDrop.height.toInt(),
                        maxWidth: backDrop.width.toInt(),
                      ),
                key: "${itemid}_backdrop${original}_${index}_$backdrop",
                hash: item.imageBlurHashes?.backdrop?[backdrop] ?? "",
              );
              return image;
            },
          )
          .nonNulls
          .toList(),
    );
    return newImgesData;
  }

  static ImagesData? fromBaseItemParent(
    dto.BaseItemDto item,
    Ref ref, {
    Size backDrop = const Size(2000, 2000),
    Size thumb = const Size(1200, 1200),
    Size logo = const Size(500, 500),
    Size primary = const Size(600, 600),
  }) {
    if (item.seriesId == null && item.parentId == null) return null;

    final imageProvider = ref.read(imageUtilityProvider);

    final newImgesData = ImagesData(
      primary: (item.seriesPrimaryImageTag != null)
          ? ImageData(
              path: imageProvider.getItemsImageUrl(
                item.seriesId,
                type: enums.ImageType.primary,
                tag: item.seriesPrimaryImageTag,
                maxHeight: primary.height.toInt(),
                maxWidth: primary.width.toInt(),
              ),
              key: "${item.seriesId}_primary_${item.seriesPrimaryImageTag ?? ""}",
              hash: item.imageBlurHashes?.primary?[item.seriesPrimaryImageTag] ?? "")
          : null,
      thumb: ((item.seriesThumbImageTag ?? item.parentThumbImageTag) != null)
          ? ImageData(
              path: imageProvider.getItemsImageUrl(
                item.parentThumbItemId ?? item.seriesId ?? item.parentId,
                type: enums.ImageType.thumb,
                tag: item.seriesThumbImageTag ?? item.parentThumbImageTag,
                maxHeight: thumb.height.toInt(),
                maxWidth: thumb.width.toInt(),
              ),
              key:
                  "${item.parentThumbItemId ?? item.seriesId ?? item.parentId}_thumb_${item.seriesThumbImageTag ?? item.parentThumbImageTag ?? ""}",
              hash: item.imageBlurHashes?.thumb?[item.seriesThumbImageTag ?? item.parentThumbImageTag] ?? "",
            )
          : null,
      logo: imageProvider.isPlex && item.parentLogoImageTag == null ? null : ImageData(
          path: imageProvider.getItemsImageUrl(
            item.seriesId,
            type: enums.ImageType.logo,
            tag: item.parentLogoImageTag,
            maxHeight: logo.height.toInt(),
            maxWidth: logo.width.toInt(),
          ),
          key: "${item.seriesId}_logo_${item.parentLogoImageTag ?? ""}",
          hash: item.parentLogoImageTag != null ? (item.imageBlurHashes?.logo?[item.parentLogoImageTag] ?? "") : ""),
      backDrop: (item.backdropImageTags ?? [])
          .mapIndexed(
            (index, backdrop) {
              final itemId = item.seriesId ?? item.parentId;
              if (itemId == null) return null;
              final image = ImageData(
                path: imageProvider.getBackdropImage(
                  itemId,
                  index,
                  backdrop,
                  maxHeight: backDrop.height.toInt(),
                  maxWidth: backDrop.width.toInt(),
                ),
                key: "${itemId}_backdrop_${index}_$backdrop",
                hash: item.imageBlurHashes?.backdrop?[backdrop] ?? "",
              );
              return image;
            },
          )
          .nonNulls
          .toList(),
    );
    return newImgesData;
  }

  static ImagesData? fromPersonDto(
    dto.BaseItemPerson item,
    Ref ref, {
    Size backDrop = const Size(2000, 2000),
    Size logo = const Size(1000, 1000),
    Size primary = const Size(500, 500),
  }) {
    return ImagesData(
      primary: (item.primaryImageTag != null && item.imageBlurHashes != null)
          ? ImageData(
              path: ref.read(imageUtilityProvider).getItemsImageUrl(
                    item.id ?? "",
                    type: enums.ImageType.primary,
                    tag: item.primaryImageTag,
                    maxHeight: primary.height.toInt(),
                    maxWidth: primary.width.toInt(),
                  ),
              key: "${item.id ?? ""}_primary_${item.primaryImageTag ?? ''}",
              hash: item.imageBlurHashes?.primary?[item.primaryImageTag] ?? '')
          : null,
      thumb: null,
      logo: null,
      backDrop: null,
    );
  }

  @override
  String toString() => 'ImagesData(primary: $primary, thumb: $thumb, backDrop: $backDrop, logo: $logo)';

  ImagesData copyWith({
    ValueGetter<ImageData?>? primary,
    ValueGetter<ImageData?>? thumb,
    ValueGetter<List<ImageData>?>? backDrop,
    ValueGetter<ImageData?>? logo,
  }) {
    return ImagesData(
      primary: primary != null ? primary() : this.primary,
      thumb: thumb != null ? thumb() : this.thumb,
      backDrop: backDrop != null ? backDrop() : this.backDrop,
      logo: logo != null ? logo() : this.logo,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'primary': primary?.toMap(),
      'thumb': thumb?.toMap(),
      'backDrop': backDrop?.map((x) => x.toMap()).toList(),
      'logo': logo?.toMap(),
    };
  }

  factory ImagesData.fromMap(Map<String, dynamic> map) {
    return ImagesData(
      primary: map['primary'] != null ? ImageData.fromMap(map['primary']) : null,
      thumb: map['thumb'] != null ? ImageData.fromMap(map['thumb']) : null,
      backDrop:
          map['backDrop'] != null ? List<ImageData>.from(map['backDrop']?.map((x) => ImageData.fromMap(x))) : null,
      logo: map['logo'] != null ? ImageData.fromMap(map['logo']) : null,
    );
  }

  String toJson() => json.encode(toMap());

  factory ImagesData.fromJson(String source) => ImagesData.fromMap(json.decode(source));

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is ImagesData &&
        other.primary?.hash == primary?.hash &&
        other.backDrop?.length == backDrop?.length &&
        other.logo?.hash == logo?.hash;
  }

  @override
  int get hashCode => Object.hash(primary?.hash, Object.hashAll(backDrop?.map((e) => e.hash) ?? []), logo?.hash);
}

class ImageData {
  final String path;
  final String hash;
  final String key;
  ImageData({
    this.path = '',
    this.hash = '',
    this.key = '',
  });

  // Kinos : décodée au plus à la taille de l'écran (cf. [BoundedImage]).
  ImageProvider get imageProvider => BoundedImage(_source(key), BoundedImage.screenSide);

  /// Kinos : sans borne, pour ce qui recadre loin dans l'image avant de
  /// l'exporter (les tickets partagés).
  ImageProvider get fullImageProvider => _source(key);

  ImageProvider get nonCachedImageProvider => BoundedImage(_source(UniqueKey().toString()), BoundedImage.screenSide);

  /// Kinos : la même image, décodée à la taille d'une tuile. La tuile, son halo
  /// et l'envol vers la fiche doivent tous prendre celle-ci : sinon elle est
  /// décodée deux fois.
  late final ImageData tile = _TileImageData(this);

  ImageProvider _source(String cacheKey) {
    if (!path.startsWith("http")) return FileImage(File(path));
    return CachedNetworkImageProvider(
      cacheKey: cacheKey,
      cacheManager: CustomCacheManager.instance,
      path,
    );
  }

  @override
  String toString() => 'ImageData(path: $path, hash: $hash, key: $key)';

  ImageData copyWith({
    String? path,
    String? hash,
    String? key,
  }) {
    return ImageData(
      path: path ?? this.path,
      hash: hash ?? this.hash,
      key: key ?? this.key,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'path': path,
      'hash': hash,
      'key': key,
    };
  }

  factory ImageData.fromMap(Map<String, dynamic> map) {
    return ImageData(
      path: map['path'] ?? '',
      hash: map['hash'] ?? '',
      key: map['key'] ?? '',
    );
  }

  String toJson() => json.encode(toMap());

  factory ImageData.fromJson(String source) => ImageData.fromMap(json.decode(source));
}

class _TileImageData extends ImageData {
  _TileImageData(this._full) : super(path: _full.path, hash: _full.hash, key: _full.key);
  final ImageData _full;

  @override
  ImageData get tile => this;

  @override
  late final ImageProvider imageProvider = switch (_full.imageProvider) {
    final BoundedImage image => BoundedImage(image.imageProvider, BoundedImage.tileSide),
    final image => BoundedImage(image, BoundedImage.tileSide),
  };
}
