import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:kinos/models/account_model.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';

/// Où joindre un serveur : [url] de partout, [localUrl] à la maison.
typedef PlexRoutes = ({String url, String? localUrl});

/// Le `machineIdentifier` derrière une adresse, sans donner de jeton. Null si
/// rien n'y répond.
Future<String?> plexIdentity(Uri address,
    {http.Client? client, Duration limit = const Duration(seconds: 6)}) async {
  final path = address.path.endsWith('/')
      ? address.path.substring(0, address.path.length - 1)
      : address.path;
  final uri = address.replace(path: '$path/identity');
  const headers = {'Accept': 'application/json'};
  try {
    final response = await (client?.get(uri, headers: headers) ??
            http.get(uri, headers: headers))
        .timeout(limit);
    if (response.statusCode != 200) return null;
    return switch (jsonDecode(response.body)) {
      {'MediaContainer': {'machineIdentifier': final String id}} => id,
      _ => null,
    };
  } catch (_) {
    return null;
  }
}

/// Le `machineIdentifier` derrière une adresse ; remplacé dans les tests.
final plexIdentityProvider = Provider<Future<String?> Function(Uri)>(
    (ref) => (address) => plexIdentity(address));

/// Essaie toutes les adresses de [server] à la fois : Plex en annonce
/// d'injoignables. Null si aucune ne répond en [limit].
Future<PlexRoutes?> choosePlexAddress(PlexServer server,
    {required Future<String?> Function(Uri address) identityOf,
    Duration limit = const Duration(seconds: 4)}) async {
  final answers = await Future.wait([
    for (final address in server.addresses)
      identityOf(address.uri)
          .timeout(limit, onTimeout: () => null)
          .then((id) => id == server.machineId, onError: (_) => false)
  ]);
  String? first(bool Function(PlexAddress) wanted) {
    for (final (index, address) in server.addresses.indexed) {
      if (answers[index] && wanted(address)) return '${address.uri}';
    }
    return null;
  }

  final local = first((a) => a.local && !a.relay);
  final away = first((a) => !a.local && !a.relay) ?? first((a) => a.relay);
  if (away != null) return (url: away, localUrl: local);
  return local == null ? null : (url: local, localUrl: null);
}

/// Redemande à plex.tv où joindre le serveur d'un compte, et le retient.
/// Null si aucune adresse ne répond ; lève si plex.tv ne répond pas.
final plexAddressRefreshProvider =
    Provider<Future<PlexRoutes?> Function(AccountModel)>(
        (ref) => (account) => _refresh(ref, account));

Future<PlexRoutes?> _refresh(Ref ref, AccountModel account) async {
  final credentials = account.credentials;
  final accounts = ref.read(sharedUtilityProvider);
  final token = await accounts.secureCredentials
      .readPlexAccountToken(credentials.serverId, account.id);
  if (token == null || token.isEmpty) return null;
  final servers =
      await ref.read(plexAuthProvider)(credentials.deviceId).servers(token);
  final machineId = plexMachineId(credentials.serverId);
  final server = servers.where((s) => s.machineId == machineId).firstOrNull;
  if (server == null) return null;
  final routes = await choosePlexAddress(server,
      identityOf: ref.read(plexIdentityProvider));
  if (routes == null) return null;

  AccountModel moved(AccountModel old) => old.copyWith(
      credentials: old.credentials.copyWith(
          url: routes.url, localUrl: routes.localUrl, token: server.token));
  await accounts.updateAccounts((saved) => [
        for (final other in saved)
          other.sameIdentity(account) ? moved(other) : other
      ]);
  final open = ref.read(userProvider);
  if (open != null && open.sameIdentity(account)) {
    ref.read(userProvider.notifier).updateUser(moved(open));
  }
  return routes;
}
