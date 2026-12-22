import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:kinos/util/request_pacing.dart';

typedef PlexJson = Map<String, dynamic>;

/// Une demande de Kinos que Plex ne sait pas rendre, ou pas encore traduite.
/// Levée au lieu d'une réponse vide, qui passerait pour une bibliothèque vide.
class PlexUnsupported implements Exception {
  const PlexUnsupported(this.request);
  final String request;
  @override
  String toString() => 'Non traduit pour Plex : $request';
}

/// Le jeton est refusé.
class PlexUnauthorized implements Exception {
  const PlexUnauthorized();
  @override
  String toString() => 'Jeton Plex refusé';
}

/// Plex a répondu par une erreur. Ni l'adresse ni le jeton n'y figurent.
class PlexFailure implements Exception {
  const PlexFailure(this.path, this.statusCode);
  final String path;
  final int statusCode;
  @override
  String toString() => 'Plex : $statusCode pour $path';
}

/// Pas de réponse : réseau coupé, serveur éteint ou muet.
class PlexUnreachable implements IOException {
  const PlexUnreachable(this.path);
  final String path;
  @override
  String toString() => 'Plex ne répond pas pour $path';
}

/// Ce que Plex affiche dans la liste des appareils du compte.
typedef PlexDevice = ({String name, String version, String platform});

Map<String, String> plexHeaders(String deviceId,
        {String? token, PlexDevice? device}) =>
    {
      'Accept': 'application/json',
      'X-Plex-Client-Identifier': deviceId,
      'X-Plex-Product': device?.name ?? 'Kinos',
      'X-Plex-Version': device?.version ?? '1',
      'X-Plex-Platform': device?.platform ?? Platform.operatingSystem,
      'X-Plex-Device-Name': device?.name ?? 'Kinos',
      if (token != null && token.isNotEmpty) 'X-Plex-Token': token,
    };

/// Une file par serveur : l'un, lent, ne retarde pas l'autre.
final plexGateProvider =
    Provider.family<RequestGate, String>((ref, serverId) => RequestGate(6));

/// Combien de temps attendre un serveur Plex qui démarre, et combien de fois.
const _startupRetries = 2;
const _maxRetryAfter = Duration(seconds: 30);

typedef PlexEndpoint = ({String url, String token});

/// Les requêtes à un serveur Plex.
class PlexClient {
  PlexClient({
    required this.server,
    required this.deviceId,
    this.device,
    http.Client? client,
    this.gate,
    this.check,
    this.onStalled,
    this.onAccess,
    this.wait = Future<void>.delayed,
  }) : _client = client ?? http.Client();

  /// Relu à chaque requête : l'adresse et le jeton peuvent changer.
  final PlexEndpoint Function() server;
  final String deviceId;
  final PlexDevice? device;
  final http.Client _client;
  final RequestGate? gate;

  /// Lève si le serveur ouvert a changé : appelé avant l'envoi, et avant de
  /// rendre la réponse.
  final void Function()? check;

  /// Le serveur ne répond plus : l'état du réseau est à revoir.
  final void Function()? onStalled;

  /// Le jeton est accepté, ou refusé.
  final void Function(bool accepted)? onAccess;
  final Future<void> Function(Duration) wait;

  /// Une adresse du serveur, sans jeton.
  Uri uri(String path, [Map<String, String> query = const {}]) {
    final base = Uri.parse(server().url);
    final prefix = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    return base.replace(
        path: '$prefix$path', queryParameters: query.isEmpty ? null : query);
  }

  /// Le contenu de `MediaContainer`. [start] et [size] demandent une page.
  Future<PlexJson> get(String path,
      {Map<String, String> query = const {},
      Map<String, String> headers = const {},
      int? start,
      int? size}) async {
    final response = await _paced(
        path,
        () => _request('GET', path, query, {
              ...headers,
              if (start != null) 'X-Plex-Container-Start': '$start',
              if (size != null) 'X-Plex-Container-Size': '$size',
            }),
        repeatable: true);
    final Object? body;
    try {
      body = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw PlexFailure(path, response.statusCode);
    }
    return switch (body) {
      {'MediaContainer': final PlexJson container} => container,
      _ => throw PlexFailure(path, response.statusCode),
    };
  }

  /// Une action (position, vu) : jamais renvoyée d'elle-même, Plex a pu la
  /// recevoir avant la coupure.
  Future<void> send(String path,
          {String method = 'GET',
          Map<String, String> query = const {},
          Map<String, String> headers = const {},
          List<int>? body}) =>
      _paced(path, () => _request(method, path, query, headers, body),
          repeatable: false);

  Future<http.Response> _paced(
      String path, Future<http.Response> Function() request,
      {required bool repeatable}) async {
    for (var attempt = 0;; attempt++) {
      check?.call();
      final http.Response response;
      try {
        response = await sendPaced(request,
            repeatable: repeatable,
            gate: repeatable ? gate : null,
            serverAnswers: _answers,
            onStalled: onStalled,
            wait: wait);
      } on TimeoutException {
        // Le silence de l'ancien serveur ne dit rien du nouveau.
        check?.call();
        onStalled?.call();
        throw PlexUnreachable(path);
      } on PlexUnreachable {
        check?.call();
        onStalled?.call();
        rethrow;
      }
      check?.call();
      final code = response.statusCode;
      if (code >= 200 && code < 300) {
        onAccess?.call(true);
        return response;
      }
      final delay = int.tryParse(response.headers['retry-after'] ?? '');
      if (code == 503 && delay != null && attempt < _startupRetries) {
        final asked = Duration(seconds: delay);
        await wait(asked > _maxRetryAfter ? _maxRetryAfter : asked);
        continue;
      }
      if (code == 401) {
        onAccess?.call(false);
        throw const PlexUnauthorized();
      }
      throw PlexFailure(path, code);
    }
  }

  Future<bool> _answers() async {
    try {
      final response = await _client
          .get(uri('/identity'), headers: plexHeaders(deviceId))
          .timeout(const Duration(seconds: 6));
      return response.statusCode < 500;
    } catch (_) {
      return false;
    }
  }

  Future<http.Response> _request(String method, String path,
      Map<String, String> query, Map<String, String> headers,
      [List<int>? body]) async {
    check?.call();
    final request = http.Request(method, uri(path, query))
      ..headers
          .addAll(plexHeaders(deviceId, token: server().token, device: device))
      ..headers.addAll(headers);
    if (body != null) request.bodyBytes = body;
    try {
      return await http.Response.fromStream(await _client.send(request));
    } on http.ClientException {
      // L'erreur d'origine cite l'adresse complète.
      throw PlexUnreachable(path);
    } on SocketException {
      throw PlexUnreachable(path);
    } on HandshakeException {
      throw PlexUnreachable(path);
    }
  }
}
