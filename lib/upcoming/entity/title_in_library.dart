import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/items/series_model.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/profiles/servers/server_item_resolver.dart'
    show openLibraryProvider;
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/library_index/library_index_provider.dart';

/// Un titre de TMDB : un film et une série peuvent porter le même numéro.
typedef TmdbTitle = ({bool movie, int id});

/// Les titres du serveur ouvert, par leur identifiant TMDB. Seerr ne suffit
/// pas : il ne donne pas toujours l'identifiant Jellyfin d'un titre
/// disponible, et ce qu'il donne ne vaut rien sur un autre serveur.
final libraryByTmdbProvider =
    Provider.autoDispose<Map<TmdbTitle, ItemBaseModel>>((ref) {
  final titles = <TmdbTitle, ItemBaseModel>{};
  for (final item in ref.watch(openLibraryProvider)) {
    final id = int.tryParse(item.overview.tmdbId ?? '');
    if (id == null || (item is! MovieModel && item is! SeriesModel)) continue;
    titles.putIfAbsent((movie: item is MovieModel, id: id), () => item);
  }
  return titles;
});

/// Vrai si l'identifiant Jellyfin donné par Seerr peut valoir sur le serveur
/// ouvert : jamais sur Plex.
final seerrIdsAreLocalProvider = Provider.autoDispose<bool>((ref) =>
    !isPlexServer(
        ref.watch(userProvider.select((u) => u?.credentials.serverId))));

/// Le titre sur le serveur ouvert, ou null. Attend l'index s'il se charge
/// encore, sans jamais retenir le clic longtemps.
Future<ItemBaseModel?> findInLibrary(
    ProviderContainer container, TmdbTitle title) async {
  final titles = container.listen(libraryByTmdbProvider, (_, __) {});
  try {
    if (titles.read().isEmpty) {
      await container
          .read(libraryIndexProvider.future)
          .timeout(const Duration(seconds: 3));
    }
    return titles.read()[title];
  } catch (_) {
    // Index injoignable : l'identifiant de Seerr, s'il y en a un.
    return null;
  } finally {
    titles.close();
  }
}
