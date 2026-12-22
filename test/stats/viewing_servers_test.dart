import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/letterboxd/letterboxd_matching.dart';
import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/stats/viewing_backfill.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/stats/watch_date/watch_date.dart';

const _jellyfin = {ViewingSource.jellyfin};

ViewingEvent film(String server, String id, DateTime at,
        {int? tmdb,
        String title = 'Dune',
        Set<ViewingSource> sources = _jellyfin,
        List<String> genres = const [],
        int? runtime}) =>
    ViewingEvent(
        identity: tmdb != null
            ? 'tmdb:movie:$tmdb'
            : server.isEmpty
                ? 'jellyfin:$id'
                : 'jellyfin:$server:$id',
        kind: 'movie',
        title: title,
        at: at,
        sources: sources,
        servers: {server},
        jellyfinId: id,
        jellyfinServer: server,
        tmdbId: tmdb,
        genres: genres,
        runtimeSeconds: runtime,
        year: 2021);

ViewingEvent episode(String server, String id, DateTime at,
        {int number = 3, String series = 'Dark', int? seriesTmdb}) =>
    ViewingEvent(
        identity: server.isEmpty ? 'jellyfin:$id' : 'jellyfin:$server:$id',
        kind: 'episode',
        title: 'Épisode',
        seriesTitle: series,
        season: 1,
        episode: number,
        at: at,
        sources: _jellyfin,
        servers: {server},
        jellyfinId: id,
        jellyfinServer: server,
        seriesTmdbId: seriesTmdb);

