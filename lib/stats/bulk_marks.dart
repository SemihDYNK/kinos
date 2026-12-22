import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';

import 'viewing_backfill.dart';
import 'viewing_log.dart';

/// Au plus entre deux marquages d'un même lot.
const _gap = Duration(minutes: 1);

/// Autant de titres terminés d'affilée à moins d'une minute l'un de l'autre :
/// personne ne les a regardés, on les a marqués « vus ».
const _bulk = 4;

/// Des titres parcourus en avance rapide se suivent en moins de cette part de
/// leur durée. Passer un générique n'en fait pas perdre la moitié.
const _skimmed = 1 / 2;

/// Une séance dont seul Plex donne l'instant.
bool _timedByPlex(ViewingEvent e, KinosProfile profile) =>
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

/// Les suites d'au moins [_bulk] titres de Plex où chacun suit le précédent
/// de près, selon [close].
List<List<ViewingEvent>> _runs(List<ViewingEvent> events, KinosProfile profile,
    bool Function(Duration gap, ViewingEvent next) close) {
  final timed = [
    for (final e in events)
      if (_timedByPlex(e, profile)) e
  ]..sort((a, b) => a.at.compareTo(b.at));
  final runs = <List<ViewingEvent>>[];
  for (var i = 0, start = 0; i < timed.length; i++) {
    if (i + 1 < timed.length &&
        close(timed[i + 1].at.difference(timed[i].at), timed[i + 1])) {
      continue;
    }
    final run = timed.sublist(start, i + 1);
    if ({for (final e in run) e.identity}.length >= _bulk) runs.add(run);
    start = i + 1;
  }
  return runs;
}

/// [events] où un titre parcouru en avance rapide compte le temps passé
/// dessus, pas sa durée : ce qui sépare sa fin de celle du titre d'avant. Le
/// premier d'une suite, dont on ne sait rien, va au rythme du deuxième.
///
/// Après [withoutBulkMarks], et pour l'affichage seulement.
List<ViewingEvent> atRealPace(List<ViewingEvent> events, KinosProfile profile) {
  final spent = Map<ViewingEvent, int>.identity();
  for (final run in _runs(events, profile,
      (gap, next) => gap.inSeconds < (next.runtimeSeconds ?? 0) * _skimmed)) {
    for (var i = 0; i < run.length; i++) {
      final from = i == 0 ? 0 : i - 1;
      final seconds = run[from + 1].at.difference(run[from].at).inSeconds;
      final whole = run[i].runtimeSeconds ?? seconds;
      // Zéro voudrait dire « inconnu ».
      spent[run[i]] = seconds.clamp(1, whole < 1 ? 1 : whole);
    }
  }
  if (spent.isEmpty) return events;
  return [
    for (final e in events)
      spent[e] == null ? e : e.copyWith(watchedSeconds: spent[e])
  ];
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
  final marks = [
    for (final run in _runs(events, profile, (gap, _) => gap <= _gap)) ...run
  ];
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
