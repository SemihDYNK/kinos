import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/letterboxd/letterboxd_import_controller.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/providers/recommendation_providers.dart';
import 'package:kinos/recommendations/seerr/discovery_cache.dart';
import 'package:kinos/recommendations/seerr/discovery_providers.dart';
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
    .family<SeasonRow, ({Season season, String language})>((ref, key) {
  // Toutes les dépendances d'abord, avant le moindre travail asynchrone :
  // la rangée se recalcule quand l'une d'elles change.
  final (userId, serverId, credentials) = ref.watch(userProvider
      .select((u) => (u?.id, u?.credentials.serverId, u?.seerrCredentials)));
  if (userId == null) return const Stream.empty();
  final canRequest = credentials?.isConfigured == true;
  final unwatchedFuture = ref.watch(unwatchedLibraryProvider.future);
  final playedFuture = ref.watch(playedItemsProvider.future);
  // Les titres demandés pendant la session, depuis leur fiche Seerr.
  final requested = credentials == null
      ? const <String>{}
      : ref.watch(discoveryRequestedProvider(discoveryAccountScope(
          serverId ?? '', userId, credentials.serverUrl)));
  bool pending(SeasonRequest film) =>
      !requested.contains('tmdb:movie:${film.tmdbId}');
  final db = ref.read(appDatabaseProvider);

  final controller = StreamController<SeasonRow>();
  var active = true;
  ref.onDispose(() {
    active = false;
    controller.close();
  });

  Future<void> run() async {
    final scope = 'season:$serverId:$userId';
    final cache = DiscoveryCache(db, scope, _requestsKept);
    final fresh = DiscoveryCache(db, scope, _requestsMaxAge);
    final requestsKey = 'requests:${key.season.name}:${key.language}:'
        '${credentials?.serverUrl}';
    var requests = canRequest
        ? decodeSeasonRequests(await cache.read(requestsKey))
        : <SeasonRequest>[];
    if (!requests.every(pending)) {
      requests = requests.where(pending).toList();
      // Retirés aussi du disque, pour le prochain lancement. Une copie trop
      // ancienne sera de toute façon remplacée plus bas.
      if (await fresh.read(requestsKey) != null) {
        await cache.write(requestsKey, encodeSeasonRequests(requests));
      }
    }

    final all = [...await unwatchedFuture, ...await playedFuture];
    if (!active) return;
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
    controller.add(row());

    if (!canRequest || await fresh.read(requestsKey) != null) return;
    final client = letterboxdDiscoveryClient(credentials);
    if (client == null) return;
    try {
      requests = (await seasonRequests(client, key.season,
              owned: owned, language: key.language, now: now))
          .where(pending)
          .toList();
      if (!active) return;
      await cache.write(requestsKey, encodeSeasonRequests(requests));
      if (active) controller.add(row());
    } catch (_) {
      // Seerr injoignable : les demandes gardées restent affichées.
    } finally {
      client.close();
    }
  }

  run().catchError((Object error, StackTrace stack) {
    if (active) controller.addError(error, stack);
  });
  return controller.stream;
});
