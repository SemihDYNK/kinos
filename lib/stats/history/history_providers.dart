import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart'
    show ItemsItemIdRemoteImagesGetType, PersonKind;
import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart';
import 'package:kinos/letterboxd/friends/letterboxd_reviews.dart';
import 'package:kinos/letterboxd/letterboxd_providers.dart'
    show letterboxdScopeProvider;
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/items/season_model.dart';
import 'package:kinos/models/items/series_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/seerr_api_provider.dart';
import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_item_resolver.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/services/tmdb_key_store.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';

import 'awards.dart';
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

/// Le format de projection choisi pour une séance (clé de la séance →
/// format), dans la table `Settings` comme le lieu.
class SeanceFormatStore {
  SeanceFormatStore(this.db, String profileScope)
      : scope = '$profileScope:format:v1';
  final AppDatabase db;
  final String scope;

  Future<Map<String, SeanceFormat>> all() async => {
        for (final row in await db.getSettingsForScope(scope).get())
          if (SeanceFormat.values.asNameMap()[row.value] case final f?)
            row.key: f
      };

  /// [format] null : la séance n'a pas de format.
  Future<void> set(String key, SeanceFormat? format) => format == null
      ? db.deleteSetting(key, scope: scope)
      : db.setSetting(key, format.name, scope: scope);
}

final seanceFormatStoreProvider =
    Provider.autoDispose<SeanceFormatStore?>((ref) {
  final scope = ref.watch(letterboxdScopeProvider);
  return scope == null
      ? null
      : SeanceFormatStore(ref.watch(appDatabaseProvider),
          scope.replaceFirst('letterboxd:', 'kinos:'));
});

final seanceFormatsProvider =
    FutureProvider.autoDispose<Map<String, SeanceFormat>>((ref) async =>
        await ref.watch(seanceFormatStoreProvider)?.all() ?? const {});

/// La citation posée sur l'affiche d'une séance et sa hauteur (clé de la
/// séance → citation), dans la table `Settings` comme le lieu.
class SeanceQuoteStore {
  SeanceQuoteStore(this.db, String profileScope)
      : scope = '$profileScope:quote:v1';
  final AppDatabase db;
  final String scope;

  Future<Map<String, SeanceQuote>> all() async => {
        for (final row in await db.getSettingsForScope(scope).get())
          if (_parse(row.value) case final quote?) row.key: quote
      };

  /// « y|x|taille|police », puis le texte (qui peut avoir ses retours à la
  /// ligne). L'ancienne forme, « y » seul, se lit encore.
  static SeanceQuote? _parse(String value) {
    final at = value.indexOf('\n');
    if (at < 0) return null;
    final text = value.substring(at + 1).trim();
    if (text.isEmpty) return null;
    final head = value.substring(0, at).split('|');
    double number(int i, double fallback) =>
        i < head.length ? double.tryParse(head[i]) ?? fallback : fallback;
    return SeanceQuote(
      text: text,
      y: number(0, .5).clamp(0.0, 1.0),
      x: number(1, 0).clamp(0.0, 1.0),
      size: number(2, 1).clamp(SeanceQuote.sizeMin, SeanceQuote.sizeMax),
      font: head.length > 3
          ? QuoteFont.values.asNameMap()[head[3]] ?? QuoteFont.inter
          : QuoteFont.inter,
    );
  }

  /// [quote] null ou vide : plus de citation.
  Future<void> set(String key, SeanceQuote? quote) =>
      quote == null || quote.text.trim().isEmpty
          ? db.deleteSetting(key, scope: scope)
          : db.setSetting(
              key,
              '${quote.y}|${quote.x}|${quote.size}|${quote.font.name}'
              '\n${quote.text.trim()}',
              scope: scope);
}

final seanceQuoteStoreProvider = Provider.autoDispose<SeanceQuoteStore?>((ref) {
  final scope = ref.watch(letterboxdScopeProvider);
  return scope == null
      ? null
      : SeanceQuoteStore(ref.watch(appDatabaseProvider),
          scope.replaceFirst('letterboxd:', 'kinos:'));
});

