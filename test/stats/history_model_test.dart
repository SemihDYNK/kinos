import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/letterboxd/friends/letterboxd_reviews.dart';
import 'package:kinos/stats/history/history_model.dart';
import 'package:kinos/stats/history/history_providers.dart';
import 'package:kinos/stats/viewing_log.dart';

ViewingEvent _movie(DateTime at,
        {Set<ViewingSource> sources = const {ViewingSource.letterboxd},
        int tmdb = 1,
        int? year}) =>
    ViewingEvent(
        identity: 'tmdb:movie:$tmdb',
        kind: 'movie',
        title: 'Dune',
        at: at,
        tmdbId: tmdb,
        year: year,
        sources: sources);

void main() {
  group('extraits', () {
    const review = 'Première phrase. Deuxième phrase un peu plus longue ! '
        'Troisième ? Quatrième.';

    test('phrases entières, ponctuation comprise', () {
      expect(sentencesOf(review), [
        'Première phrase.',
        'Deuxième phrase un peu plus longue !',
        'Troisième ?',
        'Quatrième.',
      ]);
    });

    test('extrait : phrases entières jusqu\'à la limite, puis […]', () {
      expect(excerptOf(review, max: 60),
          'Première phrase. Deuxième phrase un peu plus longue ! […]');
      expect(excerptOf('Court.', max: 60), 'Court.');
    });

    test('sans ponctuation : par paragraphe, puis par ligne', () {
      const text = 'Si ce film était une femme\nSi ce film était un homme\n\n'
          '---\n\nL\'intro est bonne. Mais il manque des enjeux ?';
      final units = reviewUnits(text);
      expect(units.map((u) => u.text), [
        'Si ce film était une femme',
        'Si ce film était un homme',
        '---',
        'L\'intro est bonne.',
        'Mais il manque des enjeux ?',
      ]);
      expect(units.map((u) => u.paragraph), [0, 0, 1, 2, 2]);
      expect(passageOf(units, {0, 1}),
          'Si ce film était une femme\nSi ce film était un homme […]');
      expect(passageOf(units, {0, 4}),
          'Si ce film était une femme […]\n\nMais il manque des enjeux ?');
      expect(excerptOf(text, max: 54),
          'Si ce film était une femme\nSi ce film était un homme […]');
    });

    test('passage choisi : les sauts deviennent […]', () {
      final s = reviewUnits(review);
      expect(passageOf(s, {1, 3}),
          '[…] Deuxième phrase un peu plus longue ! […] Quatrième.');
      expect(passageOf(s, {0, 1}),
          'Première phrase. Deuxième phrase un peu plus longue ! […]');
      expect(passageOf(s, {}), '');
    });
  });

  group('lieu', () {
    final release = DateTime(2026, 12, 18);

    test('lu dans Kinos : à la maison', () {
      expect(
          venueOf(
              _movie(DateTime(2026, 12, 16), sources: {ViewingSource.kinos}),
              release: release),
          SeanceVenue.home);
    });

    test('Letterboxd seul, en salle depuis peu : au cinéma', () {
      expect(venueOf(_movie(DateTime(2026, 12, 16)), release: release),
          SeanceVenue.cinema);
      expect(venueOf(_movie(DateTime(2027, 3, 1)), release: release),
          SeanceVenue.cinema);
    });

    test('Letterboxd seul, longtemps après : ailleurs', () {
      expect(venueOf(_movie(DateTime(2027, 9, 1)), release: release),
          SeanceVenue.elsewhere);
      expect(venueOf(_movie(DateTime(2026, 12, 16))), SeanceVenue.elsewhere);
    });

    test('lu dans Jellyfin, mais daté le jour de la sortie : au cinéma', () {
      final event = _movie(DateTime(2026, 12, 18),
          sources: {ViewingSource.letterboxd, ViewingSource.jellyfin});
      expect(venueOf(event, release: release), SeanceVenue.cinema);
      // Sans date de sortie connue, la lecture Jellyfin fait foi.
      expect(venueOf(event), SeanceVenue.home);
      // Longtemps après la sortie en salle : une vraie lecture.
      final later = _movie(DateTime(2027, 3, 1),
          sources: {ViewingSource.letterboxd, ViewingSource.jellyfin});
      expect(venueOf(later, release: release), SeanceVenue.home);
    });

    test('Letterboxd seul, mais lu dans Jellyfin ce jour-là : à la maison', () {
      final event = _movie(DateTime(2026, 12, 15));
      expect(venueOf(event, playedAt: DateTime(2026, 12, 14, 22, 40)),
          SeanceVenue.home);
      expect(venueOf(event, playedAt: DateTime(2026, 12, 1)),
          SeanceVenue.elsewhere);
      final seances = buildSeances(
          [
            ViewingEvent(
                identity: 'tmdb:movie:2',
                kind: 'movie',
                title: 'Dune 2',
                at: DateTime(2026, 12, 15),
                tmdbId: 2,
                jellyfinId: 'j2',
                sources: const {ViewingSource.letterboxd}),
          ],
          chosen: const {},
          ratingOf: (_) => null,
          reviews: const {},
          played: {'j2': DateTime(2026, 12, 15, 21, 4)});
      expect(seances.single.venue, SeanceVenue.home);
      expect(seances.single.time, DateTime(2026, 12, 15, 21, 4));
    });

    test('le choix à la main l\'emporte', () {
      expect(
          venueOf(
              _movie(DateTime(2026, 12, 16), sources: {ViewingSource.kinos}),
              chosen: SeanceVenue.cinema),
          SeanceVenue.cinema);
    });
  });

  group('séances spéciales', () {
    final release = DateTime(2026, 12, 18);

    test('avant-première, jour de sortie, ressortie', () {
      expect(specialOf(_movie(DateTime(2026, 12, 16)), release: release),
          (SeanceSpecial.preview, '2 jours avant la sortie'));
      expect(specialOf(_movie(DateTime(2026, 12, 17)), release: release),
          (SeanceSpecial.preview, 'la veille de la sortie'));
      expect(specialOf(_movie(DateTime(2026, 12, 18)), release: release),
          (SeanceSpecial.openingDay, 'le jour de la sortie'));
      expect(
          specialOf(_movie(DateTime(2026, 2, 6)),
              release: DateTime(2021, 9, 15)),
          (SeanceSpecial.rerelease, '5 ans après la sortie'));
      expect(
          specialOf(_movie(DateTime(2027, 1, 10)), release: release), isNull);
    });

    test('classique : l\'âge se compte depuis la plus ancienne année connue',
        () {
      // Yojimbo (1961) : la sortie de Seerr est celle de France, une
      // ressortie de 2014 — le film reste un classique.
      expect(
          classicOf(_movie(DateTime(2026, 8, 3), year: 1961),
              release: DateTime(2014, 6, 4), year: 1961),
          (SeanceSpecial.classic, 'film de 1961'));
      expect(
          classicOf(_movie(DateTime(2026, 8, 3), year: 1990),
              release: DateTime(1990, 5, 1), year: 1990),
          isNull);
    });
  });

  test('sortie française : en salle (type 3), sinon la première sortie', () {
    expect(
        frenchRelease({
          'releaseDate': '2026-12-16',
          'releases': {
            'results': [
              {
                'iso_3166_1': 'US',
                'release_dates': [
                  {'type': 3, 'release_date': '2026-12-16T00:00:00.000Z'}
                ]
              },
              {
                'iso_3166_1': 'FR',
                'release_dates': [
                  {'type': 1, 'release_date': '2026-11-30T00:00:00.000Z'},
                  {'type': 3, 'release_date': '2026-12-18T00:00:00.000Z'},
                ]
              },
            ]
          }
        })?.day,
        18);
    expect(
        frenchRelease({'releaseDate': '2026-12-16'}), DateTime(2026, 12, 16));
  });

  test('rang des séances et critique du même jour', () {
    final seances = buildSeances(
        [
          _movie(DateTime(2021, 9, 15)),
          _movie(DateTime(2026, 12, 12), sources: {ViewingSource.kinos}),
          _movie(DateTime(2026, 12, 16), tmdb: 2),
        ],
        chosen: const {},
        ratingOf: (_) => 8,
        reviews: {
          1: LetterboxdReview(
              id: 'a',
              slug: 'dune',
              excerpt: 'Revu.',
              date: DateTime(2021, 9, 15)),
        });
    expect(seances.map((s) => s.event.at.year), [2026, 2026, 2021]);
    final dune = seances.where((s) => s.event.tmdbId == 1).toList();
    expect(dune.first.number, 2);
    expect(dune.first.rewatch, isTrue);
    expect(dune.first.review, isNull);
    expect(dune.last.review?.excerpt, 'Revu.');
  });

  group('fins de saison et de série', () {
    const info = SeasonEndInfo(
        season: 3,
        seasons: 5,
        episodes: 13,
        totalEpisodes: 62,
        span: '2008 – 2013',
        studios: ['AMC'],
        cast: ['Bryan Cranston']);

    test('la ligne du verso parle de la saison, ou de la série', () {
      expect(info.line(finale: false), 'Saison 3 · 13 épisodes');
      expect(info.line(finale: true), '2008 – 2013 · 5 saisons · 62 épisodes');
    });

    test('seul le dernier épisode d\'une saison finie est une fin', () {
      const ends = SeriesEnds(
        ends: {
          1: SeasonEnd(season: 1, episode: 7, episodes: 7),
          2: SeasonEnd(season: 2, episode: 13, episodes: 13),
        },
        ended: true,
        posters: {},
        seasonIds: {},
        tmdbId: null,
        seasons: 2,
        episodes: 20,
        span: null,
        studios: [],
        cast: [],
        ratingIdentity: 'jellyfin:x',
      );
      expect(ends.endOf(1, 7)?.season, 1);
      expect(ends.endOf(1, 6), isNull);
      expect(ends.endOf(3, 1), isNull);
      expect(ends.isFinale(ends.endOf(1, 7)!), isFalse);
      expect(ends.isFinale(ends.endOf(2, 13)!), isTrue);
    });
  });

  group('format et citation', () {
    Seance seance() => Seance(
        event: _movie(DateTime(2026, 12, 1, 20)),
        venue: SeanceVenue.cinema,
        number: 1);

    test('le format se garde et s\'efface', () {
      final withFormat = seance().copyWith(format: SeanceFormat.imax70);
      expect(withFormat.format?.label, 'IMAX 70 mm');
      expect(withFormat.copyWith(clearFormat: true).format, isNull);
      expect(withFormat.copyWith(rating: 6).format, SeanceFormat.imax70);
    });

    test('la citation change un réglage sans toucher aux autres', () {
      const q = SeanceQuote(text: 'Rien ne se passe', x: .3, size: 1.5);
      final next = q.copyWith(font: QuoteFont.condensed, y: .9);
      expect(next.text, 'Rien ne se passe');
      expect(next.x, .3);
      expect(next.size, 1.5);
      expect(next.font, QuoteFont.condensed);
      expect(next.y, .9);
    });
  });
}
