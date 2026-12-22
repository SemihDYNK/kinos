import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/upcoming/upcoming_logic.dart' show compareUpcoming;
import 'package:kinos/upcoming/upcoming_models.dart';

/// Au plus tant de séances, et tant de sorties, dans « Votre fil ».
const threadLimit = 20;

/// Une séance du fil. Plusieurs épisodes d'une série le même jour n'en font
/// qu'une : [event] est le dernier, [count] leur nombre.
typedef ThreadSeance = ({ViewingEvent event, int count, int? rating});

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
        event: group.first,
        count: group.map((e) => e.identity).toSet().length,
        rating: (ratings[group.first.identity] ?? ratings[group.first.localKey])
            ?.value,
      )
  ];
}

/// Les prochaines sorties des titres suivis, la plus proche d'abord.
List<UpcomingEntry> threadNext(List<UpcomingEntry> entries, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return ([
    for (final e in entries)
      if (e.reasons.isNotEmpty && e.date != null && !e.date!.isBefore(today)) e
  ]..sort(compareUpcoming))
      .take(threadLimit)
      .toList();
}

/// « au cinéma », « premier épisode »…
String threadRelease(UpcomingEntry e) => switch (e.release) {
      UpcomingRelease.theatrical => 'au cinéma',
      UpcomingRelease.digital => 'en numérique',
      UpcomingRelease.physical => 'en Blu-ray et DVD',
      UpcomingRelease.television => 'à la télévision',
      UpcomingRelease.premiere => 'premier épisode',
      UpcomingRelease.season => 'saison ${e.season}',
      UpcomingRelease.episode => 'saison ${e.season}, épisode ${e.episode}',
      UpcomingRelease.unknown => '',
    };
