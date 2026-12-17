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
  rerelease,

  /// Un vieux film, vu ailleurs qu'en salle : pellicule ancienne.
  classic;

  String get label => switch (this) {
        preview => 'Avant-première',
        openingDay => 'Jour de sortie',
        rerelease => 'Ressortie',
        classic => 'Classique',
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
    this.playedAt,
  });

  final ViewingEvent event;

  /// L'heure de la lecture dans Jellyfin, quand le journal ne la donne
  /// pas (une séance notée sur Letterboxd, lue à la maison).
  final DateTime? playedAt;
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

  /// L'heure de la séance, quand on la connaît (lue dans Kinos ou
  /// Jellyfin) : « 21:04 ».
  DateTime? get time {
    final at =
        event.sources.contains(ViewingSource.kinos) ? event.at : playedAt;
    return at == null || (at.hour == 0 && at.minute == 0) ? null : at;
  }

  bool get timed => time != null;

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
        playedAt: playedAt,
      );
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Une lecture Jellyfin [playedAt] décrit la séance [event] : elle tombe à
/// un jour près (une séance notée le lendemain sur Letterboxd).
bool playedNear(ViewingEvent event, DateTime? playedAt) =>
    playedAt != null &&
    event.knowsDay &&
    _day(playedAt).difference(_day(event.at)).inDays.abs() <= 1;

/// Le lieu d'une séance : celui choisi à la main, sinon la maison si elle a
/// été lue dans Kinos ou Jellyfin (ou si Jellyfin l'a lue ce jour-là,
/// [playedAt]), sinon le cinéma si elle tombe dans les
/// [AppHistoryLayout.cinemaWindowDays] jours qui suivent la sortie en salle
/// [release] (ou avant), sinon ailleurs.
SeanceVenue venueOf(ViewingEvent event,
    {SeanceVenue? chosen, DateTime? release, DateTime? playedAt}) {
  if (chosen != null) return chosen;
  if (event.sources.contains(ViewingSource.kinos) ||
      event.sources.contains(ViewingSource.jellyfin) ||
      playedNear(event, playedAt)) {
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

/// Un vieux film vu hors des salles : [AppHistoryLayout.classicYears] ans
/// ou plus entre sa sortie ([release], ou l'année [year]) et la séance.
(SeanceSpecial, String)? classicOf(ViewingEvent event,
    {DateTime? release, int? year}) {
  if (!event.isMovie) return null;
  final from = release?.year ?? year ?? event.year;
  if (from == null || event.at.year - from < AppHistoryLayout.classicYears) {
    return null;
  }
  return (SeanceSpecial.classic, 'film de $from');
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
  Map<String, DateTime> played = const {},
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
    final playedAt = event.jellyfinId == null ? null : played[event.jellyfinId];
    final near = playedNear(event, playedAt);
    seances.add(Seance(
      event: event,
      venue: venueOf(event,
          chosen: chosen[event.key], playedAt: near ? playedAt : null),
      number: number,
      rating: ratingOf(event),
      playedAt: near && _day(playedAt!) == _day(event.at) ? playedAt : null,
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
        review: review,
        playedAt: s.playedAt);
  }
  return seances.reversed.toList();
}

/// Un morceau de critique qu'on peut garder ou retirer : une phrase,
/// dans sa ligne, dans son paragraphe.
class ReviewUnit {
  const ReviewUnit(this.text,
      {required this.paragraph, required this.line, required this.before});
  final String text;

  /// Rang du paragraphe, et de la ligne dans la critique.
  final int paragraph;
  final int line;

  /// Ce qui le sépare du morceau d'avant : rien, une espace, un saut de
  /// ligne ou de paragraphe.
  final String before;
}

final _sentence = RegExp(r'[^.!?…]+[.!?…]+["»”)]*|[^.!?…]+$');

/// Les morceaux d'une critique : chaque paragraphe, chaque ligne, puis
/// chaque phrase — une critique sans ponctuation se découpe quand même.
List<ReviewUnit> reviewUnits(String text) {
  final units = <ReviewUnit>[];
  var line = 0;
  final paragraphs = text
      .trim()
      .split(RegExp(r'\n\s*\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  for (final (p, paragraph) in paragraphs.indexed) {
    final lines = paragraph
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    for (final (l, text) in lines.indexed) {
      final sentences = _sentence
          .allMatches(text)
          .map((m) => m.group(0)!.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      for (final (k, sentence)
          in (sentences.isEmpty ? [text] : sentences).indexed) {
        units.add(ReviewUnit(sentence,
            paragraph: p,
            line: line,
            before: units.isEmpty
                ? ''
                : k > 0
                    ? ' '
                    : l > 0
                        ? '\n'
                        : '\n\n'));
      }
      line++;
    }
  }
  return units.isEmpty
      ? [ReviewUnit(text.trim(), paragraph: 0, line: 0, before: '')]
      : units;
}

/// Les phrases d'un texte, ponctuation comprise.
List<String> sentencesOf(String text) =>
    [for (final unit in reviewUnits(text)) unit.text];

/// Des morceaux entiers jusqu'à [max] caractères, puis « […] ».
String excerptOf(String text, {int max = AppHistoryLayout.excerptMax}) {
  if (text.length <= max) return text;
  final units = reviewUnits(text);
  final kept = <int>{};
  var length = 0;
  for (final (i, unit) in units.indexed) {
    length += unit.before.length + unit.text.length;
    if (length > max) break;
    kept.add(i);
  }
  if (kept.isEmpty) return '${text.substring(0, max).trimRight()} […]';
  return passageOf(units, kept);
}

/// Le passage choisi : les morceaux [picked], à leur place (lignes et
/// paragraphes gardés), les sauts marqués « […] ».
String passageOf(List<ReviewUnit> units, Set<int> picked) {
  final kept = picked.where((i) => i >= 0 && i < units.length).toList()..sort();
  if (kept.isEmpty) return '';
  final out = StringBuffer(kept.first > 0 ? '[…] ' : '');
  for (final (k, i) in kept.indexed) {
    if (k > 0) {
      if (i == kept[k - 1] + 1) {
        out.write(units[i].before);
      } else {
        // Le saut le plus fort franchi : un paragraphe, une ligne.
        final skipped = [
          for (var j = kept[k - 1] + 1; j <= i; j++) units[j].before
        ];
        out.write(' […]');
        out.write(skipped.contains('\n\n')
            ? '\n\n'
            : skipped.contains('\n')
                ? '\n'
                : ' ');
      }
    }
    out.write(units[i].text);
  }
  if (kept.last < units.length - 1) out.write(' […]');
  return '$out';
}
