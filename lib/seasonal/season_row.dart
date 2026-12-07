import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/letterboxd/letterboxd_import_controller.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/providers/recommendation_providers.dart';
import 'package:kinos/recommendations/seerr/discovery_cache.dart';
import 'package:kinos/seasonal/season.dart';
import 'package:kinos/seasonal/season_requests.dart';

/// Un film de la bibliothèque tel que gardé sur disque.
typedef CachedSeasonFilm = ({
  String id,
  String title,
  int? year,
  ImageData image,
});

/// Le contenu de la rangée. [library] est vide tant que seul le cache est
/// disponible : [cached] le remplace alors.
typedef SeasonRow = ({
  List<ItemBaseModel> library,
  List<CachedSeasonFilm> cached,
  List<SeasonRequest> requests,
});

/// La rangée gardée d'une session à l'autre.
const _rowMaxAge = Duration(days: 7);

/// Au-delà, Seerr est interrogé de nouveau (demandes faites entre-temps).
const _requestsMaxAge = Duration(days: 1);

Map<String, dynamic> encodeSeasonRequests(List<SeasonRequest> films) => {
      'films': [
        for (final f in films)
          {'id': f.tmdbId, 'title': f.title, 'year': f.year, 'p': f.posterPath}
      ]
    };

List<SeasonRequest> decodeSeasonRequests(Map<String, dynamic>? json) => [
      for (final f in (json?['films'] as List? ?? const []))
        (
          tmdbId: f['id'] as int,
          title: f['title'] as String,
          year: f['year'] as int?,
          posterPath: f['p'] as String?,
        )
    ];

Map<String, dynamic> _encodeLibrary(List<ItemBaseModel> items) => {
      'films': [
        for (final item in items)
          if (item.getPosters?.primary case final image?)
            {
              'id': item.id,
              'title': item.name,
              'year': item.overview.yearAired,
              'image': image.toMap(),
            }
      ]
    };

List<CachedSeasonFilm> _decodeLibrary(Map<String, dynamic>? json) => [
      for (final f in (json?['films'] as List? ?? const []))
        (
          id: f['id'] as String,
          title: f['title'] as String,
          year: f['year'] as int?,
          image: ImageData(
            path: f['image']['path'] as String,
            hash: f['image']['hash'] as String,
            key: f['image']['key'] as String,
          ),
        )
    ];

/// Montre d'abord ce qui est sur disque, puis le contenu à jour.
final seasonRowProvider = StreamProvider.autoDispose
    .family<SeasonRow, ({Season season, String language})>((ref, key) async* {
  final account = ref.watch(userProvider
      .select((u) => (u?.id, u?.credentials.serverId, u?.seerrCredentials)));
  final (userId, serverId, credentials) = account;
  if (userId == null) return;
  final canRequest = credentials?.isConfigured == true;
  final unwatchedFuture = ref.watch(unwatchedLibraryProvider.future);
  final playedFuture = ref.watch(playedItemsProvider.future);

  final cache = DiscoveryCache(
      ref.read(appDatabaseProvider), 'season:$serverId:$userId', _rowMaxAge);
  final name = '${key.season.name}:${key.language}';
  final requestsKey = 'requests:$name:${credentials?.serverUrl}';

  var requests = canRequest
      ? decodeSeasonRequests(await cache.read(requestsKey))
      : <SeasonRequest>[];
  final cached = _decodeLibrary(await cache.read('library:$name'));
  if (cached.isNotEmpty || requests.isNotEmpty) {
    yield (library: const [], cached: cached, requests: requests);
  }

  final all = [...await unwatchedFuture, ...await playedFuture];
  final now = DateTime.now();
  // Même ordre toute la journée : la rangée ne se remélange pas à l'arrivée
  // de la bibliothèque.
  final items = seasonalItems(key.season, all,
      seed: now.year * 10000 + now.month * 100 + now.day);
  final owned = {
    for (final item in all)
      if (int.tryParse(item.overview.tmdbId ?? '') case final id?) id
  };
  List<SeasonRequest> missing() =>
      [...requests.where((f) => !owned.contains(f.tmdbId))];
  yield (library: items, cached: const [], requests: missing());
  await cache.write('library:$name', _encodeLibrary(items));

  final fresh = DiscoveryCache(
      cache.db, cache.scope, _requestsMaxAge); // même table, âge plus court
  if (!canRequest || await fresh.read(requestsKey) != null) return;
  final client = letterboxdDiscoveryClient(credentials);
  if (client == null) return;
  try {
    requests = await seasonRequests(client, key.season,
        owned: owned, language: key.language, now: now);
    await cache.write(requestsKey, encodeSeasonRequests(requests));
    yield (library: items, cached: const [], requests: missing());
  } catch (_) {
    // Seerr injoignable : les demandes gardées restent affichées.
  } finally {
    client.close();
  }
});
