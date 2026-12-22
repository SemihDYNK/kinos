import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/stats/bulk_marks.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/stats/viewing_stats.dart';
import 'package:kinos/stats/watch_date/watch_date.dart';
import 'package:kinos/stats/wrapped/wrapped_data.dart';

import '../plex/plex_support.dart';

/// Un film du serveur [server], d'une heure, vu à [at].
ViewingEvent film(int id, DateTime at,
        {String server = '',
        Set<ViewingSource> sources = const {ViewingSource.jellyfin},
        DatePrecision precision = DatePrecision.day}) =>
    ViewingEvent(
        identity: 'tmdb:movie:$id',
        kind: 'movie',
        title: 'Film $id',
        tmdbId: id,
        at: at,
        runtimeSeconds: 3600,
        sources: sources,
        servers: {server},
        jellyfinId: '$id',
        jellyfinServer: server,
        precision: precision);

void main() {
  // Un profil né sur Plex : la clé de ce serveur est vide.
  final onPlex = KinosProfile.single(plexAccount());
  final bulk = DateTime(2024, 12, 22, 18, 30);

  /// [count] films marqués à [every] secondes d'intervalle.
  List<ViewingEvent> batch(int count,
          {DateTime? from, int every = 5, String server = '', int first = 1}) =>
      [
        for (var i = 0; i < count; i++)
          film(first + i, (from ?? bulk).add(Duration(seconds: every * i)),
              server: server)
      ];

  int marked(List<ViewingEvent> events, [KinosProfile? profile]) =>
      withoutBulkMarks(events, profile ?? onPlex)
          .where((e) => !e.knowsYear)
          .length;

  test('à partir de quatre titres à la suite', () {
    expect(marked(batch(3)), 0);
    expect(marked(batch(4)), 4);
    // Un long lot dépasse la minute : il reste un seul lot.
    expect(marked(batch(430)), 430);
    // Parcourus en avance rapide, peut-être : leur date est vraie.
    expect(marked(batch(10, every: 61)), 0);
  });

  test('les autres serveurs et les autres sources ne sont pas concernés', () {
    expect(marked(batch(9, server: 'jelly')), 0);
    expect(marked(batch(9, server: 'plex-def')), 9);
    final midnight = DateTime(2024, 12, 22);
    expect(
        marked([
          for (var i = 1; i < 9; i++)
            film(i, midnight, sources: const {ViewingSource.letterboxd})
        ]),
        0);
    expect(
        marked([
          for (var i = 1; i < 9; i++)
            film(i, bulk,
                sources: const {ViewingSource.jellyfin, ViewingSource.kinos})
        ]),
        0);
  });

  test('un jour ou un mois choisi dans Kinos garde ses séances', () {
    expect(
        marked(
            [for (var i = 1; i < 9; i++) film(i, noon(DateTime(2024, 3, 4)))]),
        0);
    expect(
        marked([
          for (var i = 1; i < 9; i++)
            film(i, bulk, precision: DatePrecision.month)
        ]),
        0);
  });

  test('un titre qui a une vraie séance n’en gagne pas une autre', () {
    final real = film(2, DateTime(2023, 5, 1, 21));
    final events = withoutBulkMarks([real, ...batch(5)], onPlex);
    expect(events.length, 5);
    expect(events.where((e) => e.tmdbId == 2).single.at, real.at);
    // Marqué deux fois en masse : vu une fois.
    expect(
        withoutBulkMarks([
          ...batch(5),
          ...batch(5, from: DateTime(2025, 6, 13, 9)),
        ], onPlex)
            .length,
        5);
  });

  test('vus depuis toujours, sans heure, ni jour, ni année', () {
    final events = withoutBulkMarks([
      film(90, DateTime(2024, 1, 5, 21)),
      film(91, DateTime(2024, 1, 5, 23)),
      ...batch(40),
    ], onPlex);
    final ever = computeStats(events, const {}, const StatsPeriod());
    expect((ever.films, ever.seconds), (42, 7200));
    expect(ever.days.keys, [DateTime(2024, 1, 5)]);
    expect(ever.busiestDay!.titles, 2);
    final year = computeStats(events, const {}, const StatsPeriod(year: 2024));
    expect((year.films, year.seconds), (2, 7200));
    expect(year.busiestBucket, 0);
    final wrapped = computeWrapped(events, const {}, 2024);
    expect(wrapped.stats.films, 2);
  });

  test('un journal fait seulement de marquages', () {
    final events = withoutBulkMarks(batch(6), onPlex);
    final ever = computeStats(events, const {}, const StatsPeriod());
    expect((ever.films, ever.seconds), (6, 0));
    expect(ever.years, isEmpty);
    expect(ever.busiestBucket, isNull);
    expect(computeWrapped(events, const {}, 2024).stats.isEmpty, isTrue);
  });

  group('parcourus en avance rapide', () {
    List<int> seconds(List<ViewingEvent> events) =>
        [for (final e in atRealPace(events, onPlex)) e.seconds];

    test('le temps passé, pas la durée', () {
      final run = batch(4, every: 120);
      expect(seconds(run), [120, 120, 120, 120]);
      final events = atRealPace(run, onPlex);
      expect(events.map((e) => (e.key, e.completed, e.precision)),
          run.map((e) => (e.key, true, DatePrecision.day)));
      // Une vraie séance le même jour garde sa durée.
      expect(seconds([...run, film(9, DateTime(2024, 12, 22, 21))]),
          [120, 120, 120, 120, 3600]);
    });

    test('une vraie soirée garde ses durées', () {
      // Générique et introduction passés.
      expect(seconds(batch(6, every: 3000)), everyElement(3600));
      expect(seconds(batch(3, every: 120)), everyElement(3600));
      expect(
          seconds(batch(6, every: 120, server: 'jelly')), everyElement(3600));
    });

    test('un titre marqué en masse reste sans heures', () {
      final events = atRealPace(withoutBulkMarks(batch(6), onPlex), onPlex);
      expect(events.map((e) => (e.seconds, e.knowsYear)),
          everyElement((0, false)));
    });
  });

  test('« date inconnue » choisie dans Kinos reste hors du journal', () {
    final mark = WatchMark.fromJson({'t': 0, 'p': 'unknown'})!;
    expect(mark.precision, isNull);
    final at = DateTime.fromMillisecondsSinceEpoch(0);
    expect(withMark(film(1, at), at, mark), isNull);
  });
}
