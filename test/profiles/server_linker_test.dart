import 'dart:async';

import 'package:chopper/chopper.dart' hide Level;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/onboarding/onboarding_store.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_linker.dart';
import 'package:kinos/profiles/servers/server_switcher.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/stats/other_servers_backfill.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/stats/viewing_recorder.dart';

import '../support/fake_secure_storage_platform.dart';
import 'kinos_profile_test.dart' show account;

final onA = account('a', 'moi', token: 'jeton-a', url: 'https://a.test')
    .copyWith(
        lastUsed: DateTime(2026, 12, 20),
        authMethod: Authentication.passcode,
        localPin: '1234',
        askForAuthOnLaunch: true);
const profileId = '["a","moi"]';

class _User extends User {
  _User(this.initial);
  final AccountModel? initial;
  @override
  AccountModel? build() => initial;
}

class _Offline extends ConnectivityStatus {
  // Le journal des autres serveurs ne se lit pas pendant ces tests.
  @override
  ConnectionState build() => ConnectionState.offline;
  @override
  Future<void> checkConnectivity({bool immediate = false}) async {}
}

/// Le serveur « b » : deux comptes, un mot de passe.
class _Remote implements JellyfinOpenApi {
  _Remote(this.account, this.calls);
  final AccountModel account;
  final List<(String, String, String)> calls;
  static bool down = false;

