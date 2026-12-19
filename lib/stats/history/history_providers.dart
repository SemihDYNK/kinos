import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart'
    show ItemsItemIdRemoteImagesGetType;
import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart';
import 'package:kinos/letterboxd/friends/letterboxd_reviews.dart';
import 'package:kinos/letterboxd/letterboxd_providers.dart'
    show letterboxdScopeProvider;
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/recommendations/library_index/library_index_provider.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/seerr_api_provider.dart';
import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/providers/user_provider.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';

import 'history_model.dart';

/// Le lieu choisi à la main pour une séance (clé de la séance → lieu),
/// dans la table `Settings` : pas de nouvelle table, pas de migration.
class SeanceVenueStore {
  SeanceVenueStore(this.db, String profileScope)
      : scope = '$profileScope:venue:v1';
  final AppDatabase db;
  final String scope;

  Future<Map<String, SeanceVenue>> all() async => {
        for (final row in await db.getSettingsForScope(scope).get())
          if (SeanceVenue.values.asNameMap()[row.value] case final venue?)
            row.key: venue
      };

  /// [venue] null : le lieu redevient celui qu'on devine.
  Future<void> set(String key, SeanceVenue? venue) => venue == null
      ? db.deleteSetting(key, scope: scope)
      : db.setSetting(key, venue.name, scope: scope);
}

final seanceVenueStoreProvider = Provider.autoDispose<SeanceVenueStore?>((ref) {
  final scope = ref.watch(letterboxdScopeProvider);
  return scope == null
      ? null
      : SeanceVenueStore(ref.watch(appDatabaseProvider),
          scope.replaceFirst('letterboxd:', 'kinos:'));
});

/// Les séances dont le ticket montre son verso ; les autres montrent le
/// recto, l'affiche (par défaut). Le temps de la session seulement.
final flippedSeancesProvider = StateProvider<Set<String>>((ref) => const {});

final seanceVenuesProvider =
    FutureProvider.autoDispose<Map<String, SeanceVenue>>((ref) async =>
        await ref.watch(seanceVenueStoreProvider)?.all() ?? const {});

/// Ses propres critiques Letterboxd, par film TMDB.
final myLetterboxdReviewsProvider =
    FutureProvider.autoDispose<Map<int, LetterboxdReview>>((ref) async {
  final store = ref.watch(letterboxdFriendsStoreProvider);
  final account = await ref.watch(letterboxdFriendsAccountProvider.future);
  if (store == null || account == null) return const {};
  final index = await ref.watch(letterboxdReviewsIndexProvider.future);
  final reviews = <int, LetterboxdReview>{};
  for (final MapEntry(key: tmdb, value: slug)
      in (await store.slugs()).entries) {
    if (index[slug]?[account.username] case final review?) {
      reviews[tmdb] = review;
    }
  }
  return reviews;
});

/// Ce que TMDB (par Seerr) dit d'un film hors de la maison : sa sortie en
/// salle en France, son affiche et son image de fond.
class SeanceFilm {
  const SeanceFilm({this.release, this.poster, this.backdrop});
  final DateTime? release;
  final String? poster;
  final String? backdrop;
}

/// La sortie en salle française (TMDB : type 3, sinon 2 limitée), sinon la
/// première sortie du film.
DateTime? frenchRelease(Map<String, dynamic> json) {
  final results = (json['releases'] as Map?)?['results'];
  if (results is List) {
    final fr = results
        .whereType<Map>()
        .where((r) => r['iso_3166_1'] == 'FR')
        .expand((r) => (r['release_dates'] as List?) ?? const [])
        .whereType<Map>()
        .toList();
    for (final type in const [3, 2, 1]) {
      final dates = [
        for (final d in fr)
          if (d['type'] == type)
            if (DateTime.tryParse('${d['release_date']}') case final at?) at
      ]..sort();
      if (dates.isNotEmpty) return dates.first.toLocal();
    }
  }
  return DateTime.tryParse('${json['releaseDate']}');
}