final seanceQuotesProvider =
    FutureProvider.autoDispose<Map<String, SeanceQuote>>((ref) async =>
        await ref.watch(seanceQuoteStoreProvider)?.all() ?? const {});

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
  // Un même identifiant peut désigner un autre titre sur un autre serveur.
  ref.watch(serverSessionProvider);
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
  ref.watch(serverSessionProvider);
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
  final items = ref.watch(openLibraryProvider);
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

/// Un dernier épisode de saison, avec ce que le ticket en montre.
class SeasonEnd {
  const SeasonEnd(
      {required this.season, required this.episode, required this.episodes});
  final int season;
  final int episode;

  /// Le nombre d'épisodes de la saison.
  final int episodes;
}

/// Ce qu'il faut savoir des fins d'une série : le dernier épisode de chaque
/// saison finie (le ticket « Fin de saison »), et celui de la dernière
/// saison d'une série terminée (« Fin de série »). Une fois par série.
class SeriesEnds {
  const SeriesEnds(
      {required this.ends,
      required this.ended,
      required this.posters,
      required this.seasonIds,
      required this.tmdbId,
      required this.seasons,
      required this.episodes,
      required this.span,
      required this.studios,
      required this.cast,
      required this.ratingIdentity,
      this.awards = const []});

  /// Les Emmy de la série, saison par saison.
  final List<Award> awards;

  /// Les saisons finies, par numéro.
  final Map<int, SeasonEnd> ends;

  /// Jellyfin donne la série pour terminée.
  final bool ended;

  /// L'affiche de chaque saison, par numéro.
  final Map<int, ImageData> posters;

  /// L'identifiant Jellyfin de chaque saison, et celui de la série chez TMDB
  /// (de quoi proposer d'autres affiches de saison).
  final Map<int, String> seasonIds;
  final int? tmdbId;

  /// Le nombre de saisons, et d'épisodes en tout.
  final int seasons;
  final int episodes;

  /// « 2008 – 2013 », si les années sont connues.
  final String? span;
  final List<String> studios;
  final List<String> cast;

  /// L'identité de la note de la série entière (celle de sa fiche).
  final String ratingIdentity;

  /// Le dernier épisode de la dernière saison, pour « Fin de série ».
  int get lastSeason => ends.keys.fold(0, math.max);

  /// La fin de saison de cet épisode, si c'en est une.
  SeasonEnd? endOf(int? season, int? episode) {
    final end = season == null ? null : ends[season];
    return end != null && end.episode == episode ? end : null;
  }

  /// C'est la fin de la série, pas seulement d'une saison.
  bool isFinale(SeasonEnd end) => ended && end.season == seasons;
}

/// Après combien de jours le dernier épisode connu d'une série en cours
/// compte comme une fin de saison (sinon, chaque épisode hebdomadaire en
/// serait une).
const _seasonRestDays = 21;

/// Les affiches d'une saison au choix : celles que propose Jellyfin (TMDB),
/// puis celles de TMDB directement si l'utilisateur a mis sa clé.
final seasonPosterChoicesProvider = FutureProvider.autoDispose
    .family<List<String>, ({String seasonId, int? tmdbId, int season})>(
        (ref, key) async {
  final jellyfin =
      await ref.watch(seanceRemoteImagesProvider(key.seasonId).future);
  final urls = [...jellyfin.posters];
  final apiKey = await ref.watch(tmdbApiKeyProvider.future);
  if (apiKey != null && key.tmdbId != null) {
    try {
      final response = await tmdbGet(
          apiKey,
          '/tv/${key.tmdbId}/season/${key.season}/images',
          {'include_image_language': 'fr,en,null'});
      if (response.statusCode == 200) {
        final json = jsonDecode(response.body);
        if (json is Map<String, dynamic>) {
          for (final image in (json['posters'] as List? ?? const [])
              .take(AppHistoryLayout.remoteImages * 2)) {
            if (image is Map && image['file_path'] is String) {
              urls.add('https://image.tmdb.org/t/p/w780${image['file_path']}');
            }
          }
        }
      }
    } catch (_) {}
  }
  ref.keepAlive();
  return urls;
});

