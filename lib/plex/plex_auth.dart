import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/util/application_info.dart';

/// Une demande d'accord en cours sur plex.tv.
typedef PlexPin = ({int id, String code, Uri page, DateTime expiresAt});

typedef PlexAccount = ({String id, String name, String avatar, String token});

typedef PlexAddress = ({Uri uri, bool local, bool relay});

/// Un serveur que le compte peut ouvrir, avec le jeton propre à ce serveur.
typedef PlexServer = ({
  String machineId,
  String name,
  bool owned,
  String token,
  List<PlexAddress> addresses
});

/// Ce que Plex affiche de Kinos dans les appareils du compte.
final plexDeviceProvider = Provider<PlexDevice>((ref) {
  final app = ref.watch(applicationInfoProvider);
  return (
    name: 'Kinos',
    version: app.version,
    platform: app.platform.name,
  );
});

/// Le compte plex.tv, vu par l'appareil donné.
final plexAuthProvider = Provider<PlexAuth Function(String deviceId)>((ref) =>
    (deviceId) =>
        PlexAuth(deviceId: deviceId, device: ref.read(plexDeviceProvider)));

/// La connexion à plex.tv, dans le navigateur : Kinos ne voit jamais le mot
/// de passe.
class PlexAuth {
  PlexAuth({
    required this.deviceId,
    this.device,
    http.Client? client,
    this.wait = Future<void>.delayed,
    this.now = DateTime.now,
  }) : _client = client ?? http.Client();

  final String deviceId;
  final PlexDevice? device;
  final http.Client _client;
  final Future<void> Function(Duration) wait;
  final DateTime Function() now;

  static const _pause = Duration(seconds: 2);
  static const _limit = Duration(seconds: 15);

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.https('plex.tv', '/api/v2/$path', query);

  Future<Object?> _call(String method, String path,
      {String? token, Map<String, String>? query}) async {
    final request = http.Request(method, _uri(path, query))
      ..headers.addAll(plexHeaders(deviceId, token: token, device: device));
    final http.Response response;
    try {
      response = await http.Response.fromStream(await _client.send(request))
          .timeout(_limit);
    } on Exception {
      throw PlexUnreachable(path);
    }
    if (response.statusCode == 401) throw const PlexUnauthorized();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw PlexFailure(path, response.statusCode);
    }
    if (response.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw PlexFailure(path, response.statusCode);
    }
  }

  Future<PlexPin> start() async {
    final pin = await _call('POST', 'pins', query: {'strong': 'true'});
    if (pin
        case {
          'id': final int id,
          'code': final String code,
          'expiresIn': final int seconds
        }) {
      String part(String value) => Uri.encodeQueryComponent(value);
      return (
        id: id,
        code: code,
        page: Uri.parse('https://app.plex.tv/auth#?clientID=${part(deviceId)}'
            '&code=${part(code)}'
            '&${part('context[device][product]')}=${part(device?.name ?? 'Kinos')}'),
        expiresAt: now().add(Duration(seconds: seconds)),
      );
    }
    throw const PlexFailure('pins', 200);
  }

  /// Le jeton du compte, une fois l'accord donné. Null si [cancelled] rend
  /// vrai ou si la demande expire.
  Future<String?> waitForApproval(PlexPin pin,
      {required bool Function() cancelled}) async {
    while (true) {
      await wait(_pause);
      if (cancelled() || !now().isBefore(pin.expiresAt)) return null;
      try {
        final answer = await _call('GET', 'pins/${pin.id}');
        // Annulé pendant la réponse : l'accord ne compte plus.
        if (cancelled()) return null;
        if (answer case {'authToken': final String token}
            when token.isNotEmpty) {
          return token;
        }
      } on PlexUnreachable {
        // Une coupure passagère : la demande tient toujours.
      } on PlexFailure catch (error) {
        // Plex oublie une demande expirée.
        if (error.statusCode == 404) return null;
        if (error.statusCode < 500 && error.statusCode != 429) rethrow;
      }
    }
  }

  Future<PlexAccount> account(String token) async {
    final user = await _call('GET', 'user', token: token);
    if (user is! PlexJson || user['id'] == null) {
      throw const PlexFailure('user', 200);
    }
    final names = [user['title'], user['friendlyName'], user['username']]
        .whereType<String>()
        .where((name) => name.isNotEmpty);
    return (
      id: '${user['id']}',
      name: names.firstOrNull ?? 'Plex',
      avatar: user['thumb'] is String ? user['thumb'] as String : '',
      token: token,
    );
  }

  /// Les serveurs du compte, les siens et ceux qu'on partage avec lui.
  Future<List<PlexServer>> servers(String token) async {
    final devices = await _call('GET', 'resources', token: token, query: {
      'includeHttps': '1',
      'includeRelay': '1',
      'includeIPv6': '1',
    });
    if (devices is! List) throw const PlexFailure('resources', 200);
    return [
      for (final device in devices)
        if (device
            case {
              'provides': final String provides,
              'clientIdentifier': final String machineId,
              'accessToken': final String access,
              'connections': final List connections,
            })
          if (provides.split(',').contains('server') && access.isNotEmpty)
            (
              machineId: machineId,
              name: device['name'] is String ? device['name'] as String : '',
              owned: device['owned'] == true,
              token: access,
              addresses: [
                for (final connection in connections)
                  if (connection case {'uri': final String uri})
                    if (Uri.tryParse(uri) case final address?)
                      (
                        uri: address,
                        local: connection['local'] == true,
                        relay: connection['relay'] == true,
                      )
              ],
            )
    ];
  }

  /// Retire Kinos des appareils du compte.
  Future<void> signOut(String token) =>
      _call('DELETE', 'users/signout', token: token);
}
