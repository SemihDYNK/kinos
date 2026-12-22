import 'package:auto_route/auto_route.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/routes/auto_router.gr.dart';

import '../upcoming_models.dart';
import 'entity_providers.dart';

/// Le studio ou la chaîne nommé [name] dans la fiche Seerr d'un titre. Le
/// serveur ne donne que son nom ; il vient de TMDB, comme cette fiche.
({UpcomingFollowKind kind, int id})? studioIn(
    Map<String, dynamic> details, String name) {
  final wanted = name.trim().toLowerCase();
  for (final (field, kind) in [
    ('networks', UpcomingFollowKind.network),
    ('productionCompanies', UpcomingFollowKind.company),
  ]) {
    final entries = details[field];
    if (entries is! List) continue;
    for (final entry in entries.whereType<Map>()) {
      final label = entry['name'], id = entry['id'];
      if (id is int &&
          label is String &&
          label.trim().toLowerCase() == wanted) {
        return (kind: kind, id: id);
      }
    }
  }
  return null;
}

/// Ouvre la page d'un studio depuis la fiche d'un titre. Sans Seerr, ou s'il
/// n'y est pas connu : ce que la bibliothèque range sous ce studio.
Future<void> openStudio(BuildContext context, WidgetRef ref, Studio studio,
    {required bool series, String? tmdbId}) async {
  final id = int.tryParse(tmdbId ?? '');
  final client = id == null ? null : ref.read(entityClientProvider)();
  ({UpcomingFollowKind kind, int id})? found;
  if (client != null) {
    try {
      final details = await client
          .get('${series ? 'tv' : 'movie'}/$id')
          .timeout(const Duration(seconds: 5));
      found = studioIn(details, studio.name);
    } catch (_) {
      // Seerr injoignable : la bibliothèque répond à sa place.
    } finally {
      client.close();
    }
  }
  if (!context.mounted) return;
  if (found == null) {
    await context.router
        .push(LibrarySearchRoute(recursive: true, studios: {studio: true}));
  } else {
    await context.router.push(
        EntityRoute(kind: found.kind.name, id: found.id, name: studio.name));
  }
}
