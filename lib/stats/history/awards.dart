import 'package:kinos/seasonal/season_lists.dart';

import 'award_lists.dart';
import 'history_model.dart';

/// Un prix porté par un ticket. L'ordre fait foi quand il y en a plusieurs :
/// le premier donne la matière et le dessin.
enum SeancePrize {
  oscar('Oscar', SeanceSpecial.oscar),
  palme("Palme d'or", SeanceSpecial.palme),
  cesar('César', SeanceSpecial.cesar),

  /// Se pose sur une fin de saison ou de série, qui garde sa matière.
  emmy('Emmy', null);

  const SeancePrize(this.label, this.special);
  final String label;

  /// La matière de ce prix, s'il en a une.
  final SeanceSpecial? special;
}

/// Un prix, l'année de sa cérémonie et, pour un Emmy, sa saison.
typedef Award = ({SeancePrize prize, int year, int? season, String? category});

/// Les prix d'un film, reconnu par titre (anglais, français ou original) et
/// année de sortie, à un an près.
List<Award> filmAwards({required Iterable<String> titles, required int? year}) {
  if (year == null) return const [];
  final found = <SeancePrize, int>{};
  for (final title in titles) {
    for (final (prize, release, ceremony)
        in _films[foldTitle(title)] ?? const <(SeancePrize, int, int)>[]) {
      if ((release - year).abs() <= 1) found[prize] ??= ceremony;
    }
  }
  return [
    for (final prize in SeancePrize.values)
      if (found[prize] case final ceremony?)
        (prize: prize, year: ceremony, season: null, category: null)
  ];
}

/// Titre comparable → prix, année du film, année de la cérémonie.
final _films = () {
  final map = <String, List<(SeancePrize, int, int)>>{};
  void add(SeancePrize prize, String titles, int release, int ceremony) {
    for (final title in titles.split('|')) {
      (map[foldTitle(title)] ??= []).add((prize, release, ceremony));
    }
  }

  for (final (year, titles) in oscarBestPictureWinners) {
    add(SeancePrize.oscar, titles, year, year + 1);
  }
  for (final (year, titles) in palmeDor) {
    add(SeancePrize.palme, titles, year, year);
  }
  for (final (year, titles) in cesarBestFilm) {
    add(SeancePrize.cesar, titles, year - 1, year);
  }
  return map;
}();

/// Les Emmy d'une série : par identifiant TMDB, sinon par titre et année de
/// ses débuts, à un an près.
List<Award> emmyAwards(
    {required int? tmdbId, required String title, required int? since}) {
  final folded = foldTitle(title);
  return [
    for (final series in emmySeries)
      if (tmdbId != null && series.tmdb != null
          ? series.tmdb == tmdbId
          : foldTitle(series.title) == folded &&
              since != null &&
              (series.since - since).abs() <= 1)
        for (final (year, season) in series.wins)
          (
            prize: SeancePrize.emmy,
            year: year,
            season: season,
            category: series.category.label
          )
  ];
}

/// La ligne gravée : « Meilleur film · 2020 », « Oscar 2020 · Palme d'or
/// 2019 », « Emmy · Série dramatique · 2021 », « 4 Emmy · Comédie ».
String? awardLine(List<Award> awards) {
  if (awards.isEmpty) return null;
  final first = awards.first;
  if (first.prize == SeancePrize.emmy) {
    final categories = {for (final a in awards) a.category!}.join(', ');
    return awards.length > 2
        ? '${awards.length} Emmy · $categories'
        : 'Emmy · $categories · ${{for (final a in awards) a.year}.join(', ')}';
  }
  if (awards.length > 1) {
    return [for (final a in awards) '${a.prize.label} ${a.year}'].join(' · ');
  }
  return switch (first.prize) {
    SeancePrize.oscar => 'Meilleur film · ${first.year}',
    SeancePrize.cesar => 'César du meilleur film · ${first.year}',
    _ => '${first.prize.label} · ${first.year}',
  };
}
