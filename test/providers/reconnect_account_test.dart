import 'package:chopper/chopper.dart' show Response;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/seerr_credentials_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/auth_provider.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account;
import '../support/fake_secure_storage_platform.dart';

class _Offline extends ConnectivityStatus {
  @override
  ConnectionState build() => ConnectionState.offline;
  @override
  Future<void> checkConnectivity({bool immediate = false}) async {}
}

Future<Response<T>> _answer<T>(T body) async =>
    Response<T>(http.Response('', 200), body);

/// Le serveur « a », qui reconnaît la personne « moi ».
class _Server implements JellyService {
  @override
  dynamic noSuchMethod(Invocation call) {
    final name = '${call.memberName}'.split('"')[1];
    return switch (name) {
      'usersPublicGet' => _answer<List<AccountModel>>(const []),
      'quickConnectEnabled' => _answer<bool>(false),
      'getBranding' =>
        _answer<BrandingOptionsDto>(const BrandingOptionsDto()),
      'systemInfoPublicGet' => _answer<PublicSystemInfo>(
          const PublicSystemInfo(id: 'a', serverName: 'Salon')),
      'usersAuthenticateByNamePost' => _answer<AuthenticationResult>(
          const AuthenticationResult(
              accessToken: 'jeton-neuf',
              serverId: 'a',
              user: UserDto(id: 'moi', name: 'Moi'))),
      _ => super.noSuchMethod(call),
    };
  }
}

class _Api extends JellyApi {
  @override
  JellyService build() => _Server();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('se reconnecter garde le PIN, Seerr et l\'adresse locale du compte',
      () async {
    FakeSecureStoragePlatform.install();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    late AppDatabase db;
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userProvider.overrideWith(() => TestUser(null)),
      connectivityStatusProvider.overrideWith(_Offline.new),
      jellyApiProvider.overrideWith(_Api.new),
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
    final known = account('a', 'moi', token: 'vieux', url: 'https://a.test');
    await accounts.addAccount(known.copyWith(
        credentials: known.credentials.copyWith(localUrl: 'http://salon.test'),
        authMethod: Authentication.passcode,
        localPin: '1234',
        askForAuthOnLaunch: true,
        searchQueryHistory: const ['dune'],
        seerrCredentials: const SeerrCredentialsModel(
            serverUrl: 'https://seerr.test', apiKey: 'essai')));

    final auth = container.read(authProvider.notifier);
    await auth.setServer('https://a.test');
    final response = await auth.authenticateByName('moi', 'secret');
    expect(response?.body, isNotNull);
    // La dernière écriture du compte ouvert.
    await accounts.updateAccounts((saved) => saved);

    for (final opened in [
      container.read(userProvider)!,
      (await accounts.getAccounts()).single
    ]) {
      expect(opened.credentials.token, 'jeton-neuf');
      expect(opened.credentials.localUrl, 'http://salon.test');
      expect(opened.name, 'Moi');
      expect(opened.localPin, '1234');
      expect(opened.authMethod, Authentication.passcode);
      expect(opened.askForAuthOnLaunch, isTrue);
      expect(opened.searchQueryHistory, ['dune']);
      expect(opened.seerrCredentials?.apiKey, 'essai');
    }
  });

  test('une clé Seerr ne vaut que pour son serveur', () {
    const saved = SeerrCredentialsModel(
        serverUrl: 'https://seerr.test', apiKey: 'essai');
    expect(saved.hasApiKeyFor('https://seerr.test'), isTrue);
    // La même adresse, écrite autrement.
    expect(saved.hasApiKeyFor(' https://Seerr.test/ '), isTrue);
    expect(saved.hasApiKeyFor('https://autre.test'), isFalse);
    expect(
        const SeerrCredentialsModel(
                serverUrl: 'https://seerr.test', sessionCookie: 'session')
            .hasApiKeyFor('https://seerr.test'),
        isFalse);
  });
}
