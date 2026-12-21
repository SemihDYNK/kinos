import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/anilist/anilist_runtime.dart';
import 'package:kinos/letterboxd/letterboxd_providers.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/stats/history/history_providers.dart';
import 'package:kinos/stats/viewing_recorder.dart';
import 'package:kinos/upcoming/upcoming_providers.dart';
import 'package:kinos/upcoming/upcoming_store.dart';

import 'kinos_profile_test.dart' show TestUser, a, account, b, both;

final _ref = Provider<Ref>((ref) => ref);

Future<(ProviderContainer, TestUser)> open(AccountModel user) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final notifier = TestUser(user);
  late AppDatabase db;
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    userProvider.overrideWith(() => notifier),
    appDatabaseProvider
        .overrideWith((ref) => db = AppDatabase(ref, NativeDatabase.memory())),
  ]);
  container.read(appDatabaseProvider);
  addTearDown(() async {
    container.dispose();
    await db.close();
  });
  container.read(userProvider);
  return (container, notifier);
}

void main() {
  test('the scopes of an existing account do not move', () async {
    final (c, user) = await open(account('server', 'user'));
    expect(c.read(letterboxdScopeProvider), 'letterboxd:v1:["server","user"]');
    expect(anilistScopeFor(c.read(_ref)), 'anilist:v1:["server","user"]');
    expect(anilistServerScopeFor(c.read(_ref)), 'anilist:v1:["server","user"]');
    expect(c.read(viewingLogStoreProvider)!.scope,
        'kinos:v1:["server","user"]:viewing:v1');
    user.become(account('', 'user', url: 'https://jelly.test/web'));
    expect(c.read(letterboxdScopeProvider),
        'letterboxd:v1:["https://jelly.test/web?#","user"]');
    user.become(null);
    expect(c.read(letterboxdScopeProvider), isNull);
    expect(anilistScopeFor(c.read(_ref)), isNull);
  });

  test('two servers share the person, not the queue', () async {
    final (c, user) = await open(a);
    await c.read(profilesProvider.notifier).save(both);
    List<String?> person() => [
          c.read(letterboxdScopeProvider),
          c.read(viewingLogStoreProvider)!.scope,
          c.read(watchMarkStoreProvider)!.scope,
          c.read(seanceVenueStoreProvider)!.scope,
          anilistScopeFor(c.read(_ref)),
        ];
    final onA = person();
    final queueA = anilistServerScopeFor(c.read(_ref));
    user.become(b);
    expect(person(), onA);
    expect(anilistServerScopeFor(c.read(_ref)), isNot(queueA));
  });

  test('Upcoming follows are shared, its timeline is not', () async {
    final (c, _) = await open(a);
    final db = c.read(appDatabaseProvider);
    final onA = UpcomingStore(db, 'p');
    final onB = UpcomingStore(db, 'p', serverKey: 'b');
    await onA.saveSettings(
        const UpcomingSettings(enabled: true, region: 'FR', byMonth: false));
    await onA.saveCache(
        UpcomingCache(at: DateTime(2026), signature: 'x', entries: const []));
    expect((await onB.settings(defaultRegion: 'US')).region, 'FR');
    expect(await onB.cache(), isNull);
    expect(await db.getSetting('cache', scope: onA.scope), isNotNull);
    // Le profil sert aussi à la page elle-même.
    expect(c.read(upcomingStoreProvider)!.scope,
        'kinos:v1:["a","moi"]:upcoming:v1');
    expect(KinosProfile.single(a).id, '["a","moi"]');
  });
}
