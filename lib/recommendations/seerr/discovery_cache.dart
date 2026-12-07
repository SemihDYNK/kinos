import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:kinos/models/syncing/database_item.dart';

class DiscoveryCache {
  final AppDatabase db;
  final String scope;
  final Duration maxAge;
  final DateTime Function() now;
  DiscoveryCache(this.db, this.scope, this.maxAge, {DateTime Function()? clock})
      : now = clock ?? DateTime.now;

  /// Le contenu brut et sa date d'écriture, `null` s'il est absent ou
  /// périmé.
  Future<({String payload, DateTime capturedAt})?> readRaw(String key) async {
    final time = now();
    final row = await (db.select(db.discoveryCacheEntries)
          ..where((t) =>
              t.scope.equals(scope) &
              t.cacheKey.equals(key) &
              t.expiresAt.isBiggerThanValue(time) &
              t.capturedAt.isBiggerThanValue(time.subtract(maxAge))))
        .getSingleOrNull();
    return row == null
        ? null
        : (payload: row.payload, capturedAt: row.capturedAt);
  }

  Future<Map<String, dynamic>?> read(String key) async {
    final row = await readRaw(key);
    if (row == null) return null;
    try {
      return jsonDecode(row.payload) as Map<String, dynamic>;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<void> writeRaw(String key, String payload, {Duration? ttl}) async {
    final time = now();
    await db.into(db.discoveryCacheEntries).insertOnConflictUpdate(
        DiscoveryCacheEntriesCompanion.insert(
            scope: scope,
            cacheKey: key,
            payload: payload,
            capturedAt: time,
            expiresAt: time.add(ttl ?? maxAge)));
  }

  Future<void> write(String key, Map<String, dynamic> payload,
          {Duration? ttl}) =>
      writeRaw(key, jsonEncode(payload), ttl: ttl);

  /// Redate une entrée sans la réécrire.
  Future<void> touch(String key) async {
    final time = now();
    await (db.update(db.discoveryCacheEntries)
          ..where((t) => t.scope.equals(scope) & t.cacheKey.equals(key)))
        .write(DiscoveryCacheEntriesCompanion(
            capturedAt: Value(time), expiresAt: Value(time.add(maxAge))));
  }

  Future<void> delete(String key) async {
    await (db.delete(db.discoveryCacheEntries)
          ..where((t) => t.scope.equals(scope) & t.cacheKey.equals(key)))
        .go();
  }

  Future<void> prune() async {
    await (db.delete(db.discoveryCacheEntries)
          ..where((t) =>
              t.scope.equals(scope) & t.expiresAt.isSmallerThanValue(now())))
        .go();
  }
}
