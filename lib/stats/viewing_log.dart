import 'dart:convert';
import 'dart:isolate';

import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';

/// D'où vient une séance.
enum ViewingSource {
  /// Lue dans Kinos : date, durée regardée exactes.
  kinos,

  /// Journal Letterboxd (export ou flux) : la date, au jour près.
  letterboxd,

  /// Dernière lecture connue de Jellyfin, en dernier recours.
  jellyfin,
}

/// Ce qu'on sait de la date d'une séance : le jour (lue dans Kinos,
/// Letterboxd, une date précise), seulement le mois, ou seulement l'année
/// (« vu en décembre », « vu en 2019 »). Une date inconnue n'entre pas dans
/// le journal.
///
/// [marked] : vu, mais marqué en masse, donc sans date ni durée. Le journal ne
/// l'enregistre pas, l'affichage le déduit (`bulk_marks.dart`).
enum DatePrecision { day, month, year, marked }

/// Une séance : un film ou un épisode vu un jour donné.
class ViewingEvent {
  const ViewingEvent({
    required this.identity,
    required this.kind,
    required this.title,
    required this.at,
    this.originalTitle,
    this.seriesTitle,
    this.season,
    this.episode,
    this.watchedSeconds = 0,
    this.runtimeSeconds,
    this.completed = true,
    this.sources = const {},
    Set<String>? servers,
    this.jellyfinId,
    this.jellyfinServer = '',
    this.tmdbId,
    this.seriesTmdbId,
    this.year,
    this.genres = const [],
    this.directors = const [],
    this.cast = const [],
    this.studios = const [],
    this.rewatch = false,
    this.precision = DatePrecision.day,
  }) : _servers = servers;

  /// `tmdb:movie:<id>` quand on le connaît, sinon `jellyfin:<id>` ou
  /// `letterboxd:<slug>` : deux sources qui parlent du même film le même
  /// jour se rejoignent.
  final String identity;

  /// `movie` ou `episode`.
  final String kind;
  final String title;

  /// Celui d'un film, quand il diffère : le même film peut porter un autre
  /// titre ailleurs.
  final String? originalTitle;
  final String? seriesTitle;
  final int? season;
  final int? episode;

  /// Début de la séance (heure locale ; minuit si seul le jour est connu).
  final DateTime at;

  /// Temps réellement regardé (Kinos) ; 0 si inconnu.
  final int watchedSeconds;
  final int? runtimeSeconds;
  final bool completed;
  final Set<ViewingSource> sources;
  final Set<String>? _servers;

  /// Les serveurs du profil qui connaissent la séance, par leur clé (vide
  /// pour celui d'origine). Aucun pour une séance lue sur Letterboxd seul.
  Set<String> get servers => _servers ?? _defaultServers(sources);

  static Set<String> _defaultServers(Set<ViewingSource> sources) =>
      sources.contains(ViewingSource.kinos) ||
              sources.contains(ViewingSource.jellyfin)
          ? const {''}
          : const {};

  /// L'identifiant du titre sur [jellyfinServer] : il ne vaut que là.
  final String? jellyfinId;
  final String jellyfinServer;

  /// Le titre sur son serveur, tel que l'écrivent les identités et les
  /// notes sans TMDB.
  String? get localKey =>
      jellyfinId == null ? null : localIdentity(jellyfinServer, jellyfinId!);

  final int? tmdbId;

  /// Le TMDB de la série d'un épisode, quand on l'a demandé : l'épisode a un
  /// autre identifiant sur chaque serveur.
  final int? seriesTmdbId;
  final int? year;
  final List<String> genres;
  final List<String> directors;

  /// Rôles principaux (trois premiers).
  final List<String> cast;
  final List<String> studios;
  final bool rewatch;

  /// Pour un mois ou une année seulement, [at] est le premier jour.
  final DatePrecision precision;

  bool get isMovie => kind == 'movie';

  /// Le jour est connu : la séance compte dans les jours, les séries de
  /// jours, les soirées et les binges.
  bool get knowsDay => precision == DatePrecision.day;

  /// Le mois est connu : la séance compte dans les mois de l'année.
  bool get knowsMonth => knowsDay || precision == DatePrecision.month;

  /// L'année est connue : la séance compte dans son année.
  bool get knowsYear => precision != DatePrecision.marked;

  /// Durée retenue pour les statistiques : le temps regardé, sinon la durée
  /// du titre s'il a été vu en entier. Un marquage en masse n'en dit rien.
  int get seconds => watchedSeconds > 0
      ? watchedSeconds
      : (completed && knowsYear ? (runtimeSeconds ?? 0) : 0);

