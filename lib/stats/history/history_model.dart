import 'package:kinos/letterboxd/friends/letterboxd_reviews.dart';
import 'package:kinos/theme/app_theme.dart';

import '../viewing_log.dart';

/// Où une séance a eu lieu.
enum SeanceVenue {
  /// Lue dans Kinos ou Jellyfin : à la maison.
  home,

  /// Au cinéma : marqué à la main, ou présumé (cf. [venueOf]).
  cinema,

  /// Ailleurs : le journal Letterboxd seul, lieu inconnu.
  elsewhere;

  String get label => switch (this) {
        home => 'Kinos',
        cinema => 'Au cinéma',
        elsewhere => 'Ailleurs',
      };
}

/// Une séance au cinéma qui sort de l'ordinaire ; chacune a sa matière.
enum SeanceSpecial {
  /// Vue avant la sortie en salle : verre irisé.
  preview,

  /// Vue le jour de la sortie : métal satiné.
  openingDay,

  /// Vue en salle des années après la sortie : tirage argentique.
  rerelease;

  String get label => switch (this) {
        preview => 'Avant-première',
        openingDay => 'Jour de sortie',
        rerelease => 'Ressortie',
      };
}

/// Une séance du journal, avec ce qu'en montre son ticket.
class Seance {
  const Seance({
    required this.event,
    required this.venue,
    required this.number,
    this.special,
    this.specialDetail,
    this.rating,
    this.review,
  });

  final ViewingEvent event;
  final SeanceVenue venue;
  final SeanceSpecial? special;

  /// « 2 jours avant la sortie », « 7 ans après la sortie ».
  final String? specialDetail;

  /// 1 pour la première séance de ce titre, 2 pour la suivante…
  final int number;

  /// Note sur 10 (Kinos, sinon Letterboxd).
  final int? rating;

  /// Sa critique Letterboxd, écrite ce jour-là.
  final LetterboxdReview? review;

  String get id => event.key;
  bool get rewatch => number > 1 || event.rewatch;

  /// L'heure est connue (lue dans Kinos) : « 21:04 ».
  bool get timed =>
      event.sources.contains(ViewingSource.kinos) &&
      (event.at.hour != 0 || event.at.minute != 0);

