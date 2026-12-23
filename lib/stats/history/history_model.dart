import 'dart:math' as math;

import 'package:kinos/letterboxd/friends/letterboxd_reviews.dart';
import 'package:kinos/theme/app_theme.dart';

import '../viewing_log.dart';
import 'awards.dart';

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

/// Le format de projection d'une séance au cinéma, choisi à la main : il
/// s'écrit dans la tête du ticket (« AU CINÉMA · IMAX 70 MM »), sans rien
/// changer à l'image.
enum SeanceFormat {
  mm35('35 mm'),
  mm70('70 mm'),
  imax('IMAX'),
  imax70('IMAX 70 mm'),
  imaxLaser('IMAX laser'),
  vistavision('VistaVision'),
  dolby('Dolby Cinema'),
  fourDx('4DX'),
  screenx('ScreenX'),
  threeD('3D'),
  cinerama('Cinerama'),
  ultraPanavision('Ultra Panavision 70');

  const SeanceFormat(this.label);
  final String label;
}

/// Les polices de la citation : celles que Kinos embarque.
enum QuoteFont {
  inter('Inter'),
  condensed('Condensée'),
  rubik('Rubik'),
  openSans('Open Sans'),
  italic('Italique');

  const QuoteFont(this.label);
  final String label;
}

/// Quelques mots de la critique, posés sur l'affiche : le texte (les
/// retours à la ligne sont les siens), sa police, sa taille (1 : la taille
/// de base), et sa place dans ce que les autres éléments du recto laissent
/// libre ([x] : 0 à gauche, 1 à droite ; [y] : 0 en haut, 1 en bas).
class SeanceQuote {
  const SeanceQuote(
      {required this.text,
      this.y = .5,
      this.x = 0,
      this.size = 1,
      this.font = QuoteFont.inter});

  final String text;
  final double y;
  final double x;
  final double size;
  final QuoteFont font;

  static const sizeMin = .6;
  static const sizeMax = 2.4;

  SeanceQuote copyWith(
          {String? text,
          double? y,
          double? x,
          double? size,
          QuoteFont? font}) =>
      SeanceQuote(
          text: text ?? this.text,
          y: y ?? this.y,
          x: x ?? this.x,
          size: size ?? this.size,
          font: font ?? this.font);
}

/// Une séance qui sort de l'ordinaire ; chacune a sa matière, une seule
/// par ticket, la plus rare d'abord (cf. [pickSpecial]).
enum SeanceSpecial {
  /// Le dernier épisode d'une série terminée : les affiches des saisons.
  seriesFinale,

  /// Le dernier épisode d'une saison vue : l'affiche de la saison, et la
  /// carte à poinçons (un rond par saison).
  seasonFinale,

  /// Vue en salle avant la sortie : l'affiche sur métal holographique.
  preview,

  /// Vue en salle le jour de la sortie : le logo en dorure à chaud.
  openingDay,

  /// Lauréat de l'Oscar du meilleur film : la tranche dorée.
  oscar,

  /// Palme d'or : la tranche de cristal, aux couleurs du film.
  palme,

  /// César du meilleur film : la tranche de bronze froissé.
  cesar,

  /// Vue en salle des années après la sortie : un vieux tirage.
  rerelease,

  /// Un vieux film, vu ailleurs qu'en salle : pellicule ancienne.
  classic;

  String get label => switch (this) {
        seriesFinale => 'Fin de série',
        seasonFinale => 'Fin de saison',
        preview => 'Avant-première',
        openingDay => 'Jour de sortie',
        oscar => 'Oscarisé',
        palme => "Palme d'or",
        cesar => 'César',
        rerelease => 'Ressortie',
        classic => 'Classique',
      };

  /// Un prix : sa ligne le nomme déjà.
  bool get isPrize => this == oscar || this == palme || this == cesar;

  /// Celles qui ne valent qu'en salle.
  bool get cinemaOnly =>
      this == preview || this == openingDay || this == rerelease;
}

/// La matière d'une séance parmi celles qui s'y appliquent : la plus rare
/// (l'ordre de [SeanceSpecial]).
(SeanceSpecial, String)? pickSpecial(Iterable<(SeanceSpecial, String)?> all) {
  (SeanceSpecial, String)? best;
  for (final one in all.nonNulls) {
    if (best == null || one.$1.index < best.$1.index) best = one;
  }
  return best;
}

/// Ce que le ticket d'une fin de saison ou de série sait de la série : le
/// verso parle d'elle, pas de l'épisode.
class SeasonEndInfo {
  const SeasonEndInfo(
      {required this.season,
      required this.seasons,
      required this.episodes,
      required this.totalEpisodes,
      required this.span,
      required this.studios,
      required this.cast,
      this.awarded = const {}});

  /// Les saisons primées aux Emmy : leur rond est plein, en or.
  final Set<int> awarded;

  /// La saison qui finit, le nombre de saisons de la série, et d'épisodes
  /// de cette saison puis de toute la série.
  final int season;
  final int seasons;
  final int episodes;
  final int totalEpisodes;

  /// « 2008 – 2013 », si les années sont connues.
  final String? span;
  final List<String> studios;
  final List<String> cast;

