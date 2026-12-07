import 'dart:math';

import 'package:kinos/letterboxd/letterboxd_matching.dart';
import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/seasonal/season_lists.dart';

/// La période de l'année que met en avant la rangée « Du moment ».
enum Season {
  christmas('Films de Noël'),
  oscars('Les Oscars'),
  valentine('Pour la Saint-Valentin'),
  palme("Palmes d'or"),
  summer("Films de l'été"),
  halloween('Pour Halloween');

  const Season(this.title);

  final String title;

  /// `null` hors période. Bornes incluses, en (mois, jour).
  static Season? at(DateTime date) {
    final day = date.month * 100 + date.day;
    bool within(int from, int to) => day >= from && day <= to;
    if (day >= 1201 || day == 101) return Season.christmas;
    if (within(207, 214)) return Season.valentine;
    // La Saint-Valentin interrompt les Oscars, qui reprennent ensuite
    // jusqu'à la cérémonie (mi-mars).
    if (within(120, 315)) return Season.oscars;
    if (within(512, 531)) return Season.palme;
    if (within(701, 831)) return Season.summer;
    if (within(1015, 1031)) return Season.halloween;
    return null;
  }
}

/// En dessous, la rangée ne s'affiche pas.
const seasonRowMinItems = 6;
const _seasonRowMaxItems = 30;

bool _tagged(ItemBaseModel item, List<String> words) => item.overview.tags
    .any((tag) => words.any((word) => tag.toLowerCase().contains(word)));

bool _inGenre(ItemBaseModel item, Set<String> genres) =>
    item.overview.genres.any((genre) => genres.contains(genre.toLowerCase()));

List<ItemBaseModel> _listed(
    List<ItemBaseModel> movies, List<(int, String)> list) {
  final matcher = LetterboxdMatcher(letterboxdLibraryWorks(movies));
  final ids = <String>{};
  for (final (year, titles) in list) {
    for (final title in titles.split('|')) {
      final film = LetterboxdFilm(uri: '', title: title, year: year);
      var matches = matcher.choices(film);
      // L'année de sortie du serveur peut différer d'un an (festival).
      if (matches.isEmpty) {
        matches = matcher
            .nearby(film)
            .where((work) => (work.year! - year).abs() <= 1)
            .toList();
      }
      ids.addAll(matches.map((work) => work.jellyfinId!));
    }
  }
  return movies.where((item) => ids.contains(item.id)).toList();
}

/// Les films de [library] pour [season] : les non-vus d'abord, chaque groupe
/// mélangé par [seed]. Vide sous [seasonRowMinItems].
List<ItemBaseModel> seasonalItems(
  Season season,
  List<ItemBaseModel> library, {
  required int seed,
}) {
  final seen = <String>{};
  final movies = [
    for (final item in library)
      if (item.type == KinosItemType.movie &&
          seen.add(item.overview.tmdbId ?? item.id))
        item
  ];
  final matches = switch (season) {
    Season.christmas => movies
        .where((m) => _tagged(m, const ['christmas', 'santa claus', 'noël']))
        .toList(),
    Season.oscars => _listed(movies, oscarBestPicture),
    Season.palme => _listed(movies, palmeDor),
    Season.valentine => movies
        .where((m) =>
            _inGenre(m, const {'romance'}) &&
            (m.overview.communityRating ?? 0) >= 6.5)
        .toList(),
    Season.summer => movies
        .where((m) =>
            _tagged(m, const ['summer', 'beach', 'road trip']) &&
            !_inGenre(m, const {'horror', 'horreur'}))
        .toList(),
    Season.halloween => movies
        .where((m) =>
            _tagged(m, const ['halloween']) ||
            _inGenre(m, const {'horror', 'horreur'}))
        .toList(),
  };
  if (matches.length < seasonRowMinItems) return const [];

  final random = Random(seed);
  final unwatched = matches.where((m) => !m.userData.played).toList()
    ..shuffle(random);
  final watched = matches.where((m) => m.userData.played).toList()
    ..shuffle(random);
  var ordered = [...unwatched, ...watched];
  // Les films d'Halloween avant le reste de l'horreur.
  if (season == Season.halloween) {
    ordered = [
      ...ordered.where((m) => _tagged(m, const ['halloween'])),
      ...ordered.where((m) => !_tagged(m, const ['halloween'])),
    ];
  }
  return ordered.take(_seasonRowMaxItems).toList();
}
