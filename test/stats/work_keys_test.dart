import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/stats/viewing_backfill.dart';
import 'package:kinos/stats/viewing_log.dart';

ViewingEvent film(String identity, ViewingSource source, DateTime at,
        {String title = 'Life', int? year = 2017, int? tmdb, String? jelly}) =>
    ViewingEvent(
        identity: identity,
        kind: 'movie',
        title: title,
        at: at,
        sources: {source},
        year: year,
        tmdbId: tmdb,
        jellyfinId: jelly);

void main() {
  final day = DateTime(2026, 3, 1);

  test('une séance Jellyfin sans TMDB rejoint celle de Letterboxd', () {
    final letterboxd = [
      film('tmdb:movie:1', ViewingSource.letterboxd, day, tmdb: 1, jelly: 'a')
    ];
    final jellyfin = [
      film('jellyfin:a', ViewingSource.jellyfin, day, jelly: 'a')
    ];
    expect(withoutLetterboxdFilms(jellyfin, letterboxd), isEmpty);
    expect(withoutNearDuplicates(jellyfin, letterboxd), isEmpty);
  });

  test('le titre et l\'année suffisent quand rien d\'autre ne relie', () {
    final letterboxd = [
      film('letterboxd:life-2017', ViewingSource.letterboxd, day)
    ];
    final jellyfin = [
      film('jellyfin:a', ViewingSource.jellyfin, day, title: 'LIFE', jelly: 'a')
    ];
    expect(withoutLetterboxdFilms(jellyfin, letterboxd), isEmpty);
  });

  test('deux films différents restent séparés', () {
    final letterboxd = [film('letterboxd:x', ViewingSource.letterboxd, day)];
    final jellyfin = [
      film('jellyfin:b', ViewingSource.jellyfin, day,
          title: 'Oslo', year: 2021, jelly: 'b')
    ];
    expect(withoutLetterboxdFilms(jellyfin, letterboxd), hasLength(1));
  });
}
