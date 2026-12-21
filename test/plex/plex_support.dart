import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/credentials_model.dart';
import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_translator.dart';

/// Un ordinateur branché au réseau.
void plugIn() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (_) async => ['ethernet']);
  messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
      (_) async => null);
}

PlexAddress address(String uri, {bool local = false, bool relay = false}) =>
    (uri: Uri.parse(uri), local: local, relay: relay);

PlexServer plexServer(
        {String machineId = 'abc',
        String name = 'Chez Léa',
        String token = 'jeton-serveur',
        List<PlexAddress>? addresses}) =>
    (
      machineId: machineId,
      name: name,
      owned: false,
      token: token,
      addresses: addresses ??
          [
            address('https://maison.test:32400', local: true),
            address('https://loin.test:32400'),
            address('https://relais.test:8443', relay: true),
          ]
    );

const PlexAccount lea =
    (id: '42', name: 'Léa', avatar: 'https://photo', token: 'jeton-compte');

AccountModel plexAccount(
        {String machineId = 'abc',
        String token = 'jeton-serveur',
        String url = 'https://loin.test:32400',
        String? localUrl}) =>
    AccountModel(
        name: 'Léa',
        id: '42-$machineId',
        avatar: '',
        lastUsed: DateTime(2026),
        credentials: CredentialsModel.internal(
            serverId: 'plex-$machineId',
            serverName: 'Chez Léa',
            url: url,
            localUrl: localUrl,
            deviceId: 'appareil',
            token: token));

/// Un serveur Plex qui répond [answers] par chemin ; les requêtes vont dans
/// [sent]. Une réponse est un `MediaContainer`, un code d'erreur, ou une
/// fonction de l'adresse ; `*` répond au reste. `Metadata` est rendu par pages, comme chez Plex.
http.Client fakePlex(Map<String, Object> answers, List<http.Request> sent) =>
    MockClient((request) async {
      sent.add(request);
      var answer = answers[request.url.path] ?? answers['*'];
      if (answer is Object Function(Uri)) answer = answer(request.url);
      return switch (answer) {
        final int status => http.Response('', status),
        final Map container => http.Response.bytes(
            utf8.encode(jsonEncode(
                {'MediaContainer': _page(container, request.headers)})),
            200),
        _ => http.Response('', 404),
      };
    });

Map<Object?, Object?> _page(Map container, Map<String, String> headers) {
  final all = container['Metadata'];
  final size = int.tryParse(headers['X-Plex-Container-Size'] ?? '');
  if (all is! List || size == null) return container;
  final start = int.parse(headers['X-Plex-Container-Start'] ?? '0');
  final part = all.skip(start).take(size).toList();
  return {
    ...container,
    'totalSize': all.length,
    'size': part.length,
    'Metadata': part
  };
}

/// Kinos branché sur [fakePlex], avec le compte [account].
Future<JellyfinOpenApi> plexApi(
    Map<String, Object> answers, List<http.Request> sent,
    {AccountModel? account}) async {
  final user = account ?? plexAccount();
  return createPlexApi(PlexTranslator(
      plex: PlexClient(
          server: () =>
              (url: user.credentials.url, token: user.credentials.token),
          deviceId: 'appareil',
          wait: (_) async {},
          client: fakePlex(answers, sent)),
      account: user,
      preferences: await SharedPreferences.getInstance()));
}
