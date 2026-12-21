import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/credentials_model.dart';
import 'package:kinos/plex/plex_auth.dart';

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
