import 'letterboxd_model.dart';

/// La synchronisation du journal nomme un film par sa page ; l'export, par
/// une adresse courte (`boxd.it`).
const _filmPage = 'https://letterboxd.com/film/';

/// Au-delà, la sauvegarde ne se relirait pas (cf. [LetterboxdSnapshot]).
const _maxRecords = 20000;

/// Ce qu'un import enregistre : ses films ([imported]), et ce que la
/// synchronisation du journal avait ajouté à [saved]. Un ZIP remplace le ZIP
/// d'avant, mais un vieux ZIP ne connaît pas les séances notées depuis, et la
/// synchronisation ne les relit pas : les écarter les perdait pour de bon.
///
/// Une séance que le ZIP a déjà ne compte pas deux fois. Une entrée retirée
/// de Letterboxd reste tant que l'import n'a pas été effacé. Le film choisi
/// dans l'aperçu l'emporte, « ne pas utiliser » compris : [chosen] donne, par
/// adresse, la fiche que le film avait avant ce choix, à laquelle ses séances
/// synchronisées se reconnaissent.
List<LetterboxdRecord> withSyncedDiary(
    List<LetterboxdRecord> imported, List<LetterboxdRecord> saved,
    {Map<String, LetterboxdWork?> chosen = const {}}) {
  final records = [...imported];
  for (var record in saved) {
    if (!record.film.uri.startsWith(_filmPage)) continue;
    final synced = record;
    final choice = imported
        .where((r) =>
            chosen.containsKey(r.film.uri) &&
            sameLetterboxdFilm(
                LetterboxdRecord(r.film, work: chosen[r.film.uri]), synced))
        .firstOrNull;
    if (choice != null) {
      record = LetterboxdRecord(synced.film,
          work: choice.work, choices: choice.choices);
    }
    bool isFilm(LetterboxdRecord r) =>
        identical(r, choice) || sameLetterboxdFilm(r, record);
    final same =
        records.indexWhere((r) => r.film.uri == record.film.uri);
    if (same >= 0) {
      final known = records[same];
      records[same] = LetterboxdRecord(_joined(known.film, record.film),
          work: known.work, choices: known.choices);
      continue;
    }
    if (records.length >= _maxRecords) break;
    final seen = {
      for (final r in imported)
        if (isFilm(r)) ...letterboxdDays(r.film)
    };
    final days = letterboxdDays(record.film);
    final missing = days.where((day) => !seen.contains(day)).toList();
    if (missing.isEmpty && imported.any(isFilm)) continue;
    records.add(missing.length == days.length
        ? record
        : LetterboxdRecord(_only(record.film, missing),
            work: record.work, choices: record.choices));
  }
  return records;
}

/// Deux noms du même film. Sans fiche TMDB des deux côtés, son titre et son
/// année, que Letterboxd écrit pareil dans l'export et dans le flux.
bool sameLetterboxdFilm(LetterboxdRecord a, LetterboxdRecord b) {
  final (one, other) = (a.work?.tmdbIdentity, b.work?.tmdbIdentity);
  if (one != null && other != null) return one == other;
  return a.film.title == b.film.title && a.film.year == b.film.year;
}

DateTime _day(DateTime at) => DateTime(at.year, at.month, at.day);

/// Les jours où le film a été vu, du plus ancien au plus récent.
List<DateTime> letterboxdDays(LetterboxdFilm film) => {
      for (final at in film.viewings) _day(at),
      if (film.viewings.isEmpty)
        if (film.watchedAt case final at?) _day(at),
    }.toList()
      ..sort();

LetterboxdFilm _only(LetterboxdFilm film, List<DateTime> days) =>
    LetterboxdFilm(
        uri: film.uri,
        title: film.title,
        year: film.year,
        rating: film.rating,
        ratedAt: film.ratedAt,
        watchedAt: days.last,
        watches: days.length,
        viewings: days);

LetterboxdFilm _joined(LetterboxdFilm imported, LetterboxdFilm synced) {
  final days = {...letterboxdDays(imported), ...letterboxdDays(synced)}.toList()
    ..sort();
  final newer = synced.rating != null &&
      (imported.rating == null ||
          (synced.ratedAt ?? DateTime(0))
              .isAfter(imported.ratedAt ?? DateTime(0)));
  final watches =
      imported.watches > synced.watches ? imported.watches : synced.watches;
  return LetterboxdFilm(
      uri: imported.uri,
      title: imported.title,
      year: imported.year,
      rating: newer ? synced.rating : imported.rating,
      ratedAt: newer ? synced.ratedAt : imported.ratedAt,
      watchedAt: days.isEmpty ? null : days.last,
      watches: watches > days.length ? watches : days.length,
      viewings: days);
}
