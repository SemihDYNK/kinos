import 'package:chopper/chopper.dart' hide Level;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/seerr_credentials_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/plex/plex_connection.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_linker.dart';
import 'package:kinos/profiles/servers/server_switcher.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/auth_provider.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/stats/viewing_recorder.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account;
import '../support/fake_secure_storage_platform.dart';
import 'plex_support.dart';

class _Offline extends ConnectivityStatus {
  @override
  ConnectionState build() => ConnectionState.offline;
  @override
  Future<void> checkConnectivity({bool immediate = false}) async {}
}

class _Silent implements JellyService {
  @override
  dynamic noSuchMethod(Invocation call) =>
      Future<Response<dynamic>>.value(Response(http.Response('', 204), null));
}

class _Api extends JellyApi {
  @override
  JellyService build() => _Silent();
}

class _Auth extends PlexAuth {
  _Auth(String deviceId, this.closed) : super(deviceId: deviceId);
  final List<(String, String)> closed;
  @override
  Future<void> signOut(String token) async => closed.add((deviceId, token));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  late SharedPreferences prefs;
  late FakeSecureStoragePlatform vault;
  late List<(String, String)> closed;
  var answers = <String>{};
  final onA = account('a', 'moi', token: 'jeton-a', url: 'https://a.test');

