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
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/items/season_model.dart';
import 'package:kinos/models/items/series_model.dart';
import 'package:kinos/recommendations/library_index/library_index_provider.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/seerr_api_provider.dart';
import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/services/tmdb_key_store.dart';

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

/// L'affiche choisie pour une séance et son cadrage : le ticket de la
/// bande, de la fiche et du partage montrent la même.
typedef SeanceLook = ({String? poster, Alignment frame});

/// Les affiches choisies au partage (clé de la séance → chemin de l'image
/// et cadrage), dans la table `Settings` comme le lieu.
class SeanceLookStore {
  SeanceLookStore(this.db, String profileScope)
      : scope = '$profileScope:look:v1';
  final AppDatabase db;
  final String scope;

  Future<Map<String, SeanceLook>> all() async => {
        for (final row in await db.getSettingsForScope(scope).get())
          if (_parse(row.value) case final look?) row.key: look
      };

  static SeanceLook? _parse(String value) {
    final parts = value.split('\n');
    if (parts.length != 3) return null;
    return (
      poster: parts[0].isEmpty ? null : parts[0],
      frame: Alignment(
          double.tryParse(parts[1]) ?? 0, double.tryParse(parts[2]) ?? 0),
    );
  }

  /// Ni affiche ni cadrage à retenir : la séance revient au défaut.
  Future<void> set(String key, SeanceLook look) =>
      look.poster == null && look.frame == Alignment.center
          ? db.deleteSetting(key, scope: scope)
          : db.setSetting(
              key, '${look.poster ?? ''}\n${look.frame.x}\n${look.frame.y}',
              scope: scope);
}

final seanceLookStoreProvider = Provider.autoDispose<SeanceLookStore?>((ref) {
  final scope = ref.watch(letterboxdScopeProvider);
  return scope == null
      ? null
      : SeanceLookStore(ref.watch(appDatabaseProvider),
          scope.replaceFirst('letterboxd:', 'kinos:'));
});

final seanceLooksProvider = FutureProvider.autoDispose<Map<String, SeanceLook>>(
    (ref) async => await ref.watch(seanceLookStoreProvider)?.all() ?? const {});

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
  const SeanceFilm({this.release, this.poster, this.backdrop, this.runtime});
  final DateTime? release;

  /// En minutes.
  final int? runtime;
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
      backdrop: image('backdropPath', 'w1280'),
      runtime: switch (json['runtime']) {
        final int minutes when minutes > 0 => minutes,
        _ => null,
      });
});

/// Les affiches et images de fond d'un film hors de la bibliothèque, par
/// l'API de TMDB, avec la clé facultative de l'utilisateur : vide sans clé.
/// Le français et l'anglais d'abord, puis les images sans texte.
final seanceTmdbImagesProvider = FutureProvider.autoDispose
    .family<({List<String> posters, List<String> backdrops}), int>(
        (ref, tmdbId) async {
  const none = (posters: <String>[], backdrops: <String>[]);
  final key = await ref.watch(tmdbApiKeyProvider.future);
  if (key == null) return none;
  try {
    final response = await tmdbGet(
        key, '/movie/$tmdbId/images', {'include_image_language': 'fr,en,null'});
    if (response.statusCode != 200) return none;
    final json = jsonDecode(response.body);
    if (json is! Map<String, dynamic>) return none;
    List<String> paths(String field, String size) => [
          for (final image in (json[field] as List? ?? const [])
              .take(AppHistoryLayout.remoteImages * 2))
            if (image is Map && image['file_path'] is String)
              'https://image.tmdb.org/t/p/$size${image['file_path']}',
        ];
    ref.keepAlive();
    return (
      posters: paths('posters', 'w780'),
      backdrops: paths('backdrops', 'w1280')
    );
  } catch (_) {
    return none;
  }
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

/// Ce qu'il faut savoir de la fin d'une série terminée : son dernier
/// épisode, et l'affiche de chaque saison (le recto du ticket de ce
/// dernier épisode). Null si la série continue. Une fois par série.
class SeriesFinale {
  const SeriesFinale(
      {required this.season,
      required this.episode,
      required this.posters,
      required this.ratingIdentity});
  final int season;
  final int episode;
  final List<ImageData> posters;

  /// L'identité de la note de la série entière (celle de sa fiche).
  final String ratingIdentity;
}

final seriesFinaleProvider = FutureProvider.autoDispose
    .family<SeriesFinale?, String>((ref, seriesId) async {
  final api = ref.read(jellyApiProvider);
  final series = (await api.usersUserIdItemsItemIdGet(itemId: seriesId)).body;
  if (series is! SeriesModel || series.status.toLowerCase() != 'ended') {
    if (series != null) ref.keepAlive();
    return null;
  }
  final episodes = (await api.showsSeriesIdEpisodesGet(
              seriesId: seriesId, enableUserData: false))
          .body
          ?.items ??
      const [];
  (int, int)? last;
  for (final e in episodes) {
    final season = e.parentIndexNumber ?? 0, index = e.indexNumber ?? 0;
    if (season <= 0) continue;
    if (last == null || (season, index).compareTo(last) > 0) {
      last = (season, index);
    }
  }
  if (last == null) return null;
  final seasons = (await api.showsSeriesIdSeasonsGet(
              seriesId: seriesId, enableUserData: false))
          .body
          ?.items ??
      const [];
  final posters = [
    for (final dto
        in seasons.where((s) => (s.indexNumber ?? 0) > 0).toList()
          ..sort((a, b) => (a.indexNumber ?? 0).compareTo(b.indexNumber ?? 0)))
      SeasonModel.fromBaseDto(dto, ref).images?.primary,
  ].nonNulls.toList();
  ref.keepAlive();
  return SeriesFinale(
      season: last.$1,
      episode: last.$2,
      posters: posters,
      ratingIdentity: ratingIdentity(
          movie: false, tmdbId: series.overview.tmdbId, jellyfinId: seriesId));
});

extension on (int, int) {
  int compareTo((int, int) other) =>
      $1 != other.$1 ? $1.compareTo(other.$1) : $2.compareTo(other.$2);
}