  /// Sous le titre, au verso : « 2008 – 2013 · 5 saisons · 62 épisodes »
  /// pour la fin de la série, « Saison 3 · 13 épisodes » pour une saison.
  String line({required bool finale}) => finale
      ? [
          if (span != null) span!,
          '$seasons saison${seasons > 1 ? 's' : ''}',
          '$totalEpisodes épisode${totalEpisodes > 1 ? 's' : ''}',
        ].join(' · ')
      : 'Saison $season · $episodes épisode${episodes > 1 ? 's' : ''}';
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
    this.onPlex = false,
    this.release,
    this.runtimeMinutes,
    this.format,
    this.quote,
    this.prizes = const [],
    this.awards,
  });

  final ViewingEvent event;

  /// Le format de projection choisi (au cinéma seulement) et la citation
  /// posée sur l'affiche.
  final SeanceFormat? format;
  final SeanceQuote? quote;

  /// L'heure de la lecture dans Jellyfin, quand le journal ne la donne
  /// pas (une séance notée sur Letterboxd, lue à la maison).
  final DateTime? playedAt;

  /// Lue sur un serveur Plex, pas Jellyfin.
  final bool onPlex;

  /// La sortie en salle en France (TMDB, par Seerr), quand on la connaît.
  final DateTime? release;

  /// La durée du film selon TMDB (par Seerr), pour une séance que le
  /// journal ne chronomètre pas (au cinéma).
  final int? runtimeMinutes;
  final SeanceVenue venue;
  final SeanceSpecial? special;

  /// « 2 jours avant la sortie », « 7 ans après la sortie ».
  final String? specialDetail;

  /// Les prix du titre, le premier d'abord : filtres, et dessin du 5/5.
  final List<SeancePrize> prizes;

  /// La ligne gravée qui les cite ([awardLine]).
  final String? awards;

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
    bool? onPlex,
    SeanceSpecial? special,
    String? specialDetail,
    DateTime? release,
    int? runtimeMinutes,
    int? rating,
    SeanceFormat? format,
    SeanceQuote? quote,
    List<SeancePrize>? prizes,
    String? awards,
    bool clearSpecial = false,
    bool clearFormat = false,
  }) =>
      Seance(
        event: event,
        venue: venue ?? this.venue,
        number: number,
        special: clearSpecial ? null : special ?? this.special,
        specialDetail:
            clearSpecial ? null : specialDetail ?? this.specialDetail,
        rating: rating ?? this.rating,
        review: review,
        playedAt: playedAt,
        onPlex: onPlex ?? this.onPlex,
        release: release ?? this.release,
        runtimeMinutes: runtimeMinutes ?? this.runtimeMinutes,
        format: clearFormat ? null : format ?? this.format,
        quote: quote ?? this.quote,
        prizes: prizes ?? this.prizes,
        awards: awards ?? this.awards,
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
  final days = event.isMovie && event.knowsDay && release != null
      ? _day(event.at).difference(_day(release)).inDays
      : null;
  // Lue dans Kinos : à la maison, sans doute. Lue dans Jellyfin seulement :
  // à la maison, sauf si le journal Letterboxd la date dans les premiers
  // jours de la sortie en salle (la « lecture » n'est alors qu'un marquage).
  if (event.sources.contains(ViewingSource.kinos)) return SeanceVenue.home;
  final jellyfinRead = event.sources.contains(ViewingSource.jellyfin) ||
      playedNear(event, playedAt);
  final inTheaters = event.sources.contains(ViewingSource.letterboxd) &&
      days != null &&
      days <= AppHistoryLayout.cinemaOnlyDays;
  if (jellyfinRead && !inTheaters) return SeanceVenue.home;
  if (days != null && days <= AppHistoryLayout.cinemaWindowDays) {
    return SeanceVenue.cinema;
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
/// ou plus entre sa sortie et la séance. L'âge se compte depuis la plus
/// ancienne année connue : la « sortie » de Seerr est celle de France, qui
/// peut être une ressortie (Yojimbo, 1961, sorti en salle en France bien
/// plus tard).
(SeanceSpecial, String)? classicOf(ViewingEvent event,
    {DateTime? release, int? year}) {
  if (!event.isMovie) return null;
  final years = [release?.year, year, event.year].nonNulls;
  if (years.isEmpty) return null;
  final from = years.reduce(math.min);
  if (event.at.year - from < AppHistoryLayout.classicYears) return null;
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
  String serverKey = '',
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
    // [played] vient de la bibliothèque du serveur [serverKey].
    final playedAt =
        event.jellyfinServer == serverKey ? played[event.jellyfinId] : null;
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

/// La matière d'un film primé, d'après [awards] : celle de son premier prix,
/// avec la ligne qui les cite tous.
(SeanceSpecial, String)? prizeOf(List<Award> awards) {
  final special = awards.firstOrNull?.prize.special;
  return special == null ? null : (special, awardLine(awards)!);
}

/// Un titre sans casse, accents ni ponctuation, pour comparer.
String foldTitle(String title) {
  const from = 'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœæōū';
  const to = 'aaaaaaceeeeiiiinooooouuuuyyoaou';
  final buffer = StringBuffer();
  for (final rune in title.toLowerCase().runes) {
    final c = String.fromCharCode(rune);
    final i = from.indexOf(c);
    final folded = i < 0 ? c : to[i];
    if (RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(folded)) {
      buffer.write(folded);
    }
  }
  return buffer.toString();
}
