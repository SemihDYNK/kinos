import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/letterboxd/letterboxd_providers.dart';
import 'package:kinos/letterboxd/letterboxd_store.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/items/season_model.dart';
import 'package:kinos/models/items/series_model.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_history.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/engine/arr_jellyfin_dedup.dart';
import 'package:kinos/recommendations/models/trait.dart';

import 'package:kinos/ratings/kinos_ratings.dart';

import 'viewing_log.dart';
import 'viewing_recorder.dart';
import 'watch_date/watch_date.dart';

final _log = Logger('Viewing');

/// « science fiction » → « Science Fiction » : les traits Letterboxd sont
/// normalisés en minuscules, l'affichage reprend des majuscules.
String _display(String value) => value
    .split(' ')
    .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
    .join(' ');

List<String> _traits(LetterboxdWork? work, TraitKind kind, [int? take]) {
  final values = [
    for (final t in work?.traits ?? const <TraitKey>[])
      if (t.kind == kind) _display(t.value)
  ];
  return take == null ? values : values.take(take).toList();
}

/// Les séances du journal Letterboxd : une par date du journal (les films
/// sans date ne vont pas dans la frise). [library] donne les métadonnées
/// Jellyfin des films de la bibliothèque, plus justes que les traits ; elle
/// est celle du serveur [serverKey]. Un film d'un autre serveur garde ce que
/// [known], le journal d'avant, en disait.
List<ViewingEvent> letterboxdViewings(LetterboxdSnapshot snapshot,
    {Map<String, ItemBaseModel> library = const {},
    String serverKey = '',
    Iterable<ViewingEvent> known = const []}) {
  final before = <String, ViewingEvent>{};
  for (final event in known) {
    if (!event.isMovie || event.runtimeSeconds == null) continue;
    for (final key in [event.identity, event.localKey].nonNulls) {
      before.putIfAbsent(key, () => event);
    }
  }
  final events = <ViewingEvent>[];
  for (final record in snapshot.records) {
    final film = record.film;
    final work = record.work;
    // Une série vue sur Letterboxd n'a ni épisodes ni durée : elle nourrit
    // les goûts et les notes, pas le journal des films.
    if (work?.isSeries == true) continue;
    final here = work?.jellyfinServer == serverKey;
    final item =
        here && work?.jellyfinId != null ? library[work!.jellyfinId] : null;
    final old = work == null || here || work.jellyfinId == null
        ? null
        : before[work.identity] ??
            before[localIdentity(work.jellyfinServer, work.jellyfinId!)];
    final meta = item != null
        ? viewingMetadata(item)
        : old == null
            ? null
            : (
                tmdbId: old.tmdbId,
                year: old.year,
                genres: old.genres,
                directors: old.directors,
                cast: old.cast,
                studios: old.studios,
              );
    final tmdb = work?.tmdbId ?? meta?.tmdbId;
    final slug = Uri.parse(film.uri).pathSegments.where((s) => s.isNotEmpty);
    final identity = tmdb != null
        ? 'tmdb:movie:$tmdb'
        : work?.jellyfinId != null
            ? localIdentity(work!.jellyfinServer, work.jellyfinId!)
            : 'letterboxd:${slug.isEmpty ? film.uri : slug.last}';
    final runtime = item?.overview.runTime?.inSeconds ?? old?.runtimeSeconds;
    // Un import antérieur aux dates du journal n'a que la dernière séance.
    final dates = film.viewings.isNotEmpty
        ? film.viewings
        : [if (film.watchedAt case final at?) at];
    for (final (index, date) in dates.indexed) {
      events.add(ViewingEvent(
        identity: identity,
        kind: 'movie',
        title: item?.name ?? old?.title ?? film.title,
        at: DateTime(date.year, date.month, date.day),
        runtimeSeconds: runtime,
        sources: const {ViewingSource.letterboxd},
        jellyfinId: work?.jellyfinId,
        jellyfinServer: work?.jellyfinServer ?? '',
        tmdbId: tmdb,
        year: film.year ?? meta?.year,
        genres: meta?.genres ?? _traits(work, TraitKind.genre),
        directors: meta?.directors ?? _traits(work, TraitKind.director),
        cast: meta?.cast ?? _traits(work, TraitKind.actor, 3),
        studios: meta?.studios ?? _traits(work, TraitKind.studio),
        rewatch: index > 0,
      ));
    }
  }
  return events;
}

