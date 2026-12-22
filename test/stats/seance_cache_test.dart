import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/stats/history/awards.dart';
import 'package:kinos/stats/history/history_model.dart';
import 'package:kinos/stats/history/seance_cache.dart';
import 'package:kinos/stats/viewing_log.dart';

Seance _seance() => Seance(
    event: ViewingEvent(
        identity: 'tmdb:movie:1',
        kind: 'movie',
        title: 'Dune',
        at: DateTime(2026, 1, 1),
        tmdbId: 1,
        sources: const {ViewingSource.letterboxd}),
    venue: SeanceVenue.home,
    number: 1);

void main() {
  test('un résultat gardé revient du disque et s\'applique à la séance',
      () async {
    final container = ProviderContainer(overrides: [
      appDatabaseProvider
          .overrideWith((ref) => AppDatabase(ref, NativeDatabase.memory()))
    ]);
    addTearDown(container.dispose);
    final db = container.read(appDatabaseProvider);
    addTearDown(db.close);
    final store = SeanceCacheStore(db, 'kinos:profil');
    final print = seanceFingerprint(_seance(), chosen: null, seerr: true);
    await store.addAll({
      'a': CachedSeance(
          fingerprint: print,
          venue: SeanceVenue.cinema,
          special: SeanceSpecial.preview,
          prizes: const [SeancePrize.palme, SeancePrize.cesar],
          detail: '2 jours avant la sortie',
          release: DateTime(2026, 1, 3),
          runtime: 155,
          readAt: DateTime(2026, 1, 1)),
    });
    final read = (await store.all())['a']!;
    expect(read.fingerprint, print);
    final seance = read.apply(_seance(), chosen: null, onPlex: false);
    expect(seance.venue, SeanceVenue.cinema);
    expect(seance.special, SeanceSpecial.preview);
    expect(seance.prizes, [SeancePrize.palme, SeancePrize.cesar]);
    expect(seance.runtimeMinutes, 155);
    // Fixé : jamais relu.
    expect(read.expired(DateTime(2030)), isFalse);
  });

  test('un lieu choisi demande une relecture, une série en cours expire', () {
    final base = seanceFingerprint(_seance(), chosen: null, seerr: true);
    expect(
        seanceFingerprint(_seance(), chosen: SeanceVenue.cinema, seerr: true),
        isNot(base));
    final open = CachedSeance(
        fingerprint: base,
        venue: SeanceVenue.home,
        open: true,
        readAt: DateTime(2026, 1, 1));
    expect(open.expired(DateTime(2026, 1, 2)), isFalse);
    expect(open.expired(DateTime(2026, 1, 20)), isTrue);
  });
}