final seanceFilmProvider =
    FutureProvider.autoDispose.family<SeanceFilm?, int>((ref, tmdbId) async {
  final configured = ref.watch(
      userProvider.select((u) => u?.seerrCredentials?.isConfigured ?? false));
  if (!configured) return null;
  final response =
      await ref.read(seerrApiProvider).movieDetails(tmdbId: tmdbId);
  final body = response.bodyString;
  if (!response.isSuccessful || body.isEmpty) return null;
  final json = jsonDecode(body);
  if (json is! Map<String, dynamic>) return null;
  String? image(String key, String size) {
    final path = json[key];
    return path is String && path.isNotEmpty
        ? 'https://image.tmdb.org/t/p/$size$path'
        : null;
  }

  ref.keepAlive();
  return SeanceFilm(
      release: frenchRelease(json),
      poster: image('posterPath', 'w500'),
      backdrop: image('backdropPath', 'w1280'));
});

/// La fiche Jellyfin d'une séance que la page n'a pas déjà (les épisodes).
final seanceItemProvider =
    FutureProvider.autoDispose.family<ItemBaseModel?, String>((ref, id) async {
  final response =
      await ref.read(jellyApiProvider).usersUserIdItemsItemIdGet(itemId: id);
  final item = response.body;
  if (item != null) ref.keepAlive();
  return item;
});

/// Les autres affiches et images de fond d'un film de la bibliothèque,
/// celles que Jellyfin propose (TMDB) : de quoi choisir au partage.
/// Vide si le serveur les refuse (réservées aux administrateurs).
final seanceRemoteImagesProvider = FutureProvider.autoDispose
    .family<({List<String> posters, List<String> backdrops}), String>(
        (ref, id) async {
  final api = ref.read(jellyApiProvider).api;
  Future<List<String>> images(ItemsItemIdRemoteImagesGetType type) async {
    try {
      final response = await api.itemsItemIdRemoteImagesGet(
          itemId: id,
          type: type,
          limit: AppHistoryLayout.remoteImages,
          includeAllLanguages: true);
      return [
        for (final image in response.body?.images ?? const [])
          if (image.url case final url?)
            // Une taille d'écran plutôt que l'originale.
            url.replaceFirst('/t/p/original/', '/t/p/w780/'),
      ];
    } catch (_) {
      return const [];
    }
  }

  final result = (
    posters: await images(ItemsItemIdRemoteImagesGetType.primary),
    backdrops: await images(ItemsItemIdRemoteImagesGetType.backdrop),
  );
  ref.keepAlive();
  return result;
});

/// Les films de la bibliothèque par identifiant TMDB (index local) : une
/// séance venue de Letterboxd seul retrouve ainsi le film du serveur, ses
/// affiches et ses images.
final libraryFilmsByTmdbProvider =
    Provider.autoDispose<Map<int, ItemBaseModel>>((ref) {
  final items = ref.watch(libraryIndexProvider).valueOrNull ?? const [];
  return {
    for (final item in items)
      if (item is MovieModel)
        if (item.providerIds?.entries
                .where((e) => e.key.toLowerCase() == 'tmdb')
                .map((e) => int.tryParse('${e.value}'))
                .firstOrNull
            case final tmdb?)
          tmdb: item,
  };
});

/// Les couleurs de l'image d'un ticket, là où elles se trouvent : le haut
/// et le bas de l'affiche (cf. [pageMeshZones]).
final seanceZonesProvider = FutureProvider.autoDispose
    .family<List<MeshZone>, ({String id, ImageProvider image})>((ref, key) =>
        ref
            .read(paletteServiceProvider)
            .zonesFor(itemId: key.id, image: key.image, page: true));

/// La teinte d'un ticket, tirée de son image.
final seanceTintProvider = FutureProvider.autoDispose
    .family<Color, ({String id, ImageProvider image})>((ref, key) async =>
        (await ref
                .read(paletteServiceProvider)
                .forItem(itemId: key.id, image: key.image))
            .tint);