/// Les séances déduites de Jellyfin : sa dernière date de lecture, pour ce
/// qui est vu (un film, un épisode). Un titre marqué à la main prend la
/// date choisie et sa précision ; marqué sans date, il n'a pas de séance.
/// [items] et [marks] sont du serveur [serverKey] ; [seriesTmdb] va de
/// l'identifiant d'une série chez lui à son TMDB.
List<ViewingEvent> jellyfinViewings(Iterable<ItemBaseModel> items,
        {Map<String, WatchMark> marks = const {},
        String serverKey = '',
        Map<String, int> seriesTmdb = const {}}) =>
    [
      for (final item in items)
        if (item.userData.played && item.userData.lastPlayed != null)
          if (item is MovieModel || item is EpisodeModel)
            if (withMark(
                    _jellyfinEvent(item, item.userData.lastPlayed!.toLocal(),
                        serverKey, seriesTmdb[item.parentId]),
                    item.userData.lastPlayed!,
                    marks[item.id])
                case final event?)
              event,
    ];

/// Les clés par lesquelles une œuvre se reconnaît : son identité, mais aussi
/// son identifiant Jellyfin, son film TMDB, ou à défaut son titre et son
/// année. Deux séances de la même œuvre n'ont pas toujours la même identité
/// (un film de la bibliothèque sans TMDB d'un côté, le même avec TMDB de
/// l'autre) : sans ces clés, elles faisaient de faux doublons.
///
/// Un épisode change d'identifiant d'un serveur à l'autre : il se reconnaît à
/// sa série et à son numéro.
Set<String> workKeys(ViewingEvent e) {
  String plain(String? text) => (text ?? '')
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();
  final title = plain(e.title);
  final series = plain(e.seriesTitle);
  // Jellyfin donne 0 à un épisode sans numéro : il n'en désigne aucun.
  final number = e.isMovie || e.season == null || (e.episode ?? 0) <= 0
      ? null
      : '${e.season}|${e.episode}';
  return {
    e.identity,
    if (e.localKey case final key? when e.isMovie) key,
    if (e.tmdbId != null && e.isMovie) 'tmdb:movie:${e.tmdbId}',
    if (e.isMovie && e.year != null && title.isNotEmpty) 't:$title|${e.year}',
    if (number != null && e.seriesTmdbId != null)
      'ep:tmdb:${e.seriesTmdbId}|$number',
    if (number != null && series.isNotEmpty) 'ep:t:$series|$number',
  };
}

/// Deux films que TMDB distingue, même s'ils portent le même titre.
bool _twoFilms(ViewingEvent a, ViewingEvent b) =>
    a.isMovie &&
    b.isMovie &&
    a.tmdbId != null &&
    b.tmdbId != null &&
    a.tmdbId != b.tmdbId;

/// Vrai si [a] et [b] sont la même œuvre. Deux épisodes d'un même serveur le
/// disent par leur identifiant : deux séries peuvent porter le même titre.
bool sameWork(ViewingEvent a, ViewingEvent b) {
  if (a.identity == b.identity) return true;
  if (a.isMovie != b.isMovie) return false;
  if (_twoFilms(a, b)) return false;
  if (!a.isMovie) {
    if (a.localKey != null &&
        b.localKey != null &&
        a.jellyfinServer == b.jellyfinServer) {
      return a.localKey == b.localKey;
    }
    if (a.seriesTmdbId != null &&
        b.seriesTmdbId != null &&
        a.seriesTmdbId != b.seriesTmdbId) {
      return false;
    }
  }
  return workKeys(a).intersection(workKeys(b)).isNotEmpty;
}