  @override
  dynamic noSuchMethod(Invocation call) {
    final name = '${call.memberName}'.split('"')[1];
    calls.add((name, account.credentials.url, account.credentials.token));
    if (down) throw TimeoutException('muet');
    return switch (name) {
      'systemInfoPublicGet' => Future.value(Response(http.Response('', 200),
          const PublicSystemInfo(id: 'b', serverName: 'Chez Léa'))),
      'usersAuthenticateByNamePost' =>
        _connect(call.namedArguments[#body] as AuthenticateUserByName),
      'sessionsLogoutPost' =>
        Future<Response<dynamic>>.value(Response(http.Response('', 204), null)),
      _ => super.noSuchMethod(call),
    };
  }

  Future<Response<AuthenticationResult>> _connect(
      AuthenticateUserByName body) async {
    if (body.pw != 'secret') return Response(http.Response('', 401), null);
    return Response(
        http.Response('', 200),
        AuthenticationResult(
            accessToken: 'jeton-b',
            serverId: 'b',
            user: UserDto(id: 'id-${body.username}', name: body.username)));
  }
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

void main() {
  late ProviderContainer container;
  late AppDatabase db;
  late List<(String, String, String)> calls;

  Future<void> open({List<AccountModel> others = const []}) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    FakeSecureStoragePlatform.install();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    calls = [];
    _Remote.down = false;
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userProvider.overrideWith(() => _User(onA)),
      connectivityStatusProvider.overrideWith(_Offline.new),
      jellyApiProvider.overrideWith(_Api.new),
      playerStopProvider.overrideWithValue(() async {}),
      serverAddressProvider.overrideWithValue((typed) async => typed),
      accountApiProvider
          .overrideWithValue((account) => _Remote(account, calls)),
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
    await accounts.saveAccounts([onA, ...others]);
  }

  ServerLinker linker() => container.read(serverLinkerProvider);
  KinosProfile profile() => container.read(currentProfileProvider)!;
  Future<List<AccountModel>> accounts() =>
      container.read(sharedUtilityProvider).getAccounts();
  Future<LinkFailure?> link(
          {String url = 'https://b.test',
          String name = 'lea',
          String password = 'secret'}) =>
      linker().link(url: url, userName: name, password: password);
  ProfileServer server(String id) =>
      profile().servers.firstWhere((s) => s.serverId == id);

  test('the active token is never sent to the new server', () async {
    await open();
    expect(await link(), isNull);
    expect(calls.map((c) => c.$1),
        ['systemInfoPublicGet', 'usersAuthenticateByNamePost']);
    expect(calls.map((c) => (c.$2, c.$3)).toSet(), {('https://b.test', '')});
    expect(container.read(userProvider)!.id, 'moi');
    expect(profile().id, profileId);
    expect(profile().servers.map((s) => s.label), ['Serveur a', 'Chez Léa']);
    final added = (await accounts()).last;
    expect((added.id, added.credentials.token), ('id-lea', 'jeton-b'));
    expect(
        OnboardingStore(container.read(sharedPreferencesProvider))
            .seen('b', 'id-lea'),
        isTrue);
  });

  test('the same server by another address is refused', () async {
    await open();
    expect(await link(), isNull);
    calls.clear();
    expect(await link(url: 'https://autre.test'), LinkFailure.alreadyLinked);
    expect(calls.map((c) => c.$1), ['systemInfoPublicGet']);
    expect(profile().servers, hasLength(2));
  });

  test('a wrong password and a silent server are told apart', () async {
    await open();
    expect(await link(password: 'faux'), LinkFailure.badCredentials);
    _Remote.down = true;
    expect(await link(), LinkFailure.unreachable);
    expect(profile().servers, hasLength(1));
    expect(await accounts(), hasLength(1));
  });

  test('an account with its own profile is refused', () async {
    await open(others: [
      account('b', 'id-lea', token: 'jeton-de-lea', url: 'https://b.test')
    ]);
    expect(await link(), LinkFailure.ownProfile);
    // La session ouverte pour rien est refermée ; celle de Léa reste.
    expect(calls.last, ('sessionsLogoutPost', 'https://b.test', 'jeton-b'));
    expect((await accounts()).last.credentials.token, 'jeton-de-lea');
    expect(profile().servers, hasLength(1));
  });

  test('the lock is copied, then changed everywhere', () async {
    await open();
    await link();
    final added = (await accounts()).last;
    expect((added.authMethod, added.localPin, added.askForAuthOnLaunch),
        (Authentication.passcode, '1234', true));
    await linker().setLock(container
        .read(userProvider)!
        .copyWith(authMethod: Authentication.autoLogin, localPin: ''));
    expect((await accounts()).map((a) => (a.authMethod, a.localPin)).toSet(),
        {(Authentication.autoLogin, '')});
  });

  test('a removed account closes its own session on its server', () async {
    await open();
    await link();
    final sent = <http.BaseRequest>[];
    await http.runWithClient(
        () => linker().unlink(server('b')),
        () => MockClient((request) async {
              sent.add(request);
              return http.Response('', 204);
            }));
    expect(sent.map((r) => '${r.method} ${r.url}'),
        ['POST https://b.test/Sessions/Logout']);
    expect(sent.single.headers['authorization'], contains('Token="jeton-b"'));
  });

  test('unlink keeps the séances and forgets the account', () async {
    await open();
    await link();
    final b = server('b');
    final log = container.read(viewingLogStoreProvider)!;
    await log.add(ViewingEvent(
        identity: 'b:film',
        jellyfinId: 'film',
        jellyfinServer: 'b',
        title: 'Film',
        kind: 'movie',
        at: DateTime(2026, 5, 4),
        sources: const {ViewingSource.jellyfin}));
    expect(await container.read(serverSwitcherProvider.notifier).switchTo(b),
        isTrue);
    await db.enqueuePlaybackEvent(
        itemId: 'film',
        eventType: PlaybackQueueEventType.stop,
        positionTicks: 1);
    // Le serveur ouvert : Kinos passe d'abord à l'autre.
    expect(await linker().unlink(b), isTrue);
    expect(container.read(userProvider)!.id, 'moi');
    expect(profile().servers.map((s) => s.serverId), ['a']);
    expect((await accounts()).map((a) => a.id), ['moi']);
    expect(
        await container
            .read(sharedUtilityProvider)
            .secureCredentials
            .read('b', 'id-lea'),
        isNull);
    expect(await db.select(db.playbackQueue).get(), isEmpty);
    expect(await log.all(), hasLength(1));
  });

  test('unlinking then linking the origin keeps the same profile', () async {
    await open();
    await link();
    expect(await linker().unlink(server('a')), isTrue);
    expect(container.read(userProvider)!.id, 'id-lea');
    expect(profile().id, profileId);
    expect(profile().hasOrigin, isFalse);
    // Le compte d'origine reconnecté depuis l'écran des profils.
    await container.read(sharedUtilityProvider).addAccount(onA);
    container.read(userProvider.notifier).updateUser(onA);
    expect(profile().id, profileId);
    expect(profile().servers.map((s) => s.serverId), ['a', 'b']);
  });

  test('the last server cannot be unlinked', () async {
    await open();
    expect(await linker().unlink(server('a')), isFalse);
    expect(await accounts(), hasLength(1));
  });

  test('the active account survives a restart after linking', () async {
    await open();
    await link();
    final saved = await accounts();
    saved.sort((a, b) => b.lastUsed.compareTo(a.lastUsed));
    expect(saved.first.id, 'moi');
  });

  test('two accounts written at once are both kept', () async {
    await open();
    final shared = container.read(sharedUtilityProvider);
    await Future.wait([
      shared.addAccount(account('c', 'moi-c')),
      shared.updateAccountInfo(onA.copyWith(name: 'Neuf')),
      shared.addAccount(account('d', 'moi-d')),
    ]);
    expect((await accounts()).map((a) => a.name),
        ['Neuf', 'Nom moi-c', 'Nom moi-d']);
  });

  test('signing out forgets every account of the profile', () async {
    final other = account('z', 'quelqu-un');
    await open(others: [other]);
    await link();
    await linker().signOutProfile();
    expect(container.read(userProvider), isNull);
    expect((await accounts()).map((a) => a.id), ['quelqu-un']);
    expect(container.read(profilesProvider), isEmpty);
  });

  test('a server keeps the name it is given', () async {
    await open();
    await link();
    await linker().rename(server('b'), ' Léa ');
    expect(server('b').label, 'Léa');
    await linker().rename(server('b'), '');
    expect(server('b').label, 'Chez Léa');
  });
}
