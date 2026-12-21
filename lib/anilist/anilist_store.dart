import 'dart:convert';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'mapping.dart';

String anilistProfileScope(
        {required String serverId,
        required String url,
        required String userId}) =>
    'anilist:v1:${profileIdFor(serverId: serverId, url: url, userId: userId)}';

/// La valeur la plus récente de [keys] : une correction vaut pour l'œuvre
/// (clé partagée entre serveurs) et pour le titre de ce serveur. À égalité,
/// et pour les corrections d'avant les dates, la première clé l'emporte.
Future<(String, Map<String, dynamic>)?> latestSetting(
    AppDatabase db, String scope, List<String> keys) async {
  (String, Map<String, dynamic>)? latest;
  int at((String, Map<String, dynamic>) row) =>
      row.$2['at'] is int ? row.$2['at'] as int : 0;
  for (final key in keys) {
    final row = await db.getSetting(key, scope: scope);
    if (row == null) continue;
    try {
      if (jsonDecode(row.value) case final Map<String, dynamic> value) {
        final found = (key, value);
        if (latest == null || at(found) > at(latest)) latest = found;
      }
    } on FormatException {
      continue;
    }
  }
  return latest;
}

class AnilistScopeChanged implements Exception {
  const AnilistScopeChanged();
}

class SavedAnilistLink {
  final int id;
  final bool confirmed;
  const SavedAnilistLink(this.id, this.confirmed);
}

class AnilistStore {
  final AppDatabase db;
  final String scope;

  /// Le serveur ouvert, vide pour celui d'origine du profil.
  final String serverKey;
  AnilistStore(this.db, this.scope, {this.serverKey = ''});

  String _localKey(AnilistTarget target) => serverKey.isEmpty
      ? target.identity
      : '$serverKey:${target.identity}';

  Future<SavedAnilistLink?> read(AnilistTarget target) async {
    final row = await latestSetting(db, scope, [
      _localKey(target),
      if (target.sharedIdentity case final shared?) shared,
    ]);
    if (row == null) return null;
    final (key, data) = row;
    final id = positiveId(data['id']);
    if (id == null) return null;
    // Venue d'un autre serveur, l'œuvre est la même : ses autres
    // identifiants peuvent différer d'une bibliothèque à l'autre.
    final elsewhere = key != _localKey(target) &&
        data['server'] is String &&
        data['server'] != serverKey;
    return SavedAnilistLink(
        id,
        data['fingerprint'] == target.fingerprint ||
            (elsewhere &&
                (target.kind != AnilistTargetKind.season ||
                    data['source'] == target.seasonSource)));
  }

  Future<void> save(AnilistTarget target, int id,
      {bool Function()? isCurrent}) async {
    if (id <= 0) throw ArgumentError.value(id);
    await db.transaction(() async {
      if (isCurrent != null && !isCurrent()) throw const AnilistScopeChanged();
      final value = jsonEncode({
        'id': id,
        'fingerprint': target.fingerprint,
        'server': serverKey,
        'source': target.seasonSource,
        'at': DateTime.now().millisecondsSinceEpoch,
      });
      for (final key in [_localKey(target), target.sharedIdentity].nonNulls) {
        await db.setSetting(key, value, scope: scope);
      }
      if (isCurrent != null && !isCurrent()) throw const AnilistScopeChanged();
    });
  }

  Future<void> remove(AnilistTarget target,
      {bool Function()? isCurrent}) async {
    await db.transaction(() async {
      if (isCurrent != null && !isCurrent()) throw const AnilistScopeChanged();
      for (final key in [_localKey(target), target.sharedIdentity].nonNulls) {
        await db.deleteSetting(key, scope: scope);
      }
      if (isCurrent != null && !isCurrent()) throw const AnilistScopeChanged();
    });
  }
}