/// La clé, dans les affiches retenues, de l'affiche d'une saison : elle
/// vaut pour son ticket de fin de saison et pour la fin de série.
/// L'identifiant ne vaut que sur son serveur ([serverKey], vide pour celui
/// d'origine).
String seasonLookKey(String seriesId, int season, {String serverKey = ''}) =>
    'season:${serverKey.isEmpty ? '' : '$serverKey:'}$seriesId:$season';

final seriesEndsProvider = FutureProvider.autoDispose
    .family<SeriesEnds?, String>((ref, seriesId) async {
  ref.watch(serverSessionProvider);
  final api = ref.read(jellyApiProvider);
  final series = (await api.usersUserIdItemsItemIdGet(itemId: seriesId)).body;
  if (series is! SeriesModel) return null;
  final episodes = (await api.showsSeriesIdEpisodesGet(
              seriesId: seriesId, enableUserData: false))
          .body
          ?.items ??
      const [];
  // Par saison : son dernier épisode (numéro, date), et combien il y en a.
  final last = <int, (int, DateTime?)>{};
  final count = <int, int>{};
  DateTime? latest;
  for (final e in episodes) {
    final season = e.parentIndexNumber ?? 0, index = e.indexNumber ?? 0;
    if (season <= 0) continue;
    count[season] = (count[season] ?? 0) + 1;
    final at = e.premiereDate;
    if (at != null && (latest == null || at.isAfter(latest))) latest = at;
    final seen = last[season];
    if (seen == null || index > seen.$1) last[season] = (index, at);
  }
  if (last.isEmpty) return null;
  final ended = series.status.toLowerCase() == 'ended';
  final top = last.keys.fold(0, math.max);
  final now = DateTime.now();
  final ends = <int, SeasonEnd>{};
  for (final entry in last.entries) {
    // La dernière saison d'une série en cours : finie seulement si rien n'est
    // sorti depuis un moment.
    if (!ended && entry.key == top) {
      final at = entry.value.$2;
      if (at == null || now.difference(at).inDays < _seasonRestDays) continue;
    }
    ends[entry.key] = SeasonEnd(
        season: entry.key,
        episode: entry.value.$1,
        episodes: count[entry.key] ?? 0);
  }
  final seasons = (await api.showsSeriesIdSeasonsGet(
              seriesId: seriesId, enableUserData: false))
          .body
          ?.items ??
      const [];
  final posters = <int, ImageData>{
    for (final dto in seasons.where((s) => (s.indexNumber ?? 0) > 0))
      if (SeasonModel.fromBaseDto(dto, ref).images?.primary case final poster?)
        dto.indexNumber!: poster,
  };
  final first = series.overview.productionYear;
  final end = latest?.year;
  ref.keepAlive();
  return SeriesEnds(
      ends: ends,
      ended: ended,
      posters: posters,
      seasonIds: {
        for (final dto in seasons.where((s) => (s.indexNumber ?? 0) > 0))
          if (dto.id != null) dto.indexNumber!: dto.id!,
      },
      tmdbId: int.tryParse(series.overview.tmdbId ?? ''),
      seasons: top,
      episodes: count.values.fold(0, (a, b) => a + b),
      span: first == null
          ? null
          : (end == null || end == first ? '$first' : '$first – $end'),
      studios: [
        for (final studio in series.overview.studios.take(2)) studio.name
      ],
      cast: [
        for (final p in series.overview.people
            .where((p) => p.type == PersonKind.actor)
            .take(3))
          p.name,
      ],
      awards: emmyAwards(
          tmdbId: int.tryParse(series.overview.tmdbId ?? ''),
          title: series.name,
          since: first),
      ratingIdentity: ratingIdentity(
          movie: false,
          tmdbId: series.overview.tmdbId,
          jellyfinId: seriesId,
          serverKey: ref.read(activeServerKeyProvider)));
});
