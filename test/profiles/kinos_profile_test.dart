import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/credentials_model.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';

AccountModel account(String server, String user,
        {String token = 'jeton', String url = ''}) =>
    AccountModel(
        name: 'Nom $user',
        id: user,
        avatar: 'photo-$user',
        lastUsed: DateTime(2026),
        credentials: CredentialsModel.internal(
            serverId: server,
            serverName: 'Serveur $server',
            url: url,
            token: token));

class TestUser extends User {
  TestUser(this.initial);
  final AccountModel? initial;
  @override
  AccountModel? build() => initial;
  void become(AccountModel? account) => state = account;
}

final a = account('a', 'moi');
final b = account('b', 'moi-chez-b');
final both = KinosProfile.single(a)
    .copyWith(servers: [ProfileServer.of(a), ProfileServer.of(b)]);

Future<(ProviderContainer, TestUser)> open(AccountModel? user,
    {Map<String, Object> saved = const {}}) async {
  SharedPreferences.setMockInitialValues(saved);
  final prefs = await SharedPreferences.getInstance();
  final notifier = TestUser(user);
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    userProvider.overrideWith(() => notifier),
  ]);
  addTearDown(container.dispose);
  container.read(userProvider);
  return (container, notifier);
}

void main() {
  test('a chosen name is shown everywhere and leaves the account alone',
      () async {
    final (container, _) = await open(a);
    final id = KinosProfile.single(a).id;
    await container.read(profileNamesProvider.notifier).rename(id, ' Sam ');
    expect(container.read(profileUserProvider)!.name, 'Sam');
    expect(container.read(userProvider)!.name, a.name);
    expect(container.read(profilesProvider), isEmpty);
    await container.read(profileNamesProvider.notifier).rename(id, '');
    expect(container.read(profileUserProvider)!.name, a.name);
  });

  test('the profile id is the end of the scopes already saved', () {
    expect(profileIdFor(serverId: 's', url: 'https://x', userId: 'u'),
        '["s","u"]');
    expect(profileIdFor(serverId: '', url: 'https://a:b@x/p?q#f', userId: 'u'),
        '["https://x/p?#","u"]');
  });

  test('only a foreign server marks an identity', () {
    expect(both.serverKey('a'), '');
    expect(both.serverKey('b'), 'b');
    expect(localIdentity('', 'i'), 'jellyfin:i');
    expect(localIdentity('b', 'i'), 'jellyfin:b:i');
  });

  test('a single account needs no saved profile', () async {
    final (container, _) = await open(a);
    expect(container.read(currentProfileProvider)!.id, '["a","moi"]');
    expect(container.read(activeServerKeyProvider), '');
    expect(
        container
            .read(sharedPreferencesProvider)
            .containsKey(ProfilesNotifier.storageKey),
        isFalse);
  });

  test('nobody connected, no profile', () async {
    final (container, _) = await open(null);
    expect(container.read(currentProfileProvider), isNull);
    expect(container.read(activeServerKeyProvider), '');
  });

  test('switching to a linked account keeps the profile id', () async {
    final (container, user) = await open(a);
    await container.read(profilesProvider.notifier).save(both);
    expect(container.read(currentProfileProvider)!.id, '["a","moi"]');
    user.become(b);
    expect(container.read(currentProfileProvider)!.id, '["a","moi"]');
    expect(container.read(currentProfileProvider)!.name, 'Nom moi');
    expect(container.read(activeServerKeyProvider), 'b');
    // Un compte étranger au profil a le sien.
    user.become(account('b', 'autre'));
    expect(container.read(currentProfileProvider)!.id, '["b","autre"]');
    expect(container.read(activeServerKeyProvider), '');
  });

  test('profiles survive a restart, without any token', () async {
    final (first, _) = await open(a);
    await first.read(profilesProvider.notifier).save(both);
    final raw = first
        .read(sharedPreferencesProvider)
        .getString(ProfilesNotifier.storageKey)!;
    expect(raw, isNot(contains('jeton')));
    // Le coffre illisible rend un compte sans jeton : le profil reste.
    final (second, _) = await open(account('b', 'moi-chez-b', token: ''),
        saved: {ProfilesNotifier.storageKey: raw});
    final profile = second.read(currentProfileProvider)!;
    expect(profile.id, '["a","moi"]');
    expect(profile.servers, both.servers);
  });

  test('the origin key survives the origin server being removed', () async {
    final (container, user) = await open(b);
    await container
        .read(profilesProvider.notifier)
        .save(both.copyWith(servers: [ProfileServer.of(b)]));
    expect(container.read(activeServerKeyProvider), 'b');
    // Revenu, le compte d'origine retrouve son profil.
    user.become(a);
    expect(container.read(currentProfileProvider)!.id, '["a","moi"]');
    expect(container.read(activeServerKeyProvider), '');
  });

  test('corrupt profiles are ignored, not overwritten', () async {
    for (final raw in ['{', '[{"id":"x","s":[]}]', '{"a":1}']) {
      final (container, _) =
          await open(a, saved: {ProfilesNotifier.storageKey: raw});
      expect(container.read(currentProfileProvider)!.id, '["a","moi"]');
      expect(
          container
              .read(sharedPreferencesProvider)
              .getString(ProfilesNotifier.storageKey),
          raw);
    }
  });
}
