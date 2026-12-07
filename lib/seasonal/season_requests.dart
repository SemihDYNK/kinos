import 'package:kinos/letterboxd/letterboxd_matching.dart';
import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/recommendations/seerr/discovery_client.dart';
import 'package:kinos/recommendations/seerr/discovery_models.dart';
import 'package:kinos/seasonal/season.dart';
import 'package:kinos/seasonal/season_lists.dart';

/// Un film de la période absent de la bibliothèque.
typedef SeasonRequest = ({
  int tmdbId,
  String title,
  int? year,
  String? posterPath,
});

/// Films récents des listes récompensées cherchés un à un sur Seerr.
const _listLookups = 24;

SeasonRequest? _request(Map<String, dynamic> json) {
  final id = json['id'];
  final title = json['title'];
  if (id is! int || title is! String || title.isEmpty) return null;
  // Déjà demandé, en cours ou disponible (1 : inconnu, 7 : supprimé).
  final status = (json['mediaInfo'] as Map?)?['status'];
  if (status != null && status != 1 && status != 7) return null;
  final date = json['releaseDate'] as String?;
  return (
    tmdbId: id,
    title: title,
    year: date == null ? null : int.tryParse(date.split('-').first),
    posterPath: json['posterPath'] as String?,
  );
}

/// Les films à demander pour [season], hors [owned] (identifiants TMDB de la
/// bibliothèque).
Future<List<SeasonRequest>> seasonRequests(
  DiscoveryClient client,
  Season season, {
  required Set<int> owned,
  required String language,
  required DateTime now,
}) async {
  final found = switch (season) {
    Season.oscars => await _listed(client, oscarBestPicture, language),
    Season.palme => await _listed(client, palmeDor, language),
    Season.christmas =>
      await _discover(client, language, now, keyword: 'christmas'),
    Season.halloween =>
      await _discover(client, language, now, keyword: 'halloween'),
    Season.summer =>
      await _discover(client, language, now, keyword: 'summer vacation'),
    // 10749 : genre Romance de TMDB.
    Season.valentine => await _discover(client, language, now, genre: '10749'),
  };
  final seen = {...owned};
  return [
    for (final film in found)
      if (seen.add(film.tmdbId)) film
  ];
}

Future<List<SeasonRequest>> _discover(
  DiscoveryClient client,
  String language,
  DateTime now, {
  String? keyword,
  String? genre,
}) async {
  String? keywordId;
  if (keyword != null) {
    final json = await client.get('search/keyword',
        query: {'query': Uri.encodeComponent(keyword), 'page': '1'});
    final matches = objects(json['results'])
        .where((r) => '${r['name']}'.toLowerCase() == keyword);
    if (matches.isEmpty) return const [];
    keywordId = '${matches.first['id']}';
  }
  final results = <SeasonRequest>[];
  // Deux pages : les premiers titres sont souvent déjà dans la bibliothèque.
  for (final page in const ['1', '2']) {
    final json =
        await client.get('discover/movies', language: language, query: {
      'page': page,
      'sortBy': 'popularity.desc',
      'primaryReleaseDateLte': now.toIso8601String().split('T').first,
      'voteCountGte': '200',
      if (keywordId != null) 'keywords': keywordId,
      if (genre != null) 'genre': genre,
    });
    results.addAll(
        objects(json['results']).map(_request).whereType<SeasonRequest>());
  }
  return results;
}

/// Les plus récents d'une liste récompensée, reconnus par titre et année.
Future<List<SeasonRequest>> _listed(
  DiscoveryClient client,
  List<(int, String)> list,
  String language,
) async {
  final recent = [...list]..sort((a, b) => b.$1.compareTo(a.$1));
  final found =
      await client.map(recent.take(_listLookups).toList(), (entry) async {
    final (year, titles) = entry;
    final title = titles.split('|').first;
    final json = await client.get('search',
        language: language,
        query: {'query': Uri.encodeComponent(title), 'page': '1'});
    final movies = {
      for (final result in objects(json['results']))
        if (result['mediaType'] == 'movie' && result['id'] is int)
          result['id'] as int: result
    };
    final match = closeLetterboxdMatch(
      LetterboxdFilm(uri: '', title: title, year: year),
      [
        for (final MapEntry(key: id, value: result) in movies.entries)
          LetterboxdWork(
            title: '${result['title']}',
            year:
                int.tryParse('${result['releaseDate'] ?? ''}'.split('-').first),
            tmdbId: id,
            aliases: [
              if (result['originalTitle'] case final String original) original
            ],
            traits: const [],
          )
      ],
    );
    final result = movies[match?.tmdbId];
    return result == null ? null : _request(result);
  });
  return found.whereType<SeasonRequest>().toList();
}
