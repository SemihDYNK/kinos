import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/update_intro/update_intro_films.dart';
import 'package:kinos/update_intro/update_intro_timeline.dart';

ViewingEvent _film(int tmdb, DateTime at,
        {DatePrecision precision = DatePrecision.day,
        String? jellyfinId,
        String server = ''}) =>
    ViewingEvent(
        identity: 'tmdb:movie:$tmdb',
        kind: 'movie',
        title: 'Film $tmdb',
        at: at,
        tmdbId: tmdb,
        jellyfinId: jellyfinId,
        jellyfinServer: server,
        precision: precision);

Map<String, dynamic> _item(int tmdb, {String? hash, bool wide = true}) => {
      'Id': 'item-$tmdb',
      'Type': 'Movie',
      'Name': 'Film $tmdb',
      'ProviderIds': {'Tmdb': '$tmdb'},
      if (hash != null)
        'ImageBlurHashes': {
          'Primary': {'tag': hash}
        },
      if (wide) 'BackdropImageTags': ['b'],
    };

void main() {
  test('reads the average colour of a blurhash', () {
    // Exemple de référence de l'algorithme : un gris-brun clair.
    final argb = blurHashAverage('LEHV6nWB2yk8pyo0adR*.7kCMdnj')!;
    expect(argb >> 24 & 0xFF, 0xFF);
    expect(blurHashAverage('L00000'), 0xFF000000);
    expect(blurHashAverage(null), isNull);
    expect(blurHashAverage(''), isNull);
    expect(blurHashAverage('é'), isNull);
  });

  test('each film once, from its first viewing', () {
    final seen = firstViewings([
      _film(2, DateTime(2021)),
      _film(1, DateTime(2022)),
      _film(1, DateTime(2020)),
    ], const {
      'tmdb:movie:1': 10
    }, '');
    // Trop peu de films pour s'en contenter, mais aucune série ici.
    expect([for (final s in seen) s.title], ['Film 1', 'Film 2']);
    expect(seen.first.at, DateTime(2020).millisecondsSinceEpoch);
    expect(seen.first.rating, 10);
  });

  test('a viewing marked in bulk is never the first film', () {
    final seen = firstViewings([
      _film(1, DateTime(1999), precision: DatePrecision.marked),
      _film(2, DateTime(2021)),
    ], const {}, '');
    expect(seen.first.title, 'Film 2');
    expect(seen.last.at, isNull);
  });

  test('series complete a journal short of films', () {
    ViewingEvent episode(int n) => ViewingEvent(
        identity: 'jellyfin:e$n',
        kind: 'episode',
        title: 'Épisode $n',
        seriesTitle: 'Série',
        at: DateTime(2020, 1, n));
    final few = firstViewings(
        [_film(1, DateTime(2021)), episode(1), episode(2)], const {}, '');
    expect([for (final s in few) s.title], ['Série', 'Film 1']);
    final many = firstViewings(
        [for (var i = 1; i <= 8; i++) _film(i, DateTime(2021, i)), episode(1)],
        const {},
        '');
    expect(many, hasLength(8));
  });

  test('an identifier from another server is never used here', () {
    final seen = firstViewings(
        [_film(1, DateTime(2021), jellyfinId: 'x', server: 'autre')],
        const {},
        '');
    expect(seen.single.localId, isNull);
  });

  test('plans colours and the best films to open', () {
    final seen = firstViewings([
      for (var i = 1; i <= 60; i++)
        _film(i, DateTime(2020).add(Duration(days: i)))
    ], {
      for (var i = 1; i <= 20; i++) 'tmdb:movie:$i': 10,
      'tmdb:movie:21': 9,
    }, '');
    final index = jsonEncode([
      for (var i = 1; i <= 50; i++)
        _item(i, hash: 'LEHV6nWB2yk8pyo0adR*.7kCMdnj')
    ]);
    final plan = planIntro(seen, index, const {});
    expect(plan.films, hasLength(60));
    expect(plan.films.first.color, isNotNull);
    expect(plan.films.first.title, 'Film 1');
    expect(plan.films.last.color, isNull);
    expect(plan.picks, hasLength(AppUpdateIntro.maxFilms));
    final ids = [
      for (final p in plan.picks) int.parse('${p['Id']}'.split('-').last)
    ];
    expect(ids, everyElement(lessThanOrEqualTo(20)));
    expect(ids, [...ids]..sort());
  });

  test('prefers the title of the library to the one of the journal', () {
    final seen = firstViewings([_film(1, DateTime(2020))], const {}, '');
    final plan = planIntro(
        seen, jsonEncode([_item(1)..['Name'] = 'Titre français']), const {});
    expect(plan.films.single.title, 'Titre français');
  });

  test('falls back on known palettes, then on nothing', () {
    final seen = firstViewings(
        [_film(1, DateTime(2020)), _film(2, DateTime(2021))], const {}, '');
    final plan = planIntro(
        seen, jsonEncode([_item(1), _item(2)]), const {'item-1': 0xFF102030});
    expect(plan.films.first.color, const Color(0xFF102030));
    expect(plan.films.last.color, isNull);
  });

  test('an empty journal shows the library, a broken index shows nothing', () {
    final library =
        planIntro(const [], jsonEncode([_item(1), _item(2)]), const {});
    expect(library.library, isTrue);
    expect(library.films, hasLength(2));
    expect(library.films.first.at, isNull);
    for (final broken in ['{', '{}', '[1]', null]) {
      final plan = planIntro(const [], broken, const {});
      expect(plan.films, isEmpty);
      expect(plan.library, isFalse);
    }
  });

  test('a long journal keeps its first films', () {
    final all = [for (var i = 0; i < 3000; i++) i];
    final kept = sampled(all, 800);
    expect(kept, hasLength(800));
    expect(kept.take(5), [0, 1, 2, 3, 4]);
    expect(kept.toSet(), hasLength(800));
    expect(kept.last, greaterThan(2900));
  });

  test('finds the busiest part of an image', () {
    const width = 48, height = 27;
    final rgba = List.filled(width * height * 4, 0);
    for (var y = 0; y < height; y++) {
      for (var x = 34; x < 40; x++) {
        final v = (x + y).isEven ? 255 : 0;
        for (var k = 0; k < 3; k++) {
          rgba[(y * width + x) * 4 + k] = v;
        }
      }
    }
    expect(busiestColumn(rgba, width, height, 12), closeTo(37 / 48, .05));
  });

  test('every moment comes in order, whatever the journal', () {
    for (final (films, windows) in [
      (1, 0),
      (1, 1),
      (3, 3),
      (9, 4),
      (39, 8),
      (40, 8),
      (519, 8),
      (800, 0)
    ]) {
      final line = UpdateIntroTimeline(films: films, windows: windows);
      expect(line.lines, hasLength(films));
      expect(line.lines.first.start, 0);
      for (final l in line.lines) {
        expect(l.start, lessThan(line.gather), reason: '$films films');
        expect(l.start.isFinite && l.offset.isFinite, isTrue);
      }
      for (final w in line.windows) {
        expect(w.start + w.length, lessThan(line.gathered));
      }
      expect(line.gathered, lessThan(line.impact));
      expect(line.impact, lessThan(line.opening));
      expect(line.end, lessThan(40));
    }
    expect(UpdateIntroTimeline(films: 519, windows: 8).end, lessThan(18));
  });
}
