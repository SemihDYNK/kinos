import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/seasonal/season_lists.dart';
import 'package:kinos/stats/history/award_lists.dart';
import 'package:kinos/stats/history/awards.dart';
import 'package:kinos/stats/history/history_model.dart';

void main() {
  String? line(String title, int year) =>
      awardLine(filmAwards(titles: [title], year: year));

  test('un film primé donne sa matière et sa ligne', () {
    expect(line('Everything Everywhere All at Once', 2022),
        'Meilleur film · 2023');
    expect(line('Paris, Texas', 1984), "Palme d'or · 1984");
    expect(line('La Nuit du 12', 2022), 'César du meilleur film · 2023');
    expect(line('Aftersun', 2022), isNull);
    expect(filmAwards(titles: ['Amour'], year: null), isEmpty);
    // Même titre, autre film.
    expect(line('Les Misérables', 2012), isNull);
  });

  test("plusieurs prix : l'Oscar, puis la Palme, puis le César", () {
    expect(line('Parasite', 2019), "Oscar 2020 · Palme d'or 2019");
    expect(line('Amour', 2012), "Palme d'or 2012 · César 2013");
    expect(line('The Artist', 2011), 'Oscar 2012 · César 2012');
    expect(prizeOf(filmAwards(titles: ['Parasite'], year: 2019))?.$1,
        SeanceSpecial.oscar);
    expect(prizeOf(filmAwards(titles: ['Amour'], year: 2012))?.$1,
        SeanceSpecial.palme);
  });

  test("l'année de la Palme est celle du festival", () {
    expect(line('All That Jazz', 1979), "Palme d'or · 1980");
    expect(line('Pelle le conquérant', 1987), "Palme d'or · 1988");
  });

  test('un Emmy va à sa saison, par TMDB ou par titre', () {
    final crown = emmyAwards(tmdbId: 65494, title: 'La Couronne', since: 2016);
    expect(crown.map((a) => a.season), [4]);
    expect(awardLine(crown), 'Emmy · Série dramatique · 2021');
    expect(
        awardLine(emmyAwards(tmdbId: null, title: 'Breaking Bad', since: 2008)),
        'Emmy · Série dramatique · 2013, 2014');
    expect(awardLine(emmyAwards(tmdbId: 1421, title: '', since: null)),
        '5 Emmy · Comédie');
    // The Office britannique n'est pas l'américaine, ni le Shōgun de 1980
    // celui de 2024.
    expect(emmyAwards(tmdbId: null, title: 'The Office', since: 2001), isEmpty);
    expect(
        emmyAwards(tmdbId: null, title: 'Shogun', since: 1980).single.category,
        'Mini-série');
    // Sans identifiant dans la liste, le titre suffit.
    expect(
        emmyAwards(tmdbId: 61662, title: "Schitt's Creek", since: 2015)
            .single
            .season,
        6);
  });

  test('les listes sont complètes, sans doublon', () {
    expect(cesarBestFilm.map((f) => f.$1).toSet(),
        {for (var y = 1976; y <= 2026; y++) y});
    expect(cesarBestFilm.length, 52);
    // Pas de Cannes en 2020.
    expect(palmeDor.map((f) => f.$1).toSet(), {
      for (var y = 1970; y <= 2026; y++)
        if (y != 2020) y
    });
    for (final category in [EmmyCategory.drama, EmmyCategory.comedy]) {
      expect({
        for (final s in emmySeries)
          if (s.category == category)
            for (final (year, _) in s.wins) year
      }, {
        for (var y = 1970; y <= 2026; y++) y
      }, reason: category.label);
    }
    final ids = [
      for (final s in emmySeries)
        if (s.tmdb != null) (s.tmdb, s.category)
    ];
    expect(ids.toSet().length, ids.length);
  });
}