  Seance copyWith({
    SeanceVenue? venue,
    SeanceSpecial? special,
    String? specialDetail,
    bool clearSpecial = false,
  }) =>
      Seance(
        event: event,
        venue: venue ?? this.venue,
        number: number,
        special: clearSpecial ? null : special ?? this.special,
        specialDetail:
            clearSpecial ? null : specialDetail ?? this.specialDetail,
        rating: rating,
        review: review,
      );
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Le lieu d'une séance : celui choisi à la main, sinon la maison si elle a
/// été lue dans Kinos ou Jellyfin, sinon le cinéma si elle tombe dans les
/// [AppHistoryLayout.cinemaWindowDays] jours qui suivent la sortie en salle
/// [release] (ou avant), sinon ailleurs.
SeanceVenue venueOf(ViewingEvent event,
    {SeanceVenue? chosen, DateTime? release}) {
  if (chosen != null) return chosen;
  if (event.sources.contains(ViewingSource.kinos) ||
      event.sources.contains(ViewingSource.jellyfin)) {
    return SeanceVenue.home;
  }
  if (event.isMovie && event.knowsDay && release != null) {
    final days = _day(event.at).difference(_day(release)).inDays;
    if (days <= AppHistoryLayout.cinemaWindowDays) return SeanceVenue.cinema;
  }
  return SeanceVenue.elsewhere;
}

/// Ce qu'une séance au cinéma a de spécial, d'après la sortie en salle
/// [release] (ou l'année du film [year] faute de date).
(SeanceSpecial, String)? specialOf(ViewingEvent event,
    {DateTime? release, int? year}) {
  if (!event.isMovie) return null;
  if (release != null && event.knowsDay) {
    final days = _day(event.at).difference(_day(release)).inDays;
    if (days < 0) {
      return (
        SeanceSpecial.preview,
        days == -1 ? 'la veille de la sortie' : '${-days} jours avant la sortie'
      );
    }
    if (days == 0) return (SeanceSpecial.openingDay, 'le jour de la sortie');
  }
  final from = release?.year ?? year ?? event.year;
  if (from != null) {
    final years = event.at.year - from;
    if (years >= AppHistoryLayout.rereleaseYears) {
      return (SeanceSpecial.rerelease, '$years ans après la sortie');
    }
  }
  return null;
}

/// Les séances de [events], de la plus récente à la plus ancienne : leur
/// rang (première séance, revu), leur note et leur critique. Le lieu est
/// celui qu'on sait sans réseau ([chosen], la maison) ; le cinéma présumé
/// et les séances spéciales se complètent au ticket, date de sortie connue.
List<Seance> buildSeances(
  List<ViewingEvent> events, {
  required Map<String, SeanceVenue> chosen,
  required int? Function(ViewingEvent event) ratingOf,
  required Map<int, LetterboxdReview> reviews,
}) {
  final sorted = [...events]..sort((a, b) => a.at.compareTo(b.at));
  final counts = <String, int>{};
  final byFilm = <int, List<int>>{};
  final seances = <Seance>[];
  for (final event in sorted) {
    final number = counts[event.identity] = (counts[event.identity] ?? 0) + 1;
    if (event.isMovie && event.tmdbId != null) {
      (byFilm[event.tmdbId!] ??= []).add(seances.length);
    }
    seances.add(Seance(
      event: event,
      venue: venueOf(event, chosen: chosen[event.key]),
      number: number,
      rating: ratingOf(event),
    ));
  }
  // La critique va à la séance du même jour ; sinon à la dernière séance
  // d'avant la critique ; sinon à la dernière.
  for (final MapEntry(key: tmdb, value: review) in reviews.entries) {
    final indexes = byFilm[tmdb];
    if (indexes == null) continue;
    final date = review.date == null ? null : _day(review.date!);
    int? pick;
    if (date != null) {
      pick =
          indexes.where((i) => _day(seances[i].event.at) == date).lastOrNull ??
              indexes
                  .where((i) => !_day(seances[i].event.at).isAfter(date))
                  .lastOrNull;
    }
    pick ??= indexes.last;
    final s = seances[pick];
    seances[pick] = Seance(
        event: s.event,
        venue: s.venue,
        number: s.number,
        rating: s.rating,
        review: review);
  }
  return seances.reversed.toList();
}

/// Les phrases d'un texte, ponctuation comprise.
List<String> sentencesOf(String text) {
  final found = RegExp(r'[^.!?…]+[.!?…]+["»”)]*|[^.!?…]+$')
      .allMatches(text)
      .map((m) => m.group(0)!.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  return found.isEmpty ? [text.trim()] : found;
}

/// Des phrases entières jusqu'à [max] caractères, puis « […] ».
String excerptOf(String text, {int max = AppHistoryLayout.excerptMax}) {
  if (text.length <= max) return text;
  final kept = StringBuffer();
  for (final sentence in sentencesOf(text)) {
    if (kept.length + sentence.length + 1 > max) break;
    if (kept.isNotEmpty) kept.write(' ');
    kept.write(sentence);
  }
  final cut = kept.isEmpty ? text.substring(0, max).trimRight() : '$kept';
  return '$cut […]';
}

/// Le passage choisi : les phrases [picked], les sauts marqués « […] ».
String passageOf(List<String> sentences, Set<int> picked) {
  final kept = picked.where((i) => i >= 0 && i < sentences.length).toList()
    ..sort();
  if (kept.isEmpty) return '';
  final out = StringBuffer(kept.first > 0 ? '[…] ' : '');
  for (final (k, i) in kept.indexed) {
    if (k > 0) out.write(i == kept[k - 1] + 1 ? ' ' : ' […] ');
    out.write(sentences[i]);
  }
  if (kept.last < sentences.length - 1) out.write(' […]');
  return '$out';
}
