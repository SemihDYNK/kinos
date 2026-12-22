import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/playback/direct_playback_model.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_connection.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';

/// Ce que Plex laisse faire au compte sur un serveur.
enum PlexAccess {
  ok(''),

  /// Kinos n'est plus autorisé sur le compte.
  reconnect('Plex ne reconnaît plus Kinos : reconnectez-vous.'),

  /// Le compte marche, mais le serveur n'y est plus.
  removed("Ce serveur n'est plus partagé avec vous."),

  /// Le serveur s'ouvre, ses films non.
  remotePass('Plex demande un Plex Pass pour regarder à distance sur ce '
      'serveur. Le Pass du propriétaire suffit.');

  const PlexAccess(this.message);
  final String message;
}

final plexAccessProvider =
    StateProvider.family<PlexAccess, String>((ref, serverId) => PlexAccess.ok);

/// Cherche pourquoi le serveur d'un compte refuse son jeton : le compte
/// lui-même, ou le partage. Un jeton renouvelé par Plex est repris sans rien
/// demander.
final plexAccessCheckProvider = Provider(PlexAccessCheck.new);

class PlexAccessCheck {
  PlexAccessCheck(this.ref);
  final Ref ref;

  final _running = <String>{};
  final _refused = <(String, String)>{};

  /// Une réponse du serveur : son jeton est accepté, ou non.
  void answered(AccountModel account, bool accepted) {
    if (!accepted) return unawaited(refused(account));
    final access =
        ref.read(plexAccessProvider(account.credentials.serverId).notifier);
    if (access.state == PlexAccess.reconnect ||
        access.state == PlexAccess.removed) {
      access.state = PlexAccess.ok;
    }
  }

  /// Le fichier d'un film s'ouvre, ou Plex le refuse.
  void file(AccountModel account, bool allowed) => ref
      .read(plexAccessProvider(account.credentials.serverId).notifier)
      .state = allowed ? PlexAccess.ok : PlexAccess.remotePass;

  Future<void> refused(AccountModel account) async {
    final AccountModel(:credentials) = account;
    final serverId = credentials.serverId;
    // Toutes les demandes en cours échouent ensemble : une question suffit.
    if (!_running.add(serverId)) return;
    try {
      final access = await _find(account);
      if (access != null) {
        ref.read(plexAccessProvider(serverId).notifier).state = access;
      }
    } finally {
      _running.remove(serverId);
    }
  }

  Future<PlexAccess?> _find(AccountModel account) async {
    final key = (account.credentials.serverId, account.credentials.token);
    try {
      return switch (await renewPlexServer(ref, account)) {
        PlexRenewal.noAccount => PlexAccess.reconnect,
        PlexRenewal.notShared => PlexAccess.removed,
        // Le même jeton, refusé une deuxième fois : en redemander un ne
        // changera rien.
        PlexRenewal.sameToken when !_refused.add(key) => PlexAccess.reconnect,
        PlexRenewal.sameToken || PlexRenewal.renewed => null,
      };
    } on PlexUnauthorized {
      return PlexAccess.reconnect;
    } on Exception {
      // plex.tv ne répond pas : on n'en conclut rien.
      return null;
    }
  }
}

/// Remet un serveur à son compte après un nouvel accord sur plex.tv.
final plexReconnectProvider = Provider<
    Future<bool> Function(AccountModel,
        {required PlexAccount owner,
        required PlexServer server,
        required String deviceId})>((ref) =>
    (account, {required owner, required server, required deviceId}) async {
      final done = await reconnectPlexServer(ref, account,
          owner: owner, server: server, deviceId: deviceId);
      if (done) {
        ref
            .read(plexAccessProvider(account.credentials.serverId).notifier)
            .state = PlexAccess.ok;
      }
      return done;
    });

/// Que faire quand un film d'un serveur Plex n'arrive pas assez vite : son
/// fichier d'origine peut être trop lourd pour la connexion.
final slowConnectionHintProvider = Provider<String?>((ref) {
  final plex = isPlexServer(
      ref.watch(userProvider.select((user) => user?.credentials.serverId)));
  return plex && ref.watch(playBackModel) is DirectPlaybackModel
      ? 'Connexion lente : baissez la qualité dans le menu des trois points.'
      : null;
});

/// Le message à montrer quand un titre du serveur ouvert ne se lance pas, ou
/// null pour le message habituel.
String? plexPlaybackRefusal(
    T Function<T>(ProviderListenable<T>) read, AccountModel? user) {
  final serverId = user?.credentials.serverId;
  if (serverId == null || !isPlexServer(serverId)) return null;
  final access = read(plexAccessProvider(serverId));
  return access == PlexAccess.ok ? null : access.message;
}
