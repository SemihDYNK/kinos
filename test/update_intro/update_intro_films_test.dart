import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/update_intro/update_intro_films.dart';
import 'package:kinos/update_intro/update_intro_painter.dart';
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

/// Le premier film, puis ceux d'après les lignes nommées.
const _eight = [0, 4, 5, 6, 7, 8, 9, 10];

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
      for (final p in plan.picks) int.parse('${p.item['Id']}'.split('-').last)
    ];
    expect(ids, everyElement(lessThanOrEqualTo(20)));
    expect(ids, [...ids]..sort());
    // Chaque film ouvert sort de sa propre ligne, le premier de la première.
    expect(plan.picks.first.line, 0);
    for (final (i, p) in plan.picks.indexed) {
      expect(plan.films[p.line].title, 'Film ${ids[i]}');
    }
    // Les films nommés à côté de leur ligne ne sont pas ceux qui s'ouvrent.
    expect(plan.picks.skip(1).map((p) => p.line),
        everyElement(greaterThanOrEqualTo(plan.named)));
  });

  test('the long version draws other five-star films each time', () {
    final seen = firstViewings([
      for (var i = 1; i <= 60; i++)
        _film(i, DateTime(2020).add(Duration(days: i)))
    ], {
      for (var i = 20; i <= 40; i++) 'tmdb:movie:$i': 10,
      'tmdb:movie:41': 9,
    }, '');
    final index = jsonEncode([for (var i = 1; i <= 60; i++) _item(i)]);
    List<int> opened(int seed) => [
          for (final p in planIntro(seen, index, const {}, seed: seed).picks)
            int.parse('${p.item['Id']}'.split('-').last)
        ];
    for (var seed = 0; seed < 8; seed++) {
      final films = opened(seed);
      expect(films, hasLength(AppUpdateIntro.maxFilms));
      expect(films.first, 1, reason: 'le premier film vu reste le premier');
      expect(films.skip(1), everyElement(inInclusiveRange(20, 40)));
      expect(films, [...films]..sort());
    }
    expect({for (var s = 0; s < 8; s++) opened(s).join('-')}.length,
        greaterThan(4));
    expect(opened(3), opened(3));
  });

  test('the last film opened gives its colour to the end', () {
    double end(List<Color?> colours) {
      final films = [
        for (final (i, c) in colours.indexed) IntroFilm('Film $i', color: c)
      ];
      final scene = UpdateIntroScene(
          films: films,
          timeline: UpdateIntroTimeline(
              films: films.length, windows: const [0, 1, 2]),
          titles: const []);
      addTearDown(scene.dispose);
      expect(scene.endHues.length, lessThanOrEqualTo(3));
      return scene.endHues.first;
    }

    const red = Color(0xFFB02020), blue = Color(0xFF2040B0);
    const green = Color(0xFF20A040), grey = Color(0xFF808080);
    double hue(Color c) => HSLColor.fromColor(c).hue;
    expect(end([red, blue, green, red]), hue(green));
    expect(end([green, red, blue, red]), hue(blue));
    // Un film gris laisse la place à celui d'avant, jamais à un film qui ne
    // s'est pas ouvert.
    expect(end([red, blue, grey, green]), hue(blue));
    expect(end([grey, red, null, green]), hue(red));

    // L'image vue passe avant l'affiche.
    final seen = UpdateIntroScene(
        films: const [IntroFilm('A', color: red), IntroFilm('B', color: red)],
        timeline: UpdateIntroTimeline(films: 2, windows: const [0, 1]),
        openColours: const [blue, null],
        titles: const []);
    addTearDown(seen.dispose);
    expect(seen.endHues, [hue(blue)]);

    // Un reflet reste proche de la couleur qui mène.
    final dune = UpdateIntroScene(
        films: const [IntroFilm('A'), IntroFilm('B'), IntroFilm('C')],
        timeline: UpdateIntroTimeline(films: 3, windows: const [0, 1, 2]),
        openColours: const [Color(0xFFB08020), blue, red],
        titles: const []);
    addTearDown(dune.dispose);
    expect(dune.endHues, [hue(red), hue(const Color(0xFFB08020))]);
  });

  test('the colour of an image is its strongest hue, none in black and white',
      () {
    List<int> pixels(Map<Color, int> parts) => [
          for (final MapEntry(key: c, value: n) in parts.entries)
            for (var i = 0; i < n; i++) ...[
              (c.r * 255).round(),
              (c.g * 255).round(),
              (c.b * 255).round(),
              255
            ]
        ];
    const teal = Color(0xFF107080), brown = Color(0xFF40382F);
    final colour = imageColour(pixels({teal: 40, brown: 60}))!;
    expect(HSLColor.fromColor(colour).hue,
        closeTo(HSLColor.fromColor(teal).hue, 4));
    expect(imageColour(pixels({const Color(0xFF808080): 50})), isNull);
    // Un tirage à peine viré reste du noir et blanc.
    expect(imageColour(pixels({const Color(0xFF8A847E): 50})), isNull);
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

  test('the short version draws all its films at random', () {
    final seen = firstViewings([
      for (var i = 1; i <= 60; i++)
        _film(i, DateTime(2020).add(Duration(days: i)))
    ], {
      for (var i = 1; i <= 20; i++) 'tmdb:movie:$i': 10
    }, '');
    final index = jsonEncode([for (var i = 1; i <= 50; i++) _item(i)]);
    List<String> opened(int seed) => [
          for (final p
              in planIntro(seen, index, const {}, brief: true, seed: seed)
                  .picks)
            '${p.item['Id']}'
        ];
    expect(opened(1), hasLength(AppUpdateIntro.briefFilms));
    expect(
        {for (var s = 0; s < 12; s++) opened(s).first}.length, greaterThan(3),
        reason: 'le premier aussi');
    expect(opened(1).toSet(), hasLength(AppUpdateIntro.briefFilms));
    expect(opened(1), opened(1));
    expect(
        {for (var s = 0; s < 8; s++) opened(s).join()}.length, greaterThan(1),
        reason: 'pas les mêmes à chaque démarrage');
    expect(planIntro(seen, index, const {}, brief: true).named, 1);
  });

  test('a first film without its image gives way to one that has it', () async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawPaint(ui.Paint());
    final image = await recorder.endRecording().toImage(2, 2);
    final films = [for (var i = 0; i < 4; i++) IntroFilm('Film $i')];
    final late = UpdateIntroFilms(films: films, images: [
      IntroImage(image, .3, line: 2),
      IntroImage(image, .6, line: 3),
    ]).openingFirst();
    expect([for (final f in late.films) f.title],
        ['Film 2', 'Film 1', 'Film 0', 'Film 3']);
    expect([for (final i in late.images) i.line], [0, 3]);
    expect(late.images.first.focus, .3);
    final there = UpdateIntroFilms(
        films: films, images: [IntroImage(image, .3, line: 0)]);
    expect(there.openingFirst(), same(there));
    expect(UpdateIntroFilms.none.openingFirst().films, isEmpty);
  });

  test('the short version fills the screen with colours from the start', () {
    for (final films in [
      const <IntroFilm>[],
      const [IntroFilm('Seul'), IntroFilm('Rouge', color: Color(0xFFFF0000))],
      [for (var i = 0; i < 500; i++) IntroFilm('Film $i')],
    ]) {
      final crowd = fullCrowd(films);
      expect(crowd.length, math.max(films.length, AppUpdateIntro.briefLines));
      expect(crowd.every((f) => f.color != null), isTrue);
      expect(crowd.map((f) => f.color).toSet().length, greaterThan(8));
      expect([for (final f in crowd.take(films.length)) f.title],
          [for (final f in films) f.title]);
      final line = UpdateIntroTimeline(films: crowd.length, brief: true);
      expect(line.lines.where((l) => l.start < .6).length, greaterThan(100));
    }
    expect(
        fullCrowd(const [IntroFilm('Rouge', color: Color(0xFFFF0000))])
            .first
            .color,
        const Color(0xFFFF0000));
  });

  test('the short version keeps the hue of a film, only bolder', () {
    const brown = Color(0xFF6B5647), grey = Color(0xFF808182);
    final crowd = fullCrowd(const [
      IntroFilm('Brun', color: brown),
      IntroFilm('Gris', color: grey)
    ]);
    final shown = HSLColor.fromColor(crowd[0].color!);
    expect(shown.hue, closeTo(HSLColor.fromColor(brown).hue, 1.5));
    expect(shown.saturation, greaterThan(.6));
    expect(AppUpdateIntro.briefColours, contains(crowd[1].color));
  });

  test('named films come from different years, never twice the same saga', () {
    SeenTitle seen(String title, DateTime at) => firstViewings([
          ViewingEvent(
              identity: 'tmdb:movie:${title.hashCode}',
              kind: 'movie',
              title: title,
              at: at)
        ], const {}, '')
            .single;
    final named = milestones(
        seen('Akira', DateTime(2020)),
        [
          seen('Batman Begins', DateTime(2020, 5)),
          seen('Batman Forever', DateTime(2021)),
          seen('Batman Returns', DateTime(2022)),
          seen('Lightyear', DateTime(2022, 6)),
          seen('Dune', DateTime(2023)),
        ],
        3);
    expect([for (final n in named) n.title],
        ['Batman Forever', 'Lightyear', 'Dune']);
  });

  test('every moment comes in order, whatever the journal', () {
    for (final (films, windows) in [
      (1, <int>[]),
      (1, [0]),
      (3, [0, 1, 2]),
      (9, [4, 5, 6, 7]),
      (39, _eight),
      (40, _eight),
      (519, _eight),
      (800, <int>[])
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
        if (w.line != 0) {
          expect(line.lines[w.line].start, lessThan(w.start));
          expect(line.lines[w.line].offset, w.offset);
        }
      }
      expect(line.gathered, lessThan(line.impact));
      expect(line.impact, lessThan(line.opening));
      expect(line.end, lessThan(40));
    }
    expect(UpdateIntroTimeline(films: 519, windows: _eight).end, lessThan(18));
    for (final films in [1, 3, 519]) {
      final line = UpdateIntroTimeline(
          films: films,
          windows: [for (var i = 0; i < math.min(4, films); i++) i],
          brief: true);
      expect(line.end, lessThan(9));
      expect(line.lines.every((l) => l.start < line.gather), isTrue);
      expect(line.windows.last.start + line.windows.last.length,
          lessThan(line.gathered));
    }
  });
}