/// Le titre d'une fiche du serveur [serverKey], à comparer aux séances.
ViewingEvent shownWork(ItemBaseModel item,
    {int? tmdbId, String serverKey = ''}) {
  final event = _jellyfinEvent(item, DateTime(0), serverKey, null);
  return tmdbId == null || !event.isMovie
      ? event
      : ViewingEvent(
          identity: 'tmdb:movie:$tmdbId',
          kind: event.kind,
          title: event.title,
          at: event.at,
          jellyfinId: item.id,
          jellyfinServer: serverKey,
          tmdbId: tmdbId,
        );
}

/// La date Letterboxd prime sur tout : un film du journal Letterboxd ne
/// garde aucune séance venue seulement de Jellyfin.
List<ViewingEvent> withoutLetterboxdFilms(
    List<ViewingEvent> jellyfin, List<ViewingEvent> letterboxd) {
  final films = <String, List<ViewingEvent>>{};
  for (final e in letterboxd) {
    if (!e.isMovie) continue;
    for (final key in workKeys(e)) {
      (films[key] ??= []).add(e);
    }
  }
  return [
    for (final e in jellyfin)
      if (!e.isMovie ||
          !workKeys(e).any((key) => (films[key] ?? const <ViewingEvent>[])
              .any((film) => !_twoFilms(film, e))))
        e
  ];
}

/// Comme [withoutLetterboxdFilms], quand l'un des deux côtés n'a pas de TMDB
/// et que le film n'y porte pas le même titre : tous les titres connus de part
/// et d'autre sont comparés, à un an près. Beaucoup de films d'un journal
/// Letterboxd ont été vus sur Plex : aucun ne doit compter deux fois.
///
/// Un film coché « vu » sans date n'a pas de séance Letterboxd : il n'écarte
/// rien.
List<ViewingEvent> withoutLetterboxdRecords(
    List<ViewingEvent> events, LetterboxdSnapshot snapshot) {
  String plain(String title) {
    final key = normalizeTitleForMatching(title);
    return key.isEmpty ? title.trim().toLowerCase() : key;
  }

  final ids = <int>{};
  final titles = <String, List<({int? tmdb, Set<int> years})>>{};
  for (final LetterboxdRecord(:film, :work) in snapshot.records) {
    if (work?.isSeries == true) continue;
    if (film.viewings.isEmpty && film.watchedAt == null) continue;
    final tmdb = work?.tmdbId;
    if (tmdb != null) ids.add(tmdb);
    final known = (tmdb: tmdb, years: {film.year, work?.year}.nonNulls.toSet());
    for (final title in {
      film.title,
      ...?work?.aliases,
      if (work != null) work.title
    }.map(plain)) {
      (titles[title] ??= []).add(known);
    }
  }

  bool recorded(ViewingEvent e) {
    if (e.tmdbId != null && ids.contains(e.tmdbId)) return true;
    final year = e.year;
    if (year == null) return false;
    return {e.title, if (e.originalTitle != null) e.originalTitle!}
        .map(plain)
        .expand((title) => titles[title] ?? const <Never>[])
        .any((film) =>
            (film.tmdb == null || e.tmdbId == null) &&
            film.years.any((y) => (y - year).abs() <= 1));
  }

  return [
    for (final e in events)
      if (!e.isMovie || !recorded(e)) e
  ];
}

/// La séance de [item] à [at], telle qu'un serveur la donne.
ViewingEvent serverViewing(ItemBaseModel item, DateTime at, String serverKey,
        {int? seriesTmdb}) =>
    _jellyfinEvent(item, at, serverKey, seriesTmdb);

