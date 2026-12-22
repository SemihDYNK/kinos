import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/stats/other_servers_backfill.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account;
import '../support/fake_secure_storage_platform.dart';
import 'plex_support.dart';

class _Online extends ConnectivityStatus {
  @override
  ConnectionState build() => ConnectionState.ethernet;
  @override
  Future<void> checkConnectivity({bool immediate = false}) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<http.Request> sent;

  setUp(() {
    sent = [];
    SharedPreferences.setMockInitialValues({});
  });

  Matcher unsupported(String name) => throwsA(isA<PlexUnsupported>()
      .having((e) => e.request, 'request', contains(name)));

  test('an unknown request fails and says its name', () async {
    final api = await plexApi({}, sent);
    await expectLater(
        api.albumsItemIdInstantMixGet(itemId: '1'), unsupported('InstantMix'));
    expect(sent, isEmpty);
  });

  test('an unknown parameter fails and says its name', () async {
    final client = (await plexApi({}, sent)).client.httpClient;
    Uri me(String query) => Uri.parse('https://plex.invalid/Users/Me?$query');
    await expectLater(client.get(me('inconnu=1')), unsupported('inconnu'));
    // Un paramètre vide ne demande rien.
    expect((await client.get(me('inconnu='))).statusCode, 200);
  });

  test('never an administrator, and nothing to download', () async {
    final me = (await (await plexApi({}, sent)).usersMeGet()).body!;
    expect((me.id, me.name), ('42-abc', 'Léa'));
    expect(me.policy?.isAdministrator, isFalse);
    expect(me.policy?.enableContentDownloading, isFalse);
    expect(me.configuration?.subtitleMode, SubtitlePlaybackMode.$default);
  });

  test('the languages chosen come back, for this account only', () async {
    final api = await plexApi({}, sent);
    final posted = await api.usersConfigurationPost(
        userId: '42-abc',
        body: const UserConfiguration(audioLanguagePreference: 'fre'));
    expect(posted.isSuccessful, isTrue);
    await api.displayPreferencesDisplayPreferencesIdPost(
        displayPreferencesId: 'usersettings',
        $client: 'kinos',
        body: const DisplayPreferencesDto(customPrefs: {'skip': 30}));

    final again = await plexApi({}, sent);
    expect(
        (await again.usersMeGet()).body?.configuration?.audioLanguagePreference,
        'fre');
    expect(
        (await again.displayPreferencesDisplayPreferencesIdGet(
                displayPreferencesId: 'usersettings', $client: 'kinos'))
            .body
            ?.customPrefs,
        {'skip': '30'});
    final other =
        await plexApi({}, sent, account: plexAccount(machineId: 'def'));
    expect(
        (await other.usersMeGet()).body?.configuration?.audioLanguagePreference,
        isNull);
    // Rien de ces réglages ne va au serveur.
    expect(sent.map((request) => (request.method, request.url.path)).toSet(),
        {('GET', '/accounts')});
  });

  test('the server says who it is, and its refusals pass through', () async {
    var api = await plexApi({
      '/identity': {'machineIdentifier': 'abc', 'version': '1.43'}
    }, sent);
    expect((await api.systemInfoPublicGet()).body?.id, 'plex-abc');
    api = await plexApi({'/identity': 401}, sent);
    final refused = await api.systemInfoPublicGet();
    expect((refused.statusCode, refused.isSuccessful), (401, false));
    api = await plexApi({'/identity': 500}, sent);
    expect((await api.systemInfoPublicGet()).statusCode, 500);
  });

  group('in Kinos', () {
    late TestUser user;

    Future<ProviderContainer> open(AccountModel account) async {
      FakeSecureStoragePlatform.install();
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        userProvider.overrideWith(() => user = TestUser(account)),
        connectivityStatusProvider.overrideWith(_Online.new),
      ]);
      addTearDown(container.dispose);
      container.read(userProvider);
      return container;
    }

    Map<String, Object> identity() => {
          '/identity': {'machineIdentifier': 'abc'}
        };

    test('only a Plex account goes through the translator', () async {
      final container = await open(plexAccount());
      final service = container.read(jellyApiProvider);
      expect((await service.usersMeGet()).body?.name, 'Léa');
      final plex = service.api;
      expect(service.api, same(plex));
      user.become(account('a', 'moi', url: 'https://a.test'));
      expect(service.api, isNot(same(plex)));
      user.become(plexAccount(machineId: 'def'));
      expect((await service.usersMeGet()).body?.id, '42-def');
    });

    test('an answer after leaving for another server is dropped', () async {
      final container = await open(plexAccount());
      final service = container.read(jellyApiProvider);
      final leaving = fakePlex(identity(), sent);
      await http.runWithClient(() async {
        final answer = service.systemInfoPublicGet();
        user.become(account('a', 'moi', url: 'https://a.test'));
        await expectLater(answer, throwsA(isA<ServerChangedException>()));
      }, () => leaving);
    });

    test('a closed account is read with its own token', () async {
      final container = await open(
          account('a', 'moi', token: 'jeton-jellyfin', url: 'https://a.test'));
      await http.runWithClient(() async {
        final api = container.read(accountApiProvider)(plexAccount());
        expect((await api.systemInfoPublicGet()).body?.id, 'plex-abc');
      }, () => fakePlex(identity(), sent));
      expect(sent.single.url.host, 'loin.test');
      expect(sent.single.headers['X-Plex-Token'], 'jeton-serveur');
    });
  });
}
