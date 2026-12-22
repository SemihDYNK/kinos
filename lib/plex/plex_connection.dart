import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/credentials_model.dart';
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
  final server = _serverOf(account, servers);
  if (server == null) return null;
  final routes = await choosePlexAddress(server,
      identityOf: ref.read(plexIdentityProvider));
  if (routes == null) return null;
  await _save(
      ref,
      account,
      (credentials) => credentials.copyWith(
          url: routes.url, localUrl: routes.localUrl, token: server.token));
  return routes;
}

PlexServer? _serverOf(AccountModel account, List<PlexServer> servers) {
  final machineId = plexMachineId(account.credentials.serverId);
  return servers.where((s) => s.machineId == machineId).firstOrNull;
}

/// Ce que plex.tv dit d'un serveur dont le jeton est refusé.
enum PlexRenewal { noAccount, notShared, sameToken, renewed }

/// Redemande à plex.tv le jeton du serveur de [account], et le retient s'il a
/// changé. Lève [PlexUnauthorized] si le compte est refusé aussi.
Future<PlexRenewal> renewPlexServer(Ref ref, AccountModel account) async {
  final credentials = account.credentials;
  final token = await ref
      .read(sharedUtilityProvider)
      .secureCredentials
      .readPlexAccountToken(credentials.serverId, account.id);
  if (token == null || token.isEmpty) return PlexRenewal.noAccount;
  final server = _serverOf(account,
      await ref.read(plexAuthProvider)(credentials.deviceId).servers(token));
  if (server == null) return PlexRenewal.notShared;
  if (server.token == credentials.token) return PlexRenewal.sameToken;
  await _save(
      ref, account, (credentials) => credentials.copyWith(token: server.token));
  return PlexRenewal.renewed;
}

/// Remet [server] à [account] après un nouvel accord sur plex.tv, donné à
/// l'appareil [deviceId]. Faux si aucune adresse ne répond.
Future<bool> reconnectPlexServer(Ref ref, AccountModel account,
    {required PlexAccount owner,
    required PlexServer server,
    required String deviceId}) async {
  final routes = await choosePlexAddress(server,
      identityOf: ref.read(plexIdentityProvider));
  if (routes == null) return false;
  await ref.read(sharedUtilityProvider).secureCredentials.savePlexAccountToken(
      account.credentials.serverId, account.id, owner.token);
  await _save(
      ref,
      account,
      (credentials) => credentials.copyWith(
          url: routes.url,
          localUrl: routes.localUrl,
          token: server.token,
          deviceId: deviceId));
  return true;
}

Future<void> _save(Ref ref, AccountModel account,
    CredentialsModel Function(CredentialsModel) change) async {
  AccountModel moved(AccountModel old) =>
      old.copyWith(credentials: change(old.credentials));
  await ref.read(sharedUtilityProvider).updateAccounts((saved) => [
        for (final other in saved)
          other.sameIdentity(account) ? moved(other) : other
      ]);
  final open = ref.read(userProvider);
  if (open != null && open.sameIdentity(account)) {
    ref.read(userProvider.notifier).updateUser(moved(open));
  }
}