ViewingEvent _jellyfinEvent(
    ItemBaseModel item, DateTime at, String serverKey, int? seriesTmdb) {
  final meta = viewingMetadata(item);
  final movie = item is MovieModel;
  return ViewingEvent(
    identity: movie && meta.tmdbId != null
        ? 'tmdb:movie:${meta.tmdbId}'
        : localIdentity(serverKey, item.id),
    kind: movie ? 'movie' : 'episode',
    title: item.name,
    originalTitle: movie &&
            item.originalTitle.isNotEmpty &&
            item.originalTitle != item.name
        ? item.originalTitle
        : null,
    seriesTitle: item is EpisodeModel ? item.seriesName : null,
    season: item is EpisodeModel ? item.season : null,
    episode: item is EpisodeModel ? item.episode : null,
    at: at,
    runtimeSeconds: item.overview.runTime?.inSeconds,
    sources: const {ViewingSource.jellyfin},
    servers: {serverKey},
    jellyfinId: item.id,
    jellyfinServer: serverKey,
    tmdbId: movie ? meta.tmdbId : null,
    seriesTmdbId: seriesTmdb,
    year: meta.year,
    genres: meta.genres,
    directors: meta.directors,
    cast: meta.cast,
    studios: meta.studios,
  );
}

bool _onlyJellyfin(ViewingEvent e) =>
    e.sources.length == 1 && e.sources.contains(ViewingSource.jellyfin);

/// Écarte une séance Jellyfin quand la même œuvre a déjà une séance à un
/// jour près (Letterboxd, Kinos, un autre serveur) : sa « dernière lecture »
/// la décrit déjà, à un fuseau ou une heure tardive près.
List<ViewingEvent> withoutNearDuplicates(
    List<ViewingEvent> candidates, List<ViewingEvent> known) {
  final byKey = <String, List<ViewingEvent>>{};
  for (final e in known) {
    for (final key in workKeys(e)) {
      (byKey[key] ??= []).add(e);
    }
  }
  DateTime day(ViewingEvent e) => DateTime(e.at.year, e.at.month, e.at.day);
  bool covers(ViewingEvent k, ViewingEvent e) {
    if (day(k).difference(day(e)).inDays.abs() > 1) return false;
    // Deux relevés Jellyfin : seulement d'un serveur à l'autre, et une même
    // clé les réunit sans rien écarter.
    if (_onlyJellyfin(k) &&
        (k.key == e.key || k.servers.any(e.servers.contains))) {
      return false;
    }
    return sameWork(k, e);
  }

  return [
    for (final e in candidates)
      if (!workKeys(e).any((key) =>
          (byKey[key] ?? const <ViewingEvent>[]).any((k) => covers(k, e))))
        e
  ];
}

/// Le temps laissé pour noter sur Letterboxd un film vu dans Kinos : au-delà,
/// c'est une autre séance.
const letterboxdFollowUp = Duration(days: 7);

