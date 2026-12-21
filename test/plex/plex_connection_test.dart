import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/plex/plex_connection.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account;
import '../support/fake_secure_storage_platform.dart';
import 'plex_support.dart';

class _Auth extends PlexAuth {
  _Auth(this.found) : super(deviceId: 'appareil');
  final List<PlexServer> found;
  int asked = 0;
  @override
  Future<List<PlexServer>> servers(String token) async {
    asked++;
    expect(token, 'jeton-compte');
    return found;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<PlexRoutes?> choose(Map<String, String> answers,
          {Duration limit = const Duration(seconds: 4)}) =>
      choosePlexAddress(plexServer(),
          limit: limit, identityOf: (uri) async => answers[uri.host]);

  test('at home and away', () async {
    expect(await choose({'maison.test': 'abc', 'loin.test': 'abc'}), (
      url: 'https://loin.test:32400',
      localUrl: 'https://maison.test:32400'
    ));
    expect(await choose({'maison.test': 'abc'}),
        (url: 'https://maison.test:32400', localUrl: null));
  });

  test('the relay only when nothing else answers', () async {
    expect(await choose({'relais.test': 'abc', 'loin.test': 'abc'}),
        (url: 'https://loin.test:32400', localUrl: null));
    expect(await choose({'relais.test': 'abc'}),
        (url: 'https://relais.test:8443', localUrl: null));
    expect(await choose({}), isNull);
  });

  test('an address held by another server is dropped', () async {
    expect(await choose({'maison.test': 'autre', 'loin.test': 'abc'}),
        (url: 'https://loin.test:32400', localUrl: null));
  });

  test('a silent or broken address does not hold the others', () async {
    final routes = await choosePlexAddress(plexServer(),
        limit: const Duration(milliseconds: 20),
        identityOf: (uri) => switch (uri.host) {
              'maison.test' => Completer<String?>().future,
              'relais.test' => Future.error(StateError('certificat')),
              _ => Future.value('abc'),
            });
    expect(routes, (url: 'https://loin.test:32400', localUrl: null));
  });

  group('the probe', () {
    late ProviderContainer container;
    late _Auth auth;
    late List<Uri> asked;

    Future<void> probe(AccountModel user, Map<String, String> answers,
        {List<PlexServer>? servers}) async {
      FakeSecureStoragePlatform.install();
      plugIn();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      auth = _Auth(servers ?? [plexServer(token: 'jeton-neuf')]);
      asked = [];
      container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        userProvider.overrideWith(() => TestUser(user)),
        plexAuthProvider.overrideWithValue((_) => auth),
        plexIdentityProvider
            .overrideWithValue((uri) async => answers[uri.host]),
      ]);
      addTearDown(container.dispose);
      final accounts = container.read(sharedUtilityProvider);
      await accounts.getAccounts();
      await accounts.saveAccounts([user]);
      await accounts.secureCredentials.savePlexAccountToken(
          user.credentials.serverId, user.id, 'jeton-compte');
      await http.runWithClient(() async {
        container.read(connectivityStatusProvider);
        await pumpEventQueue();
        await container
            .read(connectivityStatusProvider.notifier)
            .waitForProbe();
        await pumpEventQueue();
      },
          () => MockClient((request) async {
                asked.add(request.url);
                final id = answers[request.url.host];
                if (id == null) throw http.ClientException('muet');
                return http.Response(
                    jsonEncode(request.url.path == '/identity'
                        ? {
                            'MediaContainer': {'machineIdentifier': id}
                          }
                        : {'Id': id}),
                    200);
              }));
    }

    test('a Plex server at home', () async {
      await probe(plexAccount(localUrl: 'https://maison.test:32400'),
          {'maison.test': 'abc', 'loin.test': 'abc'});
      expect(container.read(localConnectionAvailableProvider), isTrue);
      expect(asked.map((uri) => uri.path).toSet(), {'/identity'});
      expect(auth.asked, 0);
    });

    test('a moved server is found again through plex.tv', () async {
      await probe(plexAccount(url: 'https://ancienne.test:32400'),
          {'loin.test': 'abc'});
      expect(auth.asked, 1);
      expect(
          container.read(connectivityStatusProvider), ConnectionState.ethernet);
      final open = container.read(userProvider)!.credentials;
      expect((open.url, open.token), ('https://loin.test:32400', 'jeton-neuf'));
      final saved =
          (await container.read(sharedUtilityProvider).getAccounts()).single;
      expect(saved.credentials.url, 'https://loin.test:32400');
    });

    test('a server really off is offline, and plex.tv asked once', () async {
      await probe(plexAccount(), {});
      expect(
          container.read(connectivityStatusProvider), ConnectionState.offline);
      await http.runWithClient(() async {
        await container
            .read(connectivityStatusProvider.notifier)
            .checkConnectivity(immediate: true);
        await container
            .read(connectivityStatusProvider.notifier)
            .waitForProbe();
      }, () => MockClient((_) async => http.Response('', 500)));
      expect(auth.asked, 1);
    });

    test('a Jellyfin server is still asked its own way', () async {
      await probe(account('a', 'moi', url: 'https://a.test'), {'a.test': 'a'});
      expect(asked.map((uri) => uri.path).toSet(), {'/System/Info/Public'});
      expect(
          container.read(connectivityStatusProvider), ConnectionState.ethernet);
      expect(auth.asked, 0);
    });
  });
}