  Future<void> open(AccountModel? user,
      {List<AccountModel> others = const []}) async {
    vault = FakeSecureStoragePlatform.install();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    closed = [];
    answers = {'maison.test', 'loin.test'};
    late AppDatabase db;
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userProvider.overrideWith(() => TestUser(user)),
      connectivityStatusProvider.overrideWith(_Offline.new),
      jellyApiProvider.overrideWith(_Api.new),
      playerStopProvider.overrideWithValue(() async {}),
      plexAuthProvider.overrideWithValue((device) => _Auth(device, closed)),
      plexIdentityProvider.overrideWithValue((uri) async =>
          answers.contains(uri.host)
              ? uri.queryParameters['id'] ?? 'abc'
              : null),
      appDatabaseProvider.overrideWith(
          (ref) => db = AppDatabase(ref, NativeDatabase.memory())),
    ]);
    container
      ..read(appDatabaseProvider)
      ..read(userProvider);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    final accounts = container.read(sharedUtilityProvider);
    await accounts.getAccounts();
    await accounts.saveAccounts([if (user != null) user, ...others]);
  }

  ServerLinker linker() => container.read(serverLinkerProvider);
  KinosProfile profile() => container.read(currentProfileProvider)!;
  Future<List<AccountModel>> accounts() =>
      container.read(sharedUtilityProvider).getAccounts();
  Future<LinkFailure?> link({PlexServer? server, String device = 'pc'}) =>
      linker().linkPlex(lea, server ?? plexServer(), deviceId: device);
  Future<String?> accountToken([String machine = 'abc']) => container
      .read(sharedUtilityProvider)
      .secureCredentials
      .readPlexAccountToken('plex-$machine', '42-$machine');
  PlexServer second() => plexServer(
      machineId: 'def',
      name: 'Chez Max',
      token: 'jeton-def',
      addresses: [address('https://loin.test:32400?id=def')]);

  test('linked: both tokens in the vault, none elsewhere', () async {
    await open(onA);
    expect(await link(), isNull);
    expect(container.read(userProvider)!.id, 'moi');
    expect(profile().servers.map((s) => (s.serverId, s.userId, s.label)), [
      ('a', 'moi', 'Serveur a'),
      ('plex-abc', '42-abc', 'Chez Léa'),
    ]);
    final added = (await accounts()).last;
    expect(added.credentials.token, 'jeton-serveur');
    expect(added.credentials.deviceId, 'pc');
    expect(added.credentials.url, 'https://loin.test:32400');
    expect(added.credentials.localUrl, 'https://maison.test:32400');
    expect(await accountToken(), 'jeton-compte');
    final saved =
        [for (final key in prefs.getKeys()) '${prefs.get(key)}'].join();
    expect(saved, contains('42-abc'));
    expect(saved,
        isNot(anyOf(contains('jeton-serveur'), contains('jeton-compte'))));
    expect(closed, isEmpty);
  });

  test('refused: already linked, its own profile, no answer', () async {
    await open(onA);
    await link();
    expect(await link(device: 'pc-2'), LinkFailure.alreadyLinked);
    // L'accord donné pour rien est rendu, pas celui du serveur relié.
    expect(closed, [('pc-2', 'jeton-compte')]);

    await open(onA, others: [plexAccount(token: 'le-sien')]);
    expect(await link(), LinkFailure.ownProfile);
    expect((await accounts()).last.credentials.token, 'le-sien');

    await open(onA);
    answers = {};
    expect(await link(), LinkFailure.unreachable);
    expect(profile().servers, hasLength(1));
    expect(await accounts(), hasLength(1));
    expect(await accountToken(), isNull);
  });

  test('a locked vault: nothing half saved', () async {
    await open(onA);
    vault.failWrites = true;
    expect(await link(), LinkFailure.notSaved);
    vault.failWrites = false;
    expect(profile().servers, hasLength(1));
    expect((await accounts()).map((a) => a.id), ['moi']);
  });

  test('removed: both tokens go, the séances stay', () async {
    await open(onA);
    await link();
    final log = container.read(viewingLogStoreProvider)!;
    await log.add(ViewingEvent(
        identity: 'jellyfin:plex-abc:12',
        jellyfinId: '12',
        jellyfinServer: 'plex-abc',
        title: 'Film',
        kind: 'movie',
        at: DateTime(2026, 5, 4),
        sources: const {ViewingSource.jellyfin}));
    expect(await linker().unlink(profile().servers.last), isTrue);
    expect(profile().servers.map((s) => s.serverId), ['a']);
    expect(vault.values.keys.where((key) => key.contains('plex')), isEmpty);
    expect(closed, [('pc', 'jeton-compte')]);
    expect(await log.all(), hasLength(1));
  });

  test('two servers of one account live apart', () async {
    await open(onA);
    expect(await link(device: 'pc-1'), isNull);
    expect(await link(server: second(), device: 'pc-2'), isNull);
    expect(await linker().unlink(profile().servers[1]), isTrue);
    expect(closed, [('pc-1', 'jeton-compte')]);
    expect(await accountToken('def'), 'jeton-compte');
    expect(
        await container
            .read(serverSwitcherProvider.notifier)
            .switchTo(profile().servers.last),
        isTrue);
    expect(container.read(userProvider)!.id, '42-def');
  });

  group('first login', () {
    Future<LinkFailure?> login() => container
        .read(authProvider.notifier)
        .openPlex(lea, plexServer(), deviceId: 'pc');

    test('Plex alone opens a profile', () async {
      await open(null);
      expect(await login(), isNull);
      expect(container.read(userProvider)!.id, '42-abc');
      expect((profile().name, profile().servers.single.serverId),
          ('Léa', 'plex-abc'));
      expect((await accounts()).single.credentials.token, 'jeton-serveur');
      expect(await accountToken(), 'jeton-compte');
      expect(container.read(authProvider).accounts, hasLength(1));
    });

    test('again on the same server: one account, the new token', () async {
      await open(null, others: [plexAccount(token: 'vieux')]);
      expect(await login(), isNull);
      expect((await accounts()).single.credentials.token, 'jeton-serveur');
    });

    test('again on the same server: PIN and Seerr stay, not old addresses',
        () async {
      await open(null, others: [
        plexAccount(token: 'vieux', localUrl: 'https://ancienne.test')
            .copyWith(
                authMethod: Authentication.passcode,
                localPin: '1234',
                seerrCredentials: const SeerrCredentialsModel(
                    serverUrl: 'https://seerr.test', apiKey: 'essai'))
      ]);
      answers = {'loin.test'};
      expect(await login(), isNull);
      // La dernière écriture du compte ouvert.
      await container
          .read(sharedUtilityProvider)
          .updateAccounts((saved) => saved);
      for (final opened in [
        container.read(userProvider)!,
        (await accounts()).single
      ]) {
        expect(opened.localPin, '1234');
        expect(opened.authMethod, Authentication.passcode);
        expect(opened.seerrCredentials?.apiKey, 'essai');
        expect(opened.credentials.token, 'jeton-serveur');
        expect(opened.credentials.localUrl, isNull);
      }
    });

    test('no answer: nobody is signed in', () async {
      await open(null);
      answers = {};
      expect(await login(), LinkFailure.unreachable);
      expect(container.read(userProvider), isNull);
      expect(await accounts(), isEmpty);
      expect(closed, [('pc', 'jeton-compte')]);
    });
  });
}
