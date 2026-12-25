import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/letterboxd/letterboxd_reimport.dart';
import 'package:kinos/letterboxd/letterboxd_store.dart';

import 'letterboxd_friends_parser.dart';
import 'letterboxd_reviews.dart';
import 'letterboxd_friends_store.dart';
import 'letterboxd_friends_sync.dart' show LetterboxdProfileNotFound;

/// Une entrée du journal Letterboxd, lue dans le flux RSS public du profil.
class LetterboxdDiaryEntry {
  const LetterboxdDiaryEntry(
      {required this.id,
      required this.slug,
      required this.title,
      required this.watchedOn,
      this.year,
      this.tmdbId,
      this.rating,
      this.rewatch = false,
      this.review,
      this.spoilers = false});

  /// Identifiant de l'entrée dans le flux (`guid`), stable.
  final String id;
  final String slug;
  final String title;
  final int? year;
  final int? tmdbId;
  final DateTime watchedOn;

  /// Note sur 5, par demi-points.
  final double? rating;
  final bool rewatch;

  /// Le texte de la critique, quand l'entrée en a une.
  final String? review;
  final bool spoilers;

  /// La critique telle que la liste `/reviews/` la donnerait : même
  /// identifiant (`viewing:<id>`), texte complet.
  LetterboxdReview? get asReview {
    final text = review;
    final viewing = _viewing.firstMatch(id)?.group(1);
    if (text == null || viewing == null) return null;
    return LetterboxdReview(
        id: viewing,
        slug: slug,
        excerpt: text,
        rating: rating == null ? null : (rating! * 2).round(),
        date: watchedOn,
        spoilers: spoilers);
  }

  String get uri => 'https://letterboxd.com/film/$slug/';
}

final _item = RegExp(r'<item>(.*?)</item>', dotAll: true);
final _slug = RegExp(r'/film/([a-z0-9-]+)/');
final _date = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

final _viewing = RegExp(r'^letterboxd-review-(\d+)$');
final _description = RegExp(
    r'<description>\s*<!\[CDATA\[(.*?)\]\]>\s*</description>',
    dotAll: true);
final _spoilerNote =
    RegExp(r'<p>\s*<em>\s*This review may contain spoilers\.?\s*</em>\s*</p>');

/// Le texte de la critique d'une entrée du flux : sa description, sans
/// l'affiche ni l'avertissement de spoilers.
({String text, bool spoilers})? _review(String item) {
  final html = _description.firstMatch(item)?.group(1);
  if (html == null) return null;
  final spoilers = _spoilerNote.hasMatch(html);
  final text = letterboxdReviewText(html
      .replaceAll(RegExp(r'<p>\s*<img[^>]*/?>\s*</p>'), '')
      .replaceAll(_spoilerNote, ''));
  return text.isEmpty ? null : (text: text, spoilers: spoilers);
}

String? _tag(String item, String name) {
  final match = RegExp('<$name(?:\\s[^>]*)?>([^<]*)</$name>').firstMatch(item);
  final value = match?.group(1)?.trim();
  return value == null || value.isEmpty ? null : value;
}

