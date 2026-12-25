import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/models/seerr_credentials_model.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/seerr/seerr_sign_in.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account, open;
import '../support/fake_secure_storage_platform.dart';

const _mine = SeerrCredentialsModel(
    serverUrl: 'http://seerr.maison.test',
    apiKey: 'essai',
    customHeaders: {'X-Porte': 'entree'});
const _other = 'https://seerr.autre.test';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  late TestUser user;

  setUp(() async {
    FakeSecureStoragePlatform.install();
    final known = account('a', 'moi', url: 'https://a.test')
        .copyWith(seerrCredentials: _mine);
    (container, user) = await open(known);
    await container.read(sharedUtilityProvider).addAccount(known);
  });

  SeerrCredentialsModel? inMemory() =>
      container.read(userProvider)?.seerrCredentials;

  /// Ce que le trousseau garde, une fois les écritures finies.
  Future<SeerrCredentialsModel?> onDisk() async {
    final accounts = container.read(sharedUtilityProvider);
    await accounts.updateAccounts((saved) => saved);
    return (await accounts.getAccounts()).single.seerrCredentials;
  }

  test('l\'adresse du compte passe avant celle d\'une autre personne', () {
    expect(seerrAddressFor(_other, typed: false, saved: _mine),
        'http://seerr.maison.test');
    expect(seerrAddressFor(_other, typed: true, saved: _mine), _other);
    expect(seerrAddressFor(_other, typed: false), _other);
    expect(
        seerrAddressFor(_other,
            typed: false, saved: const SeerrCredentialsModel()),
        _other);
  });

  test('la clé enregistrée sert toujours, sans rien demander', () async {
    final opened = await openSeerrSession(user,
        url: 'http://seerr.maison.test/',
        saved: _mine,
        authenticate: () => fail('aucune connexion'));
    expect(opened, isFalse);
    expect(inMemory()?.apiKey, 'essai');
  });

  test('un autre Seerr qui refuse n\'efface pas la clé du premier', () async {
    await expectLater(
        openSeerrSession(user, url: _other, saved: _mine,
            authenticate: () async {
          // Rien du premier Seerr ne part vers l'autre.
          expect(inMemory()?.serverUrl, _other);
          expect(inMemory()?.apiKey, isEmpty);
          expect(inMemory()?.customHeaders, isEmpty);
          throw StateError('refusé');
        }),
        throwsStateError);
    for (final kept in [inMemory(), await onDisk()]) {
      expect(kept?.serverUrl, 'http://seerr.maison.test');
      expect(kept?.apiKey, 'essai');
      expect(kept?.customHeaders, {'X-Porte': 'entree'});
    }
  });

  test('un autre Seerr qui accepte remplace le premier', () async {
    final opened = await openSeerrSession(user,
        url: _other, saved: _mine, authenticate: () async => 'session');
    expect(opened, isTrue);
    for (final kept in [inMemory(), await onDisk()]) {
      expect(kept?.serverUrl, _other);
      expect(kept?.apiKey, isEmpty);
      expect(kept?.sessionCookie, 'session');
    }
  });
}