void main() {
  late ProviderContainer container;
  late AppDatabase db;
  late ViewingLogStore store;
  setUp(() {
    container = ProviderContainer();
    db = AppDatabase(
        container.read(Provider<Ref>((r) => r)), NativeDatabase.memory());
    store = ViewingLogStore(db, 'p');
  });
  tearDown(() async {
    await db.close();
    container.dispose();
  });
  final march = DateTime(2026, 3, 1, 21);
  Future<Set<String?>> keys() async =>
      {for (final e in await store.all()) e.localKey};

  test('an old row belongs to the origin server', () {
    Map<String, Object?> row(List<String> sources) => {
          'i': 'tmdb:movie:1',
          'k': 'movie',
          'n': 'Dune',
          't': 0,
          'o': sources,
          'j': 'x',
          'tm': 1
        };
    for (final sources in [
      ['kinos'],
      ['jellyfin'],
      ['letterboxd', 'jellyfin']
    ]) {
      final event = ViewingEvent.fromJson(row(sources))!;
      expect(event.servers, {''});
      expect(event.localKey, 'jellyfin:x');
      // Et s'écrit comme avant.
      expect(jsonEncode(event.toJson()), jsonEncode(row(sources)));
    }
    final letterboxd = ViewingEvent.fromJson(row(['letterboxd']))!;
    expect(letterboxd.servers, isEmpty);
    expect(jsonEncode(letterboxd.toJson()), jsonEncode(row(['letterboxd'])));
    final onB = ViewingEvent.fromJson(film('b', 'x', march).toJson())!;
    expect(onB.servers, {'b'});
    expect(onB.jellyfinServer, 'b');
  });

  test('merge never pairs an id with the wrong server', () {
    final letterboxd = ViewingEvent(
        identity: 'tmdb:movie:1',
        kind: 'movie',
        title: 'Dune',
        at: march,
        sources: const {ViewingSource.letterboxd});
    final merged = letterboxd.merge(film('b', 'x', march, tmdb: 1));
    expect(merged.localKey, 'jellyfin:b:x');
    final both =
        film('', 'y', march, tmdb: 1).merge(film('b', 'x', march, tmdb: 1));
    expect(both.localKey, 'jellyfin:y');
    expect(both.servers, {'', 'b'});
  });

  test('replacing A keeps B, and a shared séance only loses A', () async {
    await store.addAll([
      film('', 'seul-a', march),
      film('b', 'seul-b', march),
      film('', 'commun-a', march, tmdb: 1),
      film('b', 'commun-b', march, tmdb: 1),
      film('', 'lu', march, tmdb: 2, sources: {ViewingSource.kinos}),
    ]);
    await store.replaceSource(ViewingSource.jellyfin, const [], server: '');
    final left = {for (final e in await store.all()) e.title: e};
    expect(await store.all(), hasLength(3));
    expect(await keys(), containsAll(['jellyfin:b:seul-b', 'jellyfin:lu']));
    expect(left, isNotEmpty);
    await store.replaceSource(ViewingSource.jellyfin, const [], server: 'b');
    expect(await keys(), {'jellyfin:lu'});
  });

  test('the same Jellyfin id on two servers: two ratings, two marks', () async {
    expect(ratingIdentity(movie: true, jellyfinId: 'x'), 'jellyfin:x');
    expect(ratingIdentity(movie: true, jellyfinId: 'x', serverKey: 'b'),
        'jellyfin:b:x');
    final marks = WatchMarkStore(db, 'p');
    final day = WatchMark(sent: march, precision: DatePrecision.day);
    await marks.putAll({'x': day});
    await marks.putAll(
        {'x': WatchMark(sent: march, precision: DatePrecision.year)},
        serverKey: 'https://b/');
    expect((await marks.all())['x']!.precision, DatePrecision.day);
    expect(await marks.all(), hasLength(1));
    expect((await marks.all(serverKey: 'https://b/'))['x']!.precision,
        DatePrecision.year);
    expect(await marks.all(serverKey: 'c'), isEmpty);
  });

  test('one episode on two servers, a day apart: one séance', () {
    final onA = episode('', '1', DateTime(2026, 3, 1));
    final next = episode('b', '9', DateTime(2026, 3, 2));
    final later = episode('b', '9', DateTime(2026, 3, 6));
    expect(workKeys(onA).intersection(workKeys(next)), isNotEmpty);
    expect(withoutNearDuplicates([next], [onA]), isEmpty);
    expect(withoutNearDuplicates([later], [onA]), hasLength(1));
    // Le titre traduit d'un côté : le TMDB de la série les relie.
    expect(
        sameWork(episode('', '1', march, series: 'Les 100', seriesTmdb: 5),
            episode('b', '9', march, series: 'The 100', seriesTmdb: 5)),
        isTrue);
    // Même titre, deux séries.
    expect(
        sameWork(episode('', '1', march, series: 'The Office', seriesTmdb: 5),
            episode('b', '9', march, series: 'The Office', seriesTmdb: 6)),
        isFalse);
    expect(sameWork(onA, episode('', '2', march)), isFalse);
    // Sans numéro (0 chez Jellyfin), rien ne les relie.
    expect(
        sameWork(episode('', '1', march, number: 0),
            episode('b', '9', march, number: 0)),
        isFalse);
  });

  test('an unrelated title with the same Jellyfin id is another work', () {
    expect(
        sameWork(film('', 'x', march, title: 'Dune'),
            film('b', 'x', march, title: 'Oslo')),
        isFalse);
  });

  test('rereading A keeps B, and does not count its séances twice', () async {
    await store.addAll([
      film('b', 'dune-b', march.add(const Duration(days: 1)), tmdb: 1),
      film('b', 'oslo', march, title: 'Oslo'),
      film('', 'retiré', march, title: 'Retiré'),
    ]);
    await store.replaceServer('',
        before: await store.all(),
        letterboxd: const [],
        jellyfin: [
          film('', 'dune', march, tmdb: 1),
          film('', 'heat', march, title: 'Heat'),
        ]);
    expect(await keys(),
        {'jellyfin:b:dune-b', 'jellyfin:b:oslo', 'jellyfin:heat'});
  });

  test('an episode Kinos noted earlier learns its series', () async {
    final noted = ViewingEvent(
        identity: 'jellyfin:pilote',
        kind: 'episode',
        title: 'Épisode',
        seriesTitle: 'Dark',
        season: 1,
        episode: 3,
        at: march,
        watchedSeconds: 1200,
        completed: false,
        sources: const {ViewingSource.kinos},
        jellyfinId: 'pilote');
    // Lu par Jellyfin le lendemain, et des semaines plus tard.
    for (final later in const [Duration(hours: 5), Duration(days: 40)]) {
      await store.addAll([noted]);
      await store.replaceServer('', before: await store.all(), jellyfin: [
        episode('', 'pilote', march.add(later), seriesTmdb: 70)
      ]);
      final kinos = (await store.all())
          .singleWhere((e) => e.sources.contains(ViewingSource.kinos));
      expect(kinos.seriesTmdbId, 70);
      expect(kinos.watchedSeconds, 1200);
      expect(kinos.completed, isFalse);
      expect(kinos.sources, {ViewingSource.kinos});
      expect(kinos.servers, {''});
      expect(kinos.at, march);
      await db.delete(db.settings).go();
    }
  });

  test('a Letterboxd film replaces what every server said of it', () async {
    await store.addAll([
      film('b', 'x', march, tmdb: 1),
      film('', 'y', march, tmdb: 1),
    ]);
    final letterboxd = ViewingEvent(
        identity: 'tmdb:movie:1',
        kind: 'movie',
        title: 'Dune',
        at: DateTime(2026, 3, 1),
        tmdbId: 1,
        sources: const {ViewingSource.letterboxd});
    for (var i = 0; i < 2; i++) {
      await store.replaceServer('',
          before: await store.all(),
          letterboxd: [letterboxd],
          jellyfin: [film('', 'y', march, tmdb: 1)]);
      final event = (await store.all()).single;
      expect(event.sources, {ViewingSource.letterboxd});
      expect(event.at, DateTime(2026, 3, 1));
    }
  });

  test('a Letterboxd film of another server keeps what was known', () {
    final snapshot = LetterboxdSnapshot(records: [
      LetterboxdRecord(
          LetterboxdFilm(
              uri: 'https://letterboxd.com/film/dune/',
              title: 'Dune',
              year: 2021,
              viewings: [DateTime(2026, 3, 1)]),
          work: const LetterboxdWork(
              title: 'Dune', jellyfinId: 'x', tmdbId: 1, traits: []))
    ]);
    final known = film('', 'x', march,
        tmdb: 1,
        sources: {ViewingSource.letterboxd},
        genres: ['Science-fiction'],
        runtime: 9300);
    // Relu depuis B : le film est chez A, B ne le connaît pas.
    final event =
        letterboxdViewings(snapshot, serverKey: 'b', known: [known]).single;
    expect(event.genres, ['Science-fiction']);
    expect(event.runtimeSeconds, 9300);
    expect(event.localKey, 'jellyfin:x');
  });

  test('a Letterboxd match is only seen on its own server', () {
    final record = LetterboxdRecord(
        const LetterboxdFilm(uri: 'https://letterboxd.com/film/x/', title: 'X'),
        work: LetterboxdWork.fromJson(const LetterboxdWork(
            title: 'X',
            jellyfinId: 'x',
            jellyfinServer: 'b',
            traits: []).toJson()));
    expect(record.work!.identity, 'jellyfin:b:x');
    expect(letterboxdWatchedLibraryIds([record], const []), isEmpty);
    expect(
        letterboxdWatchedLibraryIds([record], const [], serverKey: 'b'), {'x'});
    // Une fiche enregistrée avant ne change pas.
    expect(
        const LetterboxdWork(title: 'X', jellyfinId: 'x', traits: [])
            .toJson()
            .containsKey('jellyfinServer'),
        isFalse);
  });

  group('une critique Letterboxd rejoint la séance de Kinos', () {
    ViewingEvent seen(DateTime at, {int? tmdb = 1, bool completed = true}) =>
        ViewingEvent(
            identity: tmdb == null ? 'jellyfin:x' : 'tmdb:movie:$tmdb',
            kind: 'movie',
            title: 'Dune',
            at: at,
            watchedSeconds: 9000,
            completed: completed,
            sources: const {ViewingSource.kinos},
            jellyfinId: 'x',
            tmdbId: tmdb,
            year: 2021);
    ViewingEvent entry(DateTime day) => ViewingEvent(
        identity: 'tmdb:movie:1',
        kind: 'movie',
        title: 'Dune',
        at: DateTime(day.year, day.month, day.day),
        sources: const {ViewingSource.letterboxd},
        tmdbId: 1,
        year: 2021);
    Future<List<ViewingEvent>> log(
        List<ViewingEvent> kinos, List<ViewingEvent> letterboxd) async {
      await store.addAll(kinos);
      await store.replaceServer('',
          before: await store.all(), jellyfin: const [], letterboxd: letterboxd);
      return (await store.all())..sort((a, b) => a.at.compareTo(b.at));
    }

    test('écrite le jour même, le lendemain ou dans la semaine', () async {
      for (final days in [-1, 0, 1, 7]) {
        for (final e in await store.all()) {
          await db.deleteSetting(e.key, scope: store.scope);
        }
        final events = await log(
            [seen(march)], [entry(march.add(Duration(days: days)))]);
        expect(events, hasLength(1), reason: '$days jours');
        expect(events.single.at, march);
        expect(events.single.watchedSeconds, 9000);
        expect(events.single.sources,
            {ViewingSource.kinos, ViewingSource.letterboxd});
      }
    });

    test('un film sans TMDB d\'un côté la rejoint aussi', () async {
      final events = await log([seen(march, tmdb: null)],
          [entry(march.add(const Duration(days: 2)))]);
      expect(events.single.identity, 'jellyfin:x');
      expect(events.single.tmdbId, 1);
    });

    test('plus tard, ou après une séance abandonnée, c\'est une autre séance',
        () async {
      expect(
          await log([seen(march)], [entry(march.add(const Duration(days: 8)))]),
          hasLength(2));
      expect(
          joinKinosViewings([entry(march.add(const Duration(days: 2)))],
              [seen(march, completed: false)]).moved,
          isEmpty);
    });

    test('revu dans la semaine : deux entrées, deux séances', () async {
      final events = await log([
        seen(march)
      ], [
        entry(march),
        entry(march.add(const Duration(days: 3))),
      ]);
      expect(events, hasLength(2));
      expect(events.first.at, march);
    });

    test('relire deux fois ne change rien, et les choix suivent', () async {
      final late = entry(march.add(const Duration(days: 2)));
      await db.setSetting(late.key, 'cinema', scope: 'p:venue:v1');
      final once = await log([seen(march)], [late]);
      final twice = await log(const [], [late]);
      expect(jsonEncode([for (final e in twice) e.toJson()]),
          jsonEncode([for (final e in once) e.toJson()]));
      final venue =
          await db.getSetting(once.single.key, scope: 'p:venue:v1');
      expect(venue?.value, 'cinema');
    });
  });
}
