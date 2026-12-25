import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/letterboxd/letterboxd_reimport.dart';

LetterboxdRecord _record(String uri, String title,
        {int? year = 2000,
        int? tmdb,
        double? rating,
        List<DateTime> days = const []}) =>
    LetterboxdRecord(
        LetterboxdFilm(
            uri: uri,
            title: title,
            year: year,
            rating: rating,
            ratedAt: rating == null || days.isEmpty ? null : days.last,
            watchedAt: days.isEmpty ? null : days.last,
            watches: days.isEmpty ? 1 : days.length,
            viewings: days),
        work: tmdb == null
            ? null
            : LetterboxdWork(
                title: title, year: year, tmdbId: tmdb, traits: const []));

void main() {
  const page = 'https://letterboxd.com/film';
  final january = DateTime(2026, 1, 1);
  final march = DateTime(2026, 3, 1);

  test('un ZIP remplace les films du ZIP d\'avant', () {
    final records = withSyncedDiary([
      _record('https://boxd.it/new', 'Neuf', days: [march])
    ], [
      _record('https://boxd.it/old', 'Vieux', days: [january])
    ]);
    expect(records.map((r) => r.film.title), ['Neuf']);
  });

  test('le même film se reconnaît à sa fiche, pas à son seul titre', () {
    // Même fiche, deux titres : la séance est déjà dans le ZIP.
    expect(
        withSyncedDiary([
          _record('https://boxd.it/a', 'Seven', tmdb: 807, days: [march])
        ], [
          _record('$page/se7en/', 'Se7en', tmdb: 807, days: [march])
        ]),
        hasLength(1));
    // Même titre, même année, mais deux films.
    expect(
        withSyncedDiary([
          _record('https://boxd.it/p', 'Pinocchio', tmdb: 1, days: [march])
        ], [
          _record('$page/pinocchio-2/', 'Pinocchio', tmdb: 2, days: [march])
        ]),
        hasLength(2));
  });

  test('seules les séances que le ZIP n\'a pas sont ajoutées', () {
    final records = withSyncedDiary([
      _record('https://boxd.it/a', 'A', days: [january])
    ], [
      _record('$page/a/', 'A', days: [january, march])
    ]);
    expect(records, hasLength(2));
    expect(records.last.film.viewings, [march]);
    expect(records.last.film.watches, 1);
    expect(records.last.film.watchedAt, march);
  });

  test('sous la même adresse, les séances et la dernière note se rejoignent',
      () {
    final records = withSyncedDiary([
      _record('$page/a/', 'A', rating: 3, days: [january])
    ], [
      _record('$page/a/', 'A', tmdb: 7, rating: 5, days: [march])
    ]);
    final record = records.single;
    expect(record.film.viewings, [january, march]);
    expect(record.film.rating, 5);
    expect(record.film.ratedAt, march);
    expect(record.film.watches, 2);
    // « Ne pas utiliser », choisi dans l'aperçu : le film ne revient pas.
    expect(record.work, isNull);
  });
}
