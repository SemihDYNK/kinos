import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/services/platform_secure_storage.dart';

final _log = Logger('TMDB');

/// La clé TMDB facultative de l'utilisateur, dans le coffre du système
/// comme les autres identifiants (jamais dans SharedPreferences). Une par
/// profil Kinos, comme Letterboxd et AniList.
class TmdbKeyStore {
  const TmdbKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ?? platformSecureStorage;

  final FlutterSecureStorage _storage;

  /// Avant les profils à plusieurs serveurs : une seule clé par appareil.
  static const _deviceKey = 'tmdb:apiKey';
  static String keyFor(String profileId) => '$_deviceKey:$profileId';

  Future<String?> _value(String key) async {
    final value = (await _storage.read(key: key))?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  Future<String?> read(String profileId) => _value(keyFor(profileId));

  Future<void> save(String profileId, String key) =>
      _storage.write(key: keyFor(profileId), value: key.trim());

  Future<void> delete(String profileId) =>
      _storage.delete(key: keyFor(profileId));

  /// Donne une fois la clé de l'appareil à chacun de [profileIds], puis
  /// l'efface. Elle reste tant qu'une copie n'a pas été relue.
  Future<void> migrate(Iterable<String> profileIds) async {
    final ids = profileIds.toSet();
    if (ids.isEmpty) return;
    final shared = await _value(_deviceKey);
    if (shared == null) return;
    for (final id in ids) {
      if (await read(id) != null) continue;
      await save(id, shared);
      if (await read(id) != shared) {
        throw StateError('Clé TMDB non recopiée');
      }
    }
    await _storage.delete(key: _deviceKey);
  }
}

final tmdbKeyStoreProvider =
    Provider<TmdbKeyStore>((ref) => const TmdbKeyStore());

/// La clé du profil ouvert, la même sur tous ses serveurs.
final tmdbApiKeyProvider = FutureProvider<String?>((ref) async {
  final profile = ref.watch(currentProfileProvider.select((p) => p?.id));
  if (profile == null) return null;
  final store = ref.watch(tmdbKeyStoreProvider);
  try {
    final profiles = ref.read(profilesProvider.notifier);
    final accounts = await ref.read(sharedUtilityProvider).getAccounts();
    await store.migrate([
      profile,
      for (final account in accounts)
        (profiles.ownerOf(account) ?? KinosProfile.single(account)).id,
    ]);
  } catch (error) {
    // Retenté à la prochaine ouverture : l'ancienne clé est toujours là.
    _log.warning('Clé TMDB de l\'appareil non recopiée', error);
  }
  return store.read(profile);
});

/// Une requête à l'API v3 de TMDB : la clé API (32 caractères) passe dans
/// l'adresse, le jeton de lecture (v4, bien plus long) dans l'en-tête.
Future<http.Response> tmdbGet(String key, String path,
    [Map<String, String> query = const {}]) {
  final bearer = key.length > 40;
  final uri = Uri.https('api.themoviedb.org', '/3$path', {
    ...query,
    if (!bearer) 'api_key': key,
  });
  return http.get(uri, headers: {
    'Accept': 'application/json',
    if (bearer) 'Authorization': 'Bearer $key',
  }).timeout(const Duration(seconds: 12));
}

/// Vérifie la clé : TMDB répond 200 à sa configuration si elle est valable.
Future<bool> tmdbKeyWorks(String key) async {
  try {
    final response = await tmdbGet(key.trim(), '/configuration');
    return response.statusCode == 200 && jsonDecode(response.body) is Map;
  } catch (_) {
    return false;
  }
}
