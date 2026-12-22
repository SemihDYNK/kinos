import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';

import 'viewing_backfill.dart';
import 'viewing_log.dart';

/// Au plus entre deux marquages d'un même lot, quelle que soit leur durée.
const _gap = Duration(minutes: 1);

/// Marqués un par un, ils se suivent moins vite, mais toujours en bien moins
/// de temps qu'il n'en faut pour les voir : moins de cette part de leur durée.
const _share = 1 / 4;

/// Autant de titres terminés d'affilée aussi vite : personne ne les a
/// regardés, on les a marqués « vus ».
const _bulk = 4;

/// Vrai si [next] n'a pas pu être vu depuis [previous].
bool _tooSoon(ViewingEvent previous, ViewingEvent next) {
  final gap = next.at.difference(previous.at);
  return gap <= _gap || gap.inSeconds < (next.runtimeSeconds ?? 0) * _share;
}

/// [events] où les marquages en masse de Plex ne passent plus pour des
/// séances : quand on marque une saison ou une bibliothèque, Plex date chaque
/// titre de cet instant. Le titre reste vu, sans date ; s'il a une vraie
/// séance, elle suffit.
///
/// Seulement pour l'affichage : décidé ici plutôt qu'à la lecture d'un titre
/// seul, qui ne verrait pas les autres du lot.
List<ViewingEvent> withoutBulkMarks(
    List<ViewingEvent> events, KinosProfile profile) {
  bool candidate(ViewingEvent e) =>
      e.sources.length == 1 &&
      e.sources.contains(ViewingSource.jellyfin) &&
      e.knowsDay &&
      e.servers.isNotEmpty &&
      e.servers.every((key) => isPlexServer(profile.serverId(key))) &&
      // Midi pile : un jour choisi dans Kinos, pas un instant de Plex.
      !(e.at.hour == 12 &&
          e.at.minute == 0 &&
          e.at.second == 0 &&
          e.at.millisecond == 0);

  final timed = events.where(candidate).toList()
    ..sort((a, b) => a.at.compareTo(b.at));
  final marks = <ViewingEvent>[];
  for (var i = 0, start = 0; i < timed.length; i++) {
    final ends = i + 1 == timed.length || !_tooSoon(timed[i], timed[i + 1]);
    if (!ends) continue;
    final batch = timed.sublist(start, i + 1);
    if ({for (final e in batch) e.identity}.length >= _bulk) {
      marks.addAll(batch);
    }
    start = i + 1;
  }
  if (marks.isEmpty) return events;

  final marked = Set<ViewingEvent>.identity()..addAll(marks);
  final kept = [
    for (final e in events)
      if (!marked.contains(e)) e
  ];
  final seen = <String, List<ViewingEvent>>{};
  void remember(ViewingEvent e) {
    for (final key in workKeys(e)) {
      (seen[key] ??= []).add(e);
    }
  }

  kept.forEach(remember);
  for (final e in marks) {
    if (workKeys(e)
        .any((key) => seen[key]?.any((k) => sameWork(k, e)) ?? false)) {
      continue;
    }
    final undated = e.copyWith(precision: DatePrecision.marked);
    kept.add(undated);
    remember(undated);
  }
  return kept;
}
