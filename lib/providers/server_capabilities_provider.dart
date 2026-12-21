import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/providers/user_provider.dart';

/// Ce que le serveur ouvert sait faire. Ce qu'il ne sait pas faire n'est pas
/// montré, jamais grisé.
class ServerCapabilities {
  const ServerCapabilities._(bool all)
      : favourites = all,
        downloads = all,
        playlists = all,
        remoteSubtitles = all,
        subtitleSync = all,
        editing = all,
        quality = all,
        suggestions = all;

  /// Le cœur, son filtre, sa rangée et son tri.
  final bool favourites;

  /// Le téléchargement hors ligne.
  final bool downloads;
  final bool playlists;

  /// La recherche de sous-titres en ligne.
  final bool remoteSubtitles;

  /// Le recalage automatique, qui lit la piste chez le serveur. Le recalage à
  /// l'oreille se fait dans le lecteur et reste partout.
  final bool subtitleSync;

  /// Modifier une fiche, une collection, relire une bibliothèque.
  final bool editing;

  /// Le choix de la qualité dans le lecteur.
  final bool quality;

  /// Les suggestions que le serveur fait lui-même.
  final bool suggestions;

  static const jellyfin = ServerCapabilities._(true);
  static const plex = ServerCapabilities._(false);
}

final serverCapabilitiesProvider = Provider<ServerCapabilities>((ref) =>
    isPlexServer(ref.watch(
            userProvider.select((user) => user?.credentials.serverId)))
        ? ServerCapabilities.plex
        : ServerCapabilities.jellyfin);
