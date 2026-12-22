import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/providers/user_provider.dart';

/// Ce que le serveur ouvert sait faire. Ce qu'il ne sait pas faire n'est pas
/// montré, jamais grisé.
class ServerCapabilities {
  const ServerCapabilities._(bool all,
      {this.owner = false, this.deletes = false})
      : favourites = all,
        downloads = all,
        playlists = all,
        remoteSubtitles = all,
        subtitleSync = all,
        editing = all || owner,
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

  /// Le compte possède ce serveur Plex : il peut en modifier les titres. Sur
  /// Jellyfin, ce sont les droits du compte qui le disent.
  final bool owner;

  /// Ce serveur Plex laisse son propriétaire supprimer des fichiers. Sur
  /// Jellyfin, chaque titre le dit.
  final bool deletes;

  static const jellyfin = ServerCapabilities._(true);
  static const plex = ServerCapabilities._(false);
  static const plexOwner = ServerCapabilities._(false, owner: true);
  static const plexOwnerDeleting =
      ServerCapabilities._(false, owner: true, deletes: true);
}

final serverCapabilitiesProvider = Provider<ServerCapabilities>((ref) {
  final (serverId, owner, deletes) = ref.watch(userProvider.select((user) => (
        user?.credentials.serverId,
        user?.policy?.enableCollectionManagement ?? false,
        user?.policy?.enableContentDeletion ?? false,
      )));
  if (!isPlexServer(serverId)) return ServerCapabilities.jellyfin;
  // Écrits par le traducteur, qui le demande au serveur (`PlexEditing.rights`).
  if (!owner) return ServerCapabilities.plex;
  return deletes
      ? ServerCapabilities.plexOwnerDeleting
      : ServerCapabilities.plexOwner;
});