/// Entrées du journal du flux RSS d'un profil, de la plus récente à la plus
/// ancienne. Les autres éléments du flux (listes) sont ignorés.
List<LetterboxdDiaryEntry> parseLetterboxdDiary(String xml) {
  final entries = <LetterboxdDiaryEntry>[];
  for (final match in _item.allMatches(xml)) {
    final item = match.group(1)!;
    final id = _tag(item, 'guid');
    final slug = _slug.firstMatch(_tag(item, 'link') ?? '')?.group(1);
    final title = _tag(item, 'letterboxd:filmTitle');
    final date = _date.firstMatch(_tag(item, 'letterboxd:watchedDate') ?? '');
    if (id == null || slug == null || title == null || date == null) continue;
    final year = int.tryParse(_tag(item, 'letterboxd:filmYear') ?? '');
    final tmdbId = int.tryParse(_tag(item, 'tmdb:movieId') ?? '');
    final rating = double.tryParse(_tag(item, 'letterboxd:memberRating') ?? '');
    final review = _viewing.hasMatch(id) ? _review(item) : null;
    entries.add(LetterboxdDiaryEntry(
        id: id,
        slug: slug,
        title: decodeLetterboxdText(title),
        year: year != null && year >= 1850 && year <= 2200 ? year : null,
        tmdbId: tmdbId != null && tmdbId > 0 ? tmdbId : null,
        watchedOn: DateTime(int.parse(date.group(1)!),
            int.parse(date.group(2)!), int.parse(date.group(3)!)),
        rating: rating != null &&
                rating >= .5 &&
                rating <= 5 &&
                rating * 2 == (rating * 2).roundToDouble()
            ? rating
            : null,
        rewatch: _tag(item, 'letterboxd:rewatch') == 'Yes',
        review: review?.text,
        spoilers: review?.spoilers ?? false));
  }
  return entries;
}

/// Un film de l'import a déjà la séance de [entry]. [otherName] : sous une
/// autre adresse que celle du journal, comme dans un ZIP.
bool _holds(LetterboxdRecord record, LetterboxdDiaryEntry entry,
        {bool otherName = false}) =>
    (record.film.uri == entry.uri
        ? !otherName
        : sameLetterboxdFilm(
            record,
            LetterboxdRecord(
                LetterboxdFilm(
                    uri: entry.uri, title: entry.title, year: entry.year),
                work: entry.tmdbId == null
                    ? null
                    : LetterboxdWork(
                        title: entry.title,
                        tmdbId: entry.tmdbId,
                        traits: const [])))) &&
    letterboxdDays(record.film).contains(entry.watchedOn);

/// Ajoute les nouvelles entrées du journal ([entries], de la plus ancienne
/// à la plus récente) à l'import Letterboxd. Un film déjà connu gagne un
/// visionnage, sauf si l'import le comptait déjà (date pas plus récente).
/// Une séance que le ZIP a sous un autre nom ne s'ajoute pas.
LetterboxdSnapshot mergeLetterboxdDiary(LetterboxdSnapshot snapshot,
    List<LetterboxdDiaryEntry> entries, Map<int, LetterboxdWork> works,
    {required DateTime now}) {
  final records = [...snapshot.records];
  final index = {for (final (i, r) in records.indexed) r.film.uri: i};
  for (final entry in entries) {
    if (records.any((r) => _holds(r, entry, otherName: true))) continue;
    final work = entry.tmdbId == null ? null : works[entry.tmdbId];
    final at = index[entry.uri];
    if (at == null) {
      index[entry.uri] = records.length;
      records.add(LetterboxdRecord(
          LetterboxdFilm(
              uri: entry.uri,
              title: entry.title,
              year: entry.year,
              rating: entry.rating,
              ratedAt: entry.rating == null ? null : entry.watchedOn,
              watchedAt: entry.watchedOn,
              viewings: [entry.watchedOn]),
          work: work));
      continue;
    }
    final record = records[at];
    final film = record.film;
    final counted =
        film.watchedAt != null && !entry.watchedOn.isAfter(film.watchedAt!);
    records[at] = LetterboxdRecord(
        LetterboxdFilm(
            uri: film.uri,
            title: film.title,
            year: film.year,
            rating: entry.rating ?? film.rating,
            ratedAt: entry.rating == null ? film.ratedAt : entry.watchedOn,
            watchedAt: counted ? film.watchedAt : entry.watchedOn,
            watches: counted ? film.watches : film.watches + 1,
            viewings: ({...film.viewings, entry.watchedOn}.toList()..sort())),
        work: record.work ?? work);
  }
  return LetterboxdSnapshot(updatedAt: now.toUtc(), records: records);
}

