import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/letterboxd/letterboxd_import_controller.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/providers/recommendation_providers.dart';
import 'package:kinos/recommendations/seerr/discovery_cache.dart';
import 'package:kinos/seasonal/season.dart';
import 'package:kinos/seasonal/season_requests.dart';

/// Le contenu de la rangée : les films de la bibliothèque, puis ceux à
/// demander.
typedef SeasonRow = ({
  List<ItemBaseModel> library,
  List<SeasonRequest> requests,
});

/// Les films à demander, gardés d'une session à l'autre.
const _requestsKept = Duration(days: 7);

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

/// La bibliothèque vient de l'index local, donc tout de suite ; les films à
/// demander de leur copie sur disque, rafraîchie une fois par jour.
final seasonRowProvider = StreamProvider.autoDispose
    .family<SeasonRow, ({Season season, String language})>((ref, key) async* {
  final account = ref.watch(userProvider
      .select((u) => (u?.id, u?.credentials.serverId, u?.seerrCredentials)));
  final (userId, serverId, credentials) = account;
  if (userId == null) return;
  final canRequest = credentials?.isConfigured == true;
  final unwatchedFuture = ref.watch(unwatchedLibraryProvider.future);
  final playedFuture = ref.watch(playedItemsProvider.future);

  final db = ref.read(appDatabaseProvider);
  final scope = 'season:$serverId:$userId';
  final cache = DiscoveryCache(db, scope, _requestsKept);
  final requestsKey =
      'requests:${key.season.name}:${key.language}:${credentials?.serverUrl}';
  var requests = canRequest
      ? decodeSeasonRequests(await cache.read(requestsKey))
      : <SeasonRequest>[];

  final all = [...await unwatchedFuture, ...await playedFuture];
  final now = DateTime.now();
  // Même ordre toute la journée.
  final items = seasonalItems(key.season, all,
      seed: now.year * 10000 + now.month * 100 + now.day);
  final owned = {
    for (final item in all)
      if (int.tryParse(item.overview.tmdbId ?? '') case final id?) id
  };
  SeasonRow row() => (
        library: items,
        requests: [...requests.where((f) => !owned.contains(f.tmdbId))],
      );
  yield row();

  final fresh = DiscoveryCache(db, scope, _requestsMaxAge);
  if (!canRequest || await fresh.read(requestsKey) != null) return;
  final client = letterboxdDiscoveryClient(credentials);
  if (client == null) return;
  try {
    requests = await seasonRequests(client, key.season,
        owned: owned, language: key.language, now: now);
    await cache.write(requestsKey, encodeSeasonRequests(requests));
    yield row();
  } catch (_) {
    // Seerr injoignable : les demandes gardées restent affichées.
  } finally {
    client.close();
  }
});