  static String dayOf(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Clé de la séance : un même titre, un même jour.
  String get key => 'v:${dayOf(at)}:$identity';

  /// Réunit deux relevés de la même séance : les durées Kinos s'ajoutent
  /// (une séance reprise), les métadonnées les plus riches restent.
  ViewingEvent merge(ViewingEvent other) {
    List<String> pick(List<String> a, List<String> b) => a.isNotEmpty ? a : b;
    final kinos = sources.contains(ViewingSource.kinos) &&
        other.sources.contains(ViewingSource.kinos);
    // La date la plus précise l'emporte.
    final finer =
        precision.index <= other.precision.index ? precision : other.precision;
    return ViewingEvent(
      identity: identity,
      kind: kind,
      title: title.isNotEmpty ? title : other.title,
      originalTitle: originalTitle ?? other.originalTitle,
      seriesTitle: seriesTitle ?? other.seriesTitle,
      season: season ?? other.season,
      episode: episode ?? other.episode,
      at: precision == other.precision
          ? _earliestTimed(at, other.at)
          : (finer == precision ? at : other.at),
      watchedSeconds: kinos
          ? watchedSeconds + other.watchedSeconds
          : (watchedSeconds > other.watchedSeconds
              ? watchedSeconds
              : other.watchedSeconds),
      runtimeSeconds: runtimeSeconds ?? other.runtimeSeconds,
      completed: completed || other.completed,
      sources: {...sources, ...other.sources},
      servers: {...servers, ...other.servers},
      jellyfinId: jellyfinId ?? other.jellyfinId,
      jellyfinServer:
          jellyfinId != null ? jellyfinServer : other.jellyfinServer,
      tmdbId: tmdbId ?? other.tmdbId,
      seriesTmdbId: seriesTmdbId ?? other.seriesTmdbId,
      year: year ?? other.year,
      genres: pick(genres, other.genres),
      directors: pick(directors, other.directors),
      cast: pick(cast, other.cast),
      studios: pick(studios, other.studios),
      rewatch: rewatch || other.rewatch,
      precision: finer,
    );
  }

  ViewingEvent copyWith(
          {String? identity,
          DateTime? at,
          DatePrecision? precision,
          Set<String>? servers,
          int? watchedSeconds}) =>
      ViewingEvent(
        identity: identity ?? this.identity,
        kind: kind,
        title: title,
        originalTitle: originalTitle,
        seriesTitle: seriesTitle,
        season: season,
        episode: episode,
        at: at ?? this.at,
        watchedSeconds: watchedSeconds ?? this.watchedSeconds,
        runtimeSeconds: runtimeSeconds,
        completed: completed,
        sources: sources,
        servers: servers ?? _servers,
        jellyfinId: jellyfinId,
        jellyfinServer: jellyfinServer,
        tmdbId: tmdbId,
        seriesTmdbId: seriesTmdbId,
        year: year,
        genres: genres,
        directors: directors,
        cast: cast,
        studios: studios,
        rewatch: rewatch,
        precision: precision ?? this.precision,
      );

  // Une heure connue (Kinos) l'emporte sur un jour seul (Letterboxd, à
  // minuit) ; entre deux heures, la plus tôt.
  static DateTime _earliestTimed(DateTime a, DateTime b) {
    bool timed(DateTime d) => d.hour != 0 || d.minute != 0 || d.second != 0;
    if (timed(a) != timed(b)) return timed(a) ? a : b;
    return a.isBefore(b) ? a : b;
  }

  Map<String, Object?> toJson() => {
        'i': identity,
        'k': kind,
        'n': title,
        if (originalTitle != null) 'on': originalTitle,
        if (seriesTitle != null) 'sn': seriesTitle,
        if (season != null) 's': season,
        if (episode != null) 'e': episode,
        't': at.millisecondsSinceEpoch,
        if (watchedSeconds > 0) 'w': watchedSeconds,
        if (runtimeSeconds != null) 'r': runtimeSeconds,
        if (!completed) 'c': false,
        'o': [for (final s in sources) s.name],
        if (!_sameServers(servers, _defaultServers(sources)))
          'sv': [...servers],
        if (jellyfinId != null) 'j': jellyfinId,
        if (jellyfinId != null && jellyfinServer.isNotEmpty)
          'js': jellyfinServer,
        if (tmdbId != null) 'tm': tmdbId,
        if (seriesTmdbId != null) 'stm': seriesTmdbId,
        if (year != null) 'y': year,
        if (genres.isNotEmpty) 'g': genres,
        if (directors.isNotEmpty) 'd': directors,
        if (cast.isNotEmpty) 'a': cast,
        if (studios.isNotEmpty) 'st': studios,
        if (rewatch) 'rw': true,
        if (precision != DatePrecision.day) 'p': precision.name,
      };

  static bool _sameServers(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  static List<String> _strings(Object? value) => [
        if (value is List)
          for (final v in value)
            if (v is String) v
      ];

  static ViewingEvent? fromJson(Object? json) {
    if (json is! Map) return null;
    final identity = json['i'], kind = json['k'], title = json['n'];
    final t = json['t'];
    if (identity is! String ||
        (kind != 'movie' && kind != 'episode') ||
        title is! String ||
        t is! int) {
      return null;
    }
    int? integer(Object? v) => v is int ? v : null;
    return ViewingEvent(
      identity: identity,
      kind: kind as String,
      title: title,
      originalTitle: json['on'] is String ? json['on'] as String : null,
      seriesTitle: json['sn'] is String ? json['sn'] as String : null,
      season: integer(json['s']),
      episode: integer(json['e']),
      at: DateTime.fromMillisecondsSinceEpoch(t),
      watchedSeconds: integer(json['w']) ?? 0,
      runtimeSeconds: integer(json['r']),
      completed: json['c'] != false,
      sources: {
        for (final s in _strings(json['o']))
          if (ViewingSource.values.asNameMap()[s] case final source?) source
      },
      servers: json['sv'] is List ? _strings(json['sv']).toSet() : null,
      jellyfinId: json['j'] is String ? json['j'] as String : null,
      jellyfinServer: json['js'] is String ? json['js'] as String : '',
      tmdbId: integer(json['tm']),
      seriesTmdbId: integer(json['stm']),
      year: integer(json['y']),
      genres: _strings(json['g']),
      directors: _strings(json['d']),
      cast: _strings(json['a']),
      studios: _strings(json['st']),
      rewatch: json['rw'] == true,
      precision:
          DatePrecision.values.asNameMap()[json['p']] ?? DatePrecision.day,
    );
  }
}

/// [event] sans ce que [source] en dit : null s'il ne venait que d'elle.
/// Avec [server], seulement ce qu'en dit ce serveur : une séance connue d'un
/// autre reste. Avec [jellyfinIds], ces titres de ce serveur seulement.
ViewingEvent? withoutSource(ViewingEvent event, ViewingSource source,
    {String? server, Set<String>? jellyfinIds}) {
  if (event.sources.length != 1 || !event.sources.contains(source)) {
    return event;
  }
  if (server == null) return null;
  if (!event.servers.contains(server)) return event;
  if (jellyfinIds != null &&
      !(event.jellyfinServer == server &&
          jellyfinIds.contains(event.jellyfinId))) {
    return event;
  }
  final others = {...event.servers}..remove(server);
  return others.isEmpty ? null : event.copyWith(servers: others);
}

/// Le journal de visionnage d'un profil, une ligne par séance dans la
/// table `Settings` (pas de nouvelle table, donc pas de migration).
class ViewingLogStore {
  ViewingLogStore(this.db, String profileScope)
      : scope = '$profileScope:viewing:v1';
  final AppDatabase db;
  final String scope;

  /// Ajoute des séances, fusionnées avec celles déjà notées le même jour.
  Future<void> addAll(Iterable<ViewingEvent> events) async {
    final byKey = <String, ViewingEvent>{};
    for (final event in events) {
      final known = byKey[event.key];
      byKey[event.key] = known == null ? event : known.merge(event);
    }
    if (byKey.isEmpty) return;
    await db.transaction(() async {
      for (final MapEntry(key: key, value: event) in byKey.entries) {
        final row = await db.getSetting(key, scope: scope);
        final known = row == null ? null : _decode(row.value);
        final merged = known == null ? event : known.merge(event);
        await db.setSetting(key, jsonEncode(merged.toJson()), scope: scope);
      }
    });
  }

  Future<void> add(ViewingEvent event) => addAll([event]);

  /// Toutes les séances, décodées hors du fil de l'interface.
  Future<List<ViewingEvent>> all() async {
    final values = [
      for (final row in await db.getSettingsForScope(scope).get())
        if (row.key.startsWith('v:')) row.value
    ];
    return Isolate.run(() => values.map(_decode).nonNulls.toList());
  }

  /// Remplace ce que [source] dit du journal (cf. [withoutSource]) par
  /// [events], en une fois : une interruption ne laisse pas un journal à
  /// moitié vidé.
  Future<void> replaceSource(
          ViewingSource source, Iterable<ViewingEvent> events,
          {String? server, Set<String>? jellyfinIds}) =>
      db.transaction(() async {
        for (final row in await db.getSettingsForScope(scope).get()) {
          if (!row.key.startsWith('v:')) continue;
          final event = _decode(row.value);
          if (event == null) continue;
          final kept = withoutSource(event, source,
              server: server, jellyfinIds: jellyfinIds);
          if (kept == null) {
            await db.deleteSetting(row.key, scope: scope);
          } else if (!identical(kept, event)) {
            await db.setSetting(row.key, jsonEncode(kept.toJson()),
                scope: scope);
          }
        }
        await addAll(events);
      });

  static ViewingEvent? _decode(String value) {
    try {
      return ViewingEvent.fromJson(jsonDecode(value));
    } on FormatException {
      return null;
    }
  }
}