/// Un film de la bibliothèque Jellyfin, retrouvé par son identifiant TMDB.
typedef LetterboxdLibraryMovie = ({String id, bool played});

/// Ses critiques déjà en cache, complétées par celles du journal
/// ([entries], la plus récente d'abord) : une critique écrite depuis la
/// dernière lecture de `/reviews/` se lit tout de suite.
Map<String, LetterboxdReview>? mergeDiaryReviews(
    Map<String, LetterboxdReview> known, List<LetterboxdDiaryEntry> entries) {
  final reviews = {...known};
  var changed = false;
  for (final entry in entries) {
    final review = entry.asReview;
    if (review == null) continue;
    final current = reviews[review.slug];
    // Une critique plus ancienne du même film ne remplace pas la récente.
    if (current != null &&
        current.id != review.id &&
        (current.date?.isAfter(review.date!) ?? false)) {
      continue;
    }
    if (current != null &&
        current.id == review.id &&
        current.excerpt == review.excerpt) {
      continue;
    }
    reviews[review.slug] = LetterboxdReview(
        id: review.id,
        slug: review.slug,
        excerpt: review.excerpt,
        rating: review.rating,
        date: review.date,
        likes: current?.id == review.id ? current!.likes : 0,
        spoilers: review.spoilers,
        path: current?.id == review.id ? current!.path : null);
    changed = true;
  }
  return changed ? reviews : null;
}

/// Ce dont la synchronisation du journal a besoin côté Jellyfin.
abstract class LetterboxdDiaryLibrary {
  /// Films de la bibliothèque parmi [tmdbIds].
  Future<Map<int, LetterboxdLibraryMovie>> movies(Set<int> tmdbIds);

  /// Fiches (avec leurs traits, pour le profil de goût) des films [ids].
  Future<List<LetterboxdWork>> works(List<String> ids);

  /// Lève [LetterboxdFilmRefused] si le serveur refuse ce film seulement.
  Future<void> markPlayed(String id, DateTime watchedOn);
}

/// Le serveur refuse de marquer un film, pas les autres.
class LetterboxdFilmRefused implements Exception {
  const LetterboxdFilmRefused({this.again = false});

  /// Peut-être un raté passager : à retenter à la prochaine lecture.
  final bool again;
}

/// Reprend les films vus depuis la dernière fois (au cinéma, ailleurs) :
/// marqués vus dans Jellyfin s'ils sont dans la bibliothèque, et ajoutés à
/// l'import Letterboxd pour le profil de goût.
///
/// Le flux ne garde que les ~50 dernières entrées : au-delà, entre deux
/// synchronisations, l'import par fichier rattrape le reste.
class LetterboxdDiarySync {
  LetterboxdDiarySync(
      {required this.fetch,
      required this.friends,
      required this.snapshots,
      required this.library,
      this.resolve});

  final Future<String?> Function(String username) fetch;
  final LetterboxdFriendsStore friends;
  final LetterboxdStore snapshots;
  final LetterboxdDiaryLibrary library;

  /// Fiche d'un film hors bibliothèque (Seerr), si un service est relié.
  final Future<LetterboxdWork?> Function(int tmdbId)? resolve;

  /// Le nombre d'entrées du journal vues pour la première fois lors de la
  /// dernière lecture (pour dire à l'utilisateur ce qu'elle a trouvé).
  int freshEntries = 0;

  Future<void> _keepReviews(
      String username, List<LetterboxdDiaryEntry> entries) async {
    final cached = await friends.reviews(username);
    final merged = mergeDiaryReviews(cached?.reviews ?? const {}, entries);
    if (merged != null) {
      await friends.saveReviews(
          username,
          FriendReviews(merged,
              fullAt: cached?.fullAt, nextPage: cached?.nextPage));
    }
    // Le film du journal est rattaché à son slug : sa critique se retrouve
    // depuis sa fiche.
    final slugs = await friends.slugs();
    for (final e in entries) {
      if (e.tmdbId != null && slugs[e.tmdbId] == null) {
        slugs[e.tmdbId!] = e.slug;
        await friends.saveSlug('${e.tmdbId}', e.slug);
      }
    }
  }

