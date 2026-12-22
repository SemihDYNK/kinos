import 'dart:math' as math;

import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/upcoming/upcoming_logic.dart' show compareUpcoming;
import 'package:kinos/upcoming/upcoming_models.dart';

/// Au plus tant de séances, et tant de sorties, dans « Votre fil ».
const threadLimit = 20;

/// En dessous, les grandes sorties complètent la droite du fil.
const threadNextFloor = 5;

/// Une séance du fil. Plusieurs épisodes d'une série le même jour n'en font
/// qu'une : [events], le dernier d'abord, [count] leur nombre.
typedef ThreadSeance = ({List<ViewingEvent> events, int count, int? rating});

/// Les dernières séances dont le jour est connu, la plus ancienne d'abord.
List<ThreadSeance> threadPast(
    List<ViewingEvent> events, Map<String, KinosRating> ratings) {
  int order(ViewingEvent a, ViewingEvent b) {
    final day = ViewingEvent.dayOf(b.at).compareTo(ViewingEvent.dayOf(a.at));
    if (day != 0) return day;
    final at = b.at.compareTo(a.at);
    if (at != 0) return at;
    return ((b.season ?? 0) * 100000 + (b.episode ?? 0))
        .compareTo((a.season ?? 0) * 100000 + (a.episode ?? 0));
  }

  final dated = [
    for (final e in events)
      if (e.completed && e.knowsDay) e
  ]..sort(order);
  final groups = <String, List<ViewingEvent>>{};
  for (final e in dated) {
    final work = e.isMovie
        ? e.identity
        : 'serie:${e.seriesTitle?.trim().toLowerCase() ?? e.identity}';
    final key = '${ViewingEvent.dayOf(e.at)}:$work';
    if (groups[key] == null && groups.length == threadLimit) break;
    (groups[key] ??= []).add(e);
  }
  return [
    for (final group in groups.values.toList().reversed)
      (
        events: group,
        count: group.map((e) => e.identity).toSet().length,
        rating: (ratings[group.first.identity] ?? ratings[group.first.localKey])
            ?.value,
      )
  ];
}

/// Les prochaines sorties, la plus proche d'abord : ce que la personne attend
/// (suivis, watchlist, Radarr et Sonarr), complété par les grandes sorties
/// tant qu'il y a moins de [threadNextFloor] titres.
List<UpcomingEntry> threadNext(List<UpcomingEntry> entries, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final dated = [
    for (final e in entries)
      if (e.date != null && !e.date!.isBefore(today)) e
  ]..sort(compareUpcoming);
  final mine = dated.where((e) => e.reasons.isNotEmpty).take(threadLimit);
  final big = dated
      .where((e) => e.reasons.isEmpty && e.big)
      .take(math.max(0, threadNextFloor - mine.length));
  return [...mine, ...big]..sort(compareUpcoming);
}

/// « au cinéma », « premier épisode »…
String threadRelease(UpcomingEntry e) => e.reasons.isEmpty && e.big
    ? 'grande sortie'
    : switch (e.release) {
        UpcomingRelease.theatrical => 'au cinéma',
        UpcomingRelease.digital => 'en numérique',
        UpcomingRelease.physical => 'en Blu-ray et DVD',
        UpcomingRelease.television => 'à la télévision',
        UpcomingRelease.premiere => 'premier épisode',
        UpcomingRelease.season => 'saison ${e.season}',
        UpcomingRelease.episode => 'saison ${e.season}, épisode ${e.episode}',
        UpcomingRelease.unknown => '',
      };