/// Rend à une séance de Kinos l'entrée Letterboxd qui la suit : notée le
/// lendemain, ou quelques jours après, elle porte une autre date et faisait un
/// second ticket. Elle prend le jour et l'identité de la séance, et le journal
/// n'en fait qu'une. Une entrée de la veille compte aussi (un film fini après
/// minuit).
///
/// Une séance de Kinos ne reçoit qu'une entrée, la plus proche : deux entrées
/// restent deux séances. [moved] va de l'ancienne clé d'une entrée à celle de
/// sa séance.
({List<ViewingEvent> events, Map<String, String> moved}) joinKinosViewings(
    List<ViewingEvent> letterboxd, Iterable<ViewingEvent> known) {
  // En jours du calendrier : un changement d'heure ne doit rien décaler.
  int day(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  final byKey = <String, Set<int>>{};
  for (final (i, e) in letterboxd.indexed) {
    if (!e.isMovie || !e.knowsDay) continue;
    for (final key in workKeys(e)) {
      (byKey[key] ??= {}).add(i);
    }
  }
  final pairs = <({int entry, ViewingEvent seance, int gap})>[];
  for (final k in known) {
    if (!k.isMovie ||
        !k.knowsDay ||
        !k.completed ||
        !k.sources.contains(ViewingSource.kinos)) {
      continue;
    }
    for (final i in {for (final key in workKeys(k)) ...?byKey[key]}) {
      final gap = day(letterboxd[i].at) - day(k.at);
      if (gap < -1 || gap > letterboxdFollowUp.inDays) continue;
      if (sameWork(letterboxd[i], k)) {
        pairs.add((entry: i, seance: k, gap: gap.abs()));
      }
    }
  }
  pairs.sort((a, b) => a.gap.compareTo(b.gap));
  final events = [...letterboxd];
  final moved = <String, String>{};
  final entries = <int>{}, seances = <String>{};
  for (final (:entry, :seance, gap: _) in pairs) {
    if (entries.contains(entry) || seances.contains(seance.key)) continue;
    entries.add(entry);
    seances.add(seance.key);
    final e = letterboxd[entry];
    if (e.key == seance.key) continue;
    moved[e.key] = seance.key;
    events[entry] = e.copyWith(
        identity: seance.identity,
        at: DateTime(seance.at.year, seance.at.month, seance.at.day));
  }
  return (events: events, moved: moved);
}

extension ViewingLogRereading on ViewingLogStore {
  /// Remplace ce que [serverKey] dit du journal par [jellyfin], et le journal
  /// Letterboxd par [letterboxd] s'il est donné. Les séances de Kinos et des
  /// autres serveurs restent. [snapshot] est ce journal Letterboxd, avec les
  /// autres titres de ses films. [before] est le journal tel qu'il est.
  Future<void> replaceServer(String serverKey,
      {required List<ViewingEvent> before,
      required List<ViewingEvent> jellyfin,
      List<ViewingEvent>? letterboxd,
      LetterboxdSnapshot snapshot = const LetterboxdSnapshot()}) {
    var moved = const <String, String>{};
    if (letterboxd != null) {
      final joined = joinKinosViewings(letterboxd, [
        for (final e in before)
          if (withoutSource(e, ViewingSource.letterboxd) case final kept?) kept
      ]);
      letterboxd = joined.events;
      moved = joined.moved;
    }
    final diary = letterboxd;
    List<ViewingEvent> free(
            List<ViewingEvent> events, List<ViewingEvent> films) =>
        withoutLetterboxdRecords(
            withoutLetterboxdFilms(events, films), snapshot);
    var known = [
      for (final e in before)
        if (withoutSource(e, ViewingSource.jellyfin, server: serverKey)
            case final kept?)
          kept
    ];
    if (letterboxd != null) {
      known = [
        ...letterboxd,
        for (final e in known)
          if (withoutSource(e, ViewingSource.letterboxd) case final kept?) kept
      ];
    }
    final films = letterboxd ??
        [
          for (final e in known)
            if (e.sources.contains(ViewingSource.letterboxd)) e
        ];
    // Un film arrivé dans le journal Letterboxd l'emporte aussi sur ce qu'en
    // disaient les autres serveurs.
    final others = known.where(_onlyJellyfin).toList();
    final kept = free(others, films).toSet();
    final covered = others.where((e) => !kept.contains(e)).toList();
    return db.transaction(() async {
      // Tout retirer avant d'ajouter : une séance ajoutée se réunit à celle
      // du même jour, même périmée.
      await replaceSource(ViewingSource.jellyfin, const [], server: serverKey);
      for (final e in covered) {
        await db.deleteSetting(e.key, scope: scope);
      }
      if (diary != null) {
        await replaceSource(ViewingSource.letterboxd, diary);
        await _moveChoices(moved);
      }
      await addAll(withoutNearDuplicates(free(jellyfin, films), [
        for (final e in known)
          if (!covered.contains(e)) e
      ]));
      await _fillSeries(jellyfin);
    });
  }

  /// Les choix faits sur un ticket (lieu, format, citation, affiche) suivent
  /// sa séance : [moved] va de son ancienne clé à la nouvelle, dont les choix
  /// l'emportent.
  Future<void> _moveChoices(Map<String, String> moved) async {
    if (moved.isEmpty) return;
    final profile = scope.substring(0, scope.length - ':viewing:v1'.length);
    for (final kind in const ['venue', 'format', 'quote', 'look']) {
      final choices = '$profile:$kind:v1';
      for (final MapEntry(key: from, value: to) in moved.entries) {
        final choice = await db.getSetting(from, scope: choices);
        if (choice == null) continue;
        if (await db.getSetting(to, scope: choices) == null) {
          await db.setSetting(to, choice.value, scope: choices);
        }
      }
    }
  }

  /// Donne aux séances qui ne l'ont pas le TMDB de leur série : celles notées
  /// par Kinos quand le profil n'avait qu'un serveur. Sans lui, un épisode
  /// ne se retrouve pas ailleurs.
  Future<void> _fillSeries(List<ViewingEvent> jellyfin) async {
    final series = {
      for (final e in jellyfin)
        if (!e.isMovie && e.seriesTmdbId != null) e.localKey: e.seriesTmdbId
    };
    if (series.isEmpty) return;
    for (final e in await all()) {
      if (e.isMovie || e.localKey == null || e.seriesTmdbId != null) continue;
      if (series[e.localKey] case final tmdb?) {
        final filled = e.merge(ViewingEvent(
            identity: e.identity,
            kind: e.kind,
            title: e.title,
            at: e.at,
            precision: e.precision,
            completed: false,
            sources: const {},
            seriesTmdbId: tmdb));
        await db.setSetting(e.key, jsonEncode(filled.toJson()), scope: scope);
      }
    }
  }
}

/// Ce que le journal demande de la fiche d'un film.
const viewingFields = [
  ItemFields.genres,
  ItemFields.people,
  ItemFields.studios,
  ItemFields.providerids,
];

final viewingBackfillProvider =
    Provider<ViewingBackfill>((ref) => ViewingBackfill(ref));

/// Ouvrir les Statistiques relit le serveur ouvert, au plus à cette fréquence.
const openServerRefresh = Duration(minutes: 15);

/// Remplit le journal avec le passé : Letterboxd (chaque date du journal)
/// et Jellyfin (dernière lecture de ce qui est vu).
class ViewingBackfill {
  ViewingBackfill(this.ref);
  final Ref ref;

  /// Une relecture à la fois. Celle qui attend son tour est partagée : elle
  /// lira de toute façon l'état le plus récent.
  Future<void> _last = Future.value();
  Future<void>? _waiting;

  /// Quand chaque serveur ouvert (profil, clé) a été relu, depuis le
  /// lancement de Kinos.
  final _readAt = <(String, String), DateTime>{};

  /// Relit le serveur ouvert s'il ne l'a pas été depuis [openServerRefresh] :
  /// ce qu'on a regardé ailleurs (télé, téléphone). Vrai s'il a été relu.
  Future<bool> rebuildIfStale() async {
    final scope = ref.read(letterboxdScopeProvider);
    if (scope == null) return false;
    final server = (scope, ref.read(activeServerKeyProvider));
    final last = _readAt[server];
    if (last != null && DateTime.now().difference(last) < openServerRefresh) {
      return false;
    }
    await rebuild();
    return _readAt[server] != last;
  }

  Future<void> _next(Future<void> Function() task) {
    final run = _last.then((_) => task());
    // Un échec ne doit pas bloquer les relectures suivantes.
    _last = run.catchError((_) {});
    return run;
  }

  Future<List<ItemBaseModel>> _items(
      {List<String>? ids,
      String? parentId,
      required List<BaseItemKind> kinds,
      bool played = false,
      bool details = true}) async {
    final response = await ref.read(jellyApiProvider).usersUserIdItemsGet(
        ids: ids,
        parentId: parentId,
        recursive: true,
        isPlayed: played ? true : null,
        includeItemTypes: kinds,
        fields: details ? viewingFields : const [ItemFields.providerids],
        enableImages: false,
        enableUserData: true);
    final items = response.body?.items;
    // Un échec n'est pas une bibliothèque vide : le journal se viderait.
    if (!response.isSuccessful || items == null) {
      throw StateError('Réponse ${response.statusCode} du serveur');
    }
    return [for (final dto in items) ItemBaseModel.fromBaseDto(dto, ref)];
  }

  /// Relit tout : les séances Letterboxd et Jellyfin sont remplacées, celles
  /// de Kinos gardées.
  Future<void> rebuild() => _waiting ??= _next(() {
        _waiting = null;
        return _onThisServer(_rebuild);
      });

  /// Le serveur changé en route : rien n'est écrit, et rien n'est à dire.
  Future<void> _onThisServer(
      Future<void> Function(void Function() check) task) async {
    try {
      await onThisServer(ref, task);
    } on ServerChangedException {
      return;
    }
  }

  /// Après un marquage : ne relit que [item] (les épisodes d'une série ou
  /// d'une saison), jamais tout l'historique.
  Future<void> refresh(ItemBaseModel item) {
    final session = ref.read(serverSessionProvider);
    return switch (item) {
      MovieModel() ||
      EpisodeModel() ||
      SeriesModel() ||
      SeasonModel() =>
        _next(() async {
          // Le profil ou le serveur a changé pendant l'attente : ce titre
          // n'est pas à lui.
          if (ref.read(serverSessionProvider) != session) return;
          await _onThisServer((check) => _refresh(item, check));
        }),
      _ => rebuild(),
    };
  }

  /// De quoi reconnaître un épisode d'un serveur à l'autre : le TMDB des
  /// séries [ids], ou de toutes. Inutile, et une requête de plus, quand le
  /// profil n'a qu'un serveur.
  Future<Map<String, int>> _seriesTmdb({List<String>? ids}) async => {
        if ((ref.read(currentProfileProvider)?.servers.length ?? 0) > 1 &&
            (ids == null || ids.isNotEmpty))
          for (final series in await _items(
              ids: ids, kinds: const [BaseItemKind.series], details: false))
            if (viewingMetadata(series).tmdbId case final id?) series.id: id
      };

  /// Les séances que Plex garde en plus de la dernière de chaque titre. Vide
  /// sur un Jellyfin, qui n'en garde pas d'autre.
  Future<List<ViewingEvent>> _plexPast(
      List<ItemBaseModel> items,
      String serverKey,
      Map<String, int> seriesTmdb,
      Map<String, WatchMark> marks,
      {Set<String>? only}) async {
    final user = ref.read(userProvider);
    if (user == null || !isPlexServer(user.credentials.serverId)) {
      return const [];
    }
    return ref.read(plexPastProvider).viewings(user,
        played: [
          for (final item in items)
            if (item.userData.played) item
        ],
        serverKey: serverKey,
        seriesTmdb: seriesTmdb,
        marks: marks,
        only: only,
        present: (ids) async => {
              for (var i = 0; i < ids.length; i += 50)
                for (final item in await _items(
                    ids: ids.sublist(i, (i + 50).clamp(0, ids.length)),
                    kinds: const [BaseItemKind.movie, BaseItemKind.episode],
                    details: false))
                  item.id
            });
  }

  Future<void> _refresh(ItemBaseModel item, void Function() check) async {
    final store = ref.read(viewingLogStoreProvider);
    if (store == null) return;
    final scope = ref.read(letterboxdScopeProvider);
    final serverKey = ref.read(activeServerKeyProvider);
    try {
      final items = await switch (item) {
        MovieModel() =>
          _items(ids: [item.id], kinds: const [BaseItemKind.movie]),
        EpisodeModel() => _items(
            ids: [item.id],
            kinds: const [BaseItemKind.episode],
            details: false),
        _ => _items(
            parentId: item.id,
            kinds: const [BaseItemKind.episode],
            details: false),
      };
      final marks =
          await ref.read(watchMarkStoreProvider)?.all(serverKey: serverKey) ??
              const {};
      final ids = {for (final i in items) i.id};
      final seriesTmdb = await _seriesTmdb(
          ids: {
        for (final i in items)
          if (i is EpisodeModel) i.parentId
      }.nonNulls.toList());
      final known = [
        for (final e in await store.all())
          if (withoutSource(e, ViewingSource.jellyfin,
                  server: serverKey, jellyfinIds: ids)
              case final kept?)
            kept
      ];
      final viewings = [
        ...jellyfinViewings(items,
            marks: marks, serverKey: serverKey, seriesTmdb: seriesTmdb),
        ...await _plexPast(items, serverKey, seriesTmdb, marks, only: ids),
      ];
      final snapshot = item is MovieModel && scope != null
          ? await LetterboxdStore(ref.read(appDatabaseProvider), scope).read()
          : const LetterboxdSnapshot();
      check();
      await store.replaceSource(
          ViewingSource.jellyfin,
          withoutNearDuplicates(
              withoutLetterboxdRecords(
                  withoutLetterboxdFilms(viewings, [
                    for (final e in known)
                      if (e.sources.contains(ViewingSource.letterboxd)) e
                  ]),
                  snapshot),
              known),
          server: serverKey,
          jellyfinIds: ids);
    } on ServerChangedException {
      rethrow;
    } catch (error) {
      _log.warning('Journal non relu pour ${item.id} : $error');
    }
  }

  Future<void> _rebuild(void Function() check) async {
    final store = ref.read(viewingLogStoreProvider);
    final scope = ref.read(letterboxdScopeProvider);
    if (store == null || scope == null) return;
    final serverKey = ref.read(activeServerKeyProvider);
    try {
      final snapshot =
          await LetterboxdStore(ref.read(appDatabaseProvider), scope).read();
      check();
      // Les notes Letterboxd deviennent des notes Kinos (jamais par-dessus
      // une note donnée dans Kinos).
      await ref
          .read(kinosRatingsProvider.notifier)
          .seed(letterboxdRatings(snapshot));
      final ids = {
        for (final r in snapshot.records)
          if (r.work case final work? when work.jellyfinServer == serverKey)
            if (work.jellyfinId case final id?) id
      }.toList();
      final library = <String, ItemBaseModel>{};
      for (var i = 0; i < ids.length; i += 100) {
        for (final item in await _items(
            ids: ids.sublist(i, (i + 100).clamp(0, ids.length)),
            kinds: const [BaseItemKind.movie])) {
          library[item.id] = item;
        }
      }
      final played = [
        ...await _items(kinds: const [BaseItemKind.movie], played: true),
        // Les épisodes sans le casting : il viendrait par milliers.
        ...await _items(
            kinds: const [BaseItemKind.episode], played: true, details: false),
      ];
      final seriesTmdb = await _seriesTmdb();
      final marks =
          await ref.read(watchMarkStoreProvider)?.all(serverKey: serverKey) ??
              const {};
      final past = await _plexPast(played, serverKey, seriesTmdb, marks);
      final before = await store.all();
      final letterboxd = letterboxdViewings(snapshot,
          library: library, serverKey: serverKey, known: before);
      check();
      await store.replaceServer(serverKey,
          before: before,
          letterboxd: letterboxd,
          snapshot: snapshot,
          jellyfin: [
            ...jellyfinViewings(played,
                marks: marks, serverKey: serverKey, seriesTmdb: seriesTmdb),
            ...past,
          ]);
      _readAt[(scope, serverKey)] = DateTime.now();
    } on ServerChangedException {
      rethrow;
    } catch (error) {
      _log.warning('Journal de visionnage non rempli : $error');
    }
  }
}