  /// Garde-fou de la liste des entrées déjà reprises.
  static const _keep = 500;

  /// Nombre de films marqués vus dans Jellyfin.
  Future<int> run(String username,
      {required bool Function() cancelled, DateTime? now}) async {
    final xml = await fetch(username);
    if (xml == null) throw const LetterboxdProfileNotFound();
    final entries = parseLetterboxdDiary(xml);
    final known = await friends.diary();
    final fresh =
        entries.where((e) => !known.seen.contains(e.id)).toList().reversed;
    // Après un import, les séances déjà lues qu'il n'a pas : elles y
    // retournent, sans marquer leur film une seconde fois.
    final records = known.reread
        ? (await snapshots.read()).records
        : const <LetterboxdRecord>[];
    final added = [
      for (final e in entries.reversed)
        if (!known.seen.contains(e.id) ||
            (known.reread && !records.any((r) => _holds(r, e))))
          e
    ];
    final at = now ?? DateTime.now();
    freshEntries = fresh.length;
    if (cancelled()) return 0;
    var marked = 0;
    // Les nouvelles, et celles que le serveur n'a pas pu marquer la dernière
    // fois. Une entrée sortie du flux n'est plus retentée.
    final toMark = [
      for (final e in entries.reversed)
        if (!known.seen.contains(e.id) || known.unmarked.contains(e.id)) e
    ];
    final unmarked = <String>{};
    if (added.isNotEmpty || toMark.isNotEmpty) {
      Set<int> tmdbIds(List<LetterboxdDiaryEntry> of) => {
            for (final e in of)
              if (e.tmdbId != null) e.tmdbId!
          };
      final ids = tmdbIds(added);
      final asked = {...ids, ...tmdbIds(toMark)};
      final movies = asked.isEmpty
          ? const <int, LetterboxdLibraryMovie>{}
          : await library.movies(asked);
      final done = <String>{};
      for (final entry in toMark) {
        if (cancelled()) return marked;
        final movie = movies[entry.tmdbId];
        if (movie == null || movie.played || !done.add(movie.id)) continue;
        try {
          await library.markPlayed(movie.id, entry.watchedOn);
          marked++;
        } on LetterboxdFilmRefused catch (refusal) {
          if (refusal.again) unmarked.add(entry.id);
          // Sa séance compte quand même, et les films suivants aussi.
        }
      }
      final works = <int, LetterboxdWork>{};
      final wanted = [
        for (final MapEntry(key: id, value: movie) in movies.entries)
          if (ids.contains(id)) movie.id
      ];
      if (wanted.isNotEmpty) {
        for (final work in await library.works(wanted)) {
          if (work.tmdbId != null) works[work.tmdbId!] = work;
        }
      }
      for (final id in ids.where((id) => !works.containsKey(id))) {
        if (cancelled() || resolve == null) break;
        try {
          final work = await resolve!(id);
          if (work != null) works[id] = work;
        } catch (_) {
          // Sans fiche : le film compte quand même, rapproché plus tard.
        }
      }
      if (cancelled()) return marked;
      if (added.isNotEmpty) {
        await snapshots.update(
            (saved) => mergeLetterboxdDiary(saved, added, works, now: at));
      }
    }
    if (cancelled()) return marked;
    await _keepReviews(username, entries);
    final current = {for (final e in entries) e.id};
    // Un import enregistré entre-temps demande une autre lecture.
    final again = !known.reread && (await friends.diary()).reread;
    await friends.saveDiary(
        [
          ...current,
          ...known.seen.where((g) => !current.contains(g)),
        ].take(_keep),
        at,
        reread: again,
        unmarked: unmarked);
    return marked;
  }
}
