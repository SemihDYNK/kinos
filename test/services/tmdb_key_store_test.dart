import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/services/tmdb_key_store.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account, a, b, both;
import '../support/fake_secure_storage_platform.dart';

class _Accounts implements SharedUtility {
  _Accounts(this.accounts);
  final List<AccountModel> accounts;
  @override
  Future<List<AccountModel>> getAccounts() async => accounts;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Profiles extends ProfilesNotifier {
  @override
  List<KinosProfile> build() => [both];
}

void main() {
  const vault = FlutterSecureStorage();
  const store = TmdbKeyStore();
  setUp(FakeSecureStoragePlatform.install);

  test('the device key goes to every profile, then disappears', () async {
    await vault.write(key: 'tmdb:apiKey', value: 'clé');
    await store.migrate(['p', 'q']);
    expect(await store.read('p'), 'clé');
    expect(await store.read('q'), 'clé');
    expect(await vault.read(key: 'tmdb:apiKey'), isNull);
    // Un profil créé plus tard commence sans clé.
    await store.migrate(['p', 'q', 'r']);
    expect(await store.read('r'), isNull);
    // Chacun la sienne.
    await store.delete('p');
    await store.migrate(['p', 'q']);
    expect(await store.read('p'), isNull);
    expect(await store.read('q'), 'clé');
  });

  test('a profile that has a key keeps it; no profile, nothing happens',
      () async {
    await vault.write(key: 'tmdb:apiKey', value: 'clé');
    await store.migrate([]);
    expect(await vault.read(key: 'tmdb:apiKey'), 'clé');
    await store.save('p', 'la mienne');
    await store.migrate(['p']);
    expect(await store.read('p'), 'la mienne');
  });

  test('a failed copy keeps the device key', () async {
    await vault.write(key: 'tmdb:apiKey', value: 'clé');
    final platform =
        FlutterSecureStoragePlatform.instance as FakeSecureStoragePlatform;
    platform.failWrites = true;
    await expectLater(store.migrate(['p']), throwsA(anything));
    expect(await vault.read(key: 'tmdb:apiKey'), 'clé');
  });

  test('the key is the same on every server of the profile', () async {
    await vault.write(key: 'tmdb:apiKey', value: 'clé');
    final user = TestUser(b);
    final other = account('b', 'autre');
    final container = ProviderContainer(overrides: [
      userProvider.overrideWith(() => user),
      profilesProvider.overrideWith(_Profiles.new),
      sharedUtilityProvider.overrideWithValue(_Accounts([a, b, other])),
    ]);
    addTearDown(container.dispose);
    expect(await container.read(tmdbApiKeyProvider.future), 'clé');
    expect(await store.read(both.id), 'clé');
    expect(await store.read(KinosProfile.single(b).id), isNull);
    expect(await store.read(KinosProfile.single(other).id), 'clé');
    user.become(a);
    expect(await container.read(tmdbApiKeyProvider.future), 'clé');
  });
}
