import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/profile_tiles.dart';
import 'package:kinos/providers/auth_provider.dart';
import 'package:kinos/providers/shared_provider.dart';

import '../profiles/kinos_profile_test.dart' show account;
import '../support/fake_secure_storage_platform.dart';

AccountModel used(String server, String user, int day) =>
    account(server, user).copyWith(lastUsed: DateTime(2026, 12, day));

final a = used('a', 'moi', 1);
final other = used('a', 'lea', 5);
final b = used('b', 'moi-chez-b', 9);
final both = KinosProfile.single(a)
    .copyWith(servers: [ProfileServer.of(a), ProfileServer.of(b)]);

void main() {
  test('two linked accounts make one tile, on the last used server', () {
    final tiles = profileTiles([a, other, b], [both]);
    expect(tiles, hasLength(2));
    expect(tiles.first.account.id, 'moi-chez-b');
    expect(tiles.first.accounts.map((a) => a.id), ['moi', 'moi-chez-b']);
    expect(tiles.last.account.id, 'lea');
  });

  test("name and photo stay the profile's on another server", () {
    final tile = profileTiles([a, b], [both]).single;
    expect((tile.shown.name, tile.shown.avatar), ('Nom moi', 'photo-moi'));
    // Le compte qui s'ouvre garde les siens.
    expect(tile.account.name, 'Nom moi-chez-b');
    // Origine retirée : ce que le profil a retenu.
    final left = both.copyWith(servers: [ProfileServer.of(b)]);
    expect(profileTiles([b], [left]).single.shown.name, 'Nom moi');
  });

  test('without a linked server, one tile per account', () {
    final tiles = profileTiles([a, other, b], const []);
    expect(tiles.map((t) => t.shown.id), ['moi', 'lea', 'moi-chez-b']);
    expect(tiles.map((t) => t.shown.name), [a.name, other.name, b.name]);
  });

  test('reordering keeps linked accounts together', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    FakeSecureStoragePlatform.install();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
    addTearDown(container.dispose);
    final shared = container.read(sharedUtilityProvider);
    await shared.getAccounts();
    await shared.saveAccounts([a, other, b]);
    await container.read(profilesProvider.notifier).save(both);
    final auth = container.read(authProvider.notifier);
    await auth.getSavedAccounts();
    auth.reOrderUsers(1, 0);
    await shared.updateAccounts((saved) => saved);
    expect((await shared.getAccounts()).map((a) => a.id),
        ['lea', 'moi', 'moi-chez-b']);
  });
}
