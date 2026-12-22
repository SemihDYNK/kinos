import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/letterboxd/letterboxd_providers.dart'
    show letterboxdScopeProvider;
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/providers/database_provider.dart';

import 'awards.dart';
import 'history_model.dart';

/// Après combien de temps un résultat qui peut encore changer (série en
/// cours, date de sortie inconnue) est relu, en arrière-plan.
const seanceCacheOpenFor = Duration(days: 7);

/// Ce qu'on a lu d'une séance auprès du serveur et de Seerr, gardé sur le
/// disque : sa matière et son lieu. Le reste vient du journal, qui est local.
class CachedSeance {
  const CachedSeance({
    required this.fingerprint,
    required this.venue,
    required this.readAt,
    this.special,
    this.prizes = const [],
    this.detail,
    this.release,
    this.runtime,
    this.ratingIdentity,
    this.open = false,
  });

  /// Ce dont le résultat dépend côté journal ([seanceFingerprint]).
  final String fingerprint;
  final SeanceVenue venue;
  final SeanceSpecial? special;
  final List<SeancePrize> prizes;
  final String? detail;
  final DateTime? release;
  final int? runtime;

  /// La note de la série entière, sur le ticket de fin de série.
  final String? ratingIdentity;

  /// Peut encore changer : à relire après [seanceCacheOpenFor].
  final bool open;
  final DateTime readAt;

  bool expired(DateTime now) =>
      open && now.difference(readAt) > seanceCacheOpenFor;

  /// La séance du journal, avec ce qui avait été lu.
  Seance apply(Seance seance,
          {required SeanceVenue? chosen, required bool onPlex, int? rating}) =>
      seance.copyWith(
          rating: rating,
          venue: chosen ?? venue,
          onPlex: onPlex,
          special: special,
          prizes: prizes,
          specialDetail: detail,
          release: release,
          runtimeMinutes: runtime,
          clearSpecial: special == null);

  String encode() => jsonEncode({
        'f': fingerprint,
        'v': venue.name,
        't': readAt.millisecondsSinceEpoch,
        if (special != null) 's': special!.name,
        if (prizes.isNotEmpty) 'p': [for (final p in prizes) p.name],
        if (detail != null) 'd': detail,
        if (release != null) 'r': release!.millisecondsSinceEpoch,
        if (runtime != null) 'm': runtime,
        if (ratingIdentity != null) 'i': ratingIdentity,
        if (open) 'o': true,
      });

  static CachedSeance? decode(String? value) {
    if (value == null) return null;
    try {
      final json = jsonDecode(value) as Map<String, dynamic>;
      DateTime date(Object? ms) =>
          DateTime.fromMillisecondsSinceEpoch(ms as int);
      return CachedSeance(
        fingerprint: json['f'] as String,
        venue: SeanceVenue.values.byName(json['v'] as String),
        readAt: date(json['t']),
        special: SeanceSpecial.values.asNameMap()[json['s']],
        prizes: [
          for (final name in json['p'] as List? ?? const [])
            if (SeancePrize.values.asNameMap()[name] case final prize?) prize
        ],
        detail: json['d'] as String?,
        release: json['r'] == null ? null : date(json['r']),
        runtime: json['m'] as int?,
        ratingIdentity: json['i'] as String?,
        open: json['o'] == true,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Ce qui, changé, demande de relire une séance : sa date, ses sources, le
/// lieu choisi, et si Seerr est là pour dater la sortie.
String seanceFingerprint(Seance s,
        {required SeanceVenue? chosen, required bool seerr}) =>
    [
      s.event.at.millisecondsSinceEpoch,
      (s.event.sources.map((e) => e.name).toList()..sort()).join('+'),
      s.event.tmdbId ?? '',
      chosen?.name ?? '',
      seerr ? 1 : 0,
    ].join('|');

/// Les séances lues, par profil, dans la table `Settings`. Changer les
/// règles des matières demande de changer la version de la portée.
class SeanceCacheStore {
  SeanceCacheStore(this.db, String profileScope)
      : scope = '$profileScope:collection:v2';
  final AppDatabase db;
  final String scope;

  Future<Map<String, CachedSeance>> all() async => {
        for (final row in await db.getSettingsForScope(scope).get())
          if (CachedSeance.decode(row.value) case final entry?) row.key: entry
      };

  Future<void> addAll(Map<String, CachedSeance> entries) =>
      db.transaction(() async {
        for (final entry in entries.entries) {
          await db.setSetting(entry.key, entry.value.encode(), scope: scope);
        }
      });
}

final seanceCacheStoreProvider = Provider.autoDispose<SeanceCacheStore?>((ref) {
  final scope = ref.watch(letterboxdScopeProvider);
  return scope == null
      ? null
      : SeanceCacheStore(ref.watch(appDatabaseProvider),
          scope.replaceFirst('letterboxd:', 'kinos:'));
});

final seanceCacheProvider =
    FutureProvider.autoDispose<Map<String, CachedSeance>>((ref) async =>
        await ref.watch(seanceCacheStoreProvider)?.all() ?? const {});
