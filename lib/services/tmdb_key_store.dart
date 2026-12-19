import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'package:kinos/services/platform_secure_storage.dart';

/// La clé TMDB facultative de l'utilisateur, dans le coffre du système
/// comme les autres identifiants (jamais dans SharedPreferences). Une par
/// installation : ce n'est pas un compte, juste un accès à l'API.
class TmdbKeyStore {
  const TmdbKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ?? platformSecureStorage;

  final FlutterSecureStorage _storage;
  static const _key = 'tmdb:apiKey';

  Future<String?> read() async {
    final value = (await _storage.read(key: _key))?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  Future<void> save(String key) => _storage.write(key: _key, value: key.trim());

  Future<void> delete() => _storage.delete(key: _key);
}

final tmdbKeyStoreProvider =
    Provider<TmdbKeyStore>((ref) => const TmdbKeyStore());

final tmdbApiKeyProvider =
    FutureProvider<String?>((ref) => ref.watch(tmdbKeyStoreProvider).read());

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
