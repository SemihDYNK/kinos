import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import 'package:kinos/letterboxd/letterboxd_import_controller.dart'
    show letterboxdDiscoveryClient;
import 'package:kinos/letterboxd/letterboxd_matching.dart';
import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/stats/viewing_backfill.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/stats/watch_date/watch_date.dart';

final _log = Logger('Plex');

/// Une ligne de l'historique de Plex. [itemId] est null quand le titre n'est
/// plus sur le serveur.
typedef PlexSeance = ({
  String? itemId,
  bool movie,
  String title,
  String? seriesTitle,
  int? season,
  int? episode,
  DateTime? released,
  DateTime viewedAt
});

const _page = 200;

/// L'historique du compte [accountId], du plus récent au plus ancien. Lève si
/// une page manque : un historique tronqué effacerait des séances.
///
/// Plex rend au propriétaire l'historique de tout le monde, et l'appelle `1` :
/// ses lignes ne sont prises que si le serveur confirme son [name]. [known],
/// lu plus tôt, évite de tout relire.
Future<List<PlexSeance>> readPlexHistory(PlexClient plex,
    {required String accountId,
    required String name,
    List<PlexSeance> known = const []}) async {
  final mine = await _localAccount(plex, accountId: accountId, name: name);
  if (mine == null) {
    _log.warning('Historique ignoré : le compte n\'est pas sûr');
    return const [];
  }
  final found = <PlexSeance>[];
  for (var start = 0;; start += _page) {
    final answer = await plex.get('/status/sessions/history/all',
        // Un serveur peut ignorer ce filtre : chaque ligne est vérifiée.
        query: {'sort': 'viewedAt:desc', 'accountID': mine},
        start: start,
        size: _page);
    final rows = answer['Metadata'];
    if (rows is! List || rows.isEmpty) return found;
    final page = [
      for (final row in rows)
        if (row is PlexJson && '${row['accountID']}' == mine)
          if (_seance(row) case final seance?) seance
    ];
    final met = known.isEmpty ? -1 : page.indexOf(known.first);
    if (met >= 0) return [...found, ...page.take(met), ...known];
    found.addAll(page);
    if (rows.length < _page) return found;
  }
}

/// Le numéro du compte dans l'historique : le sien pour un invité, `1` pour
/// le propriétaire. Null si le serveur ne le confirme pas.
Future<String?> _localAccount(PlexClient plex,
    {required String accountId, required String name}) async {
  final PlexJson accounts;
  try {
    accounts = await plex.get('/accounts');
  } on PlexFailure catch (error) {
    // Refusé : un invité, qui ne voit que ses séances. Autre chose qu'un
    // refus ne dit rien.
    return error.statusCode == 403 ? accountId : throw error;
  }
  final owner = switch (accounts['Account']) {
    final List list =>
      list.whereType<Map>().where((a) => '${a['id']}' == '1').firstOrNull,
    _ => null,
  };
  bool same(Object? a, String b) =>
      a is String &&
      a.trim().isNotEmpty &&
      a.trim().toLowerCase() == b.trim().toLowerCase();
  if (same(owner?['name'], name)) return '1';
  // Le nom affiché n'est pas toujours celui du compte.
  final server = await plex.get('/');
  return same(owner?['name'], '${server['myPlexUsername'] ?? ''}') ? '1' : null;
}

PlexSeance? _seance(PlexJson row) {
  final movie = row['type'] == 'movie';
  final viewed = row['viewedAt'];
  // Musique, bandes-annonces et vidéos personnelles : hors du journal.
  if (!movie && row['type'] != 'episode' || viewed is! num) return null;
  int? number(Object? value) => value is num ? value.toInt() : null;
  final series = row['grandparentTitle'];
  // Plex laisse le titre de beaucoup d'épisodes vide : leur série et leur
  // numéro suffisent à les reconnaître.
  final title = switch (row['title']) {
    final String title when title.trim().isNotEmpty => title,
    _ when !movie && (series != null || row['ratingKey'] != null) =>
      ['Épisode', number(row['index'])].nonNulls.join(' '),
    _ => null,
  };
  if (title == null) return null;
  final id = row['ratingKey'];
  return (
    itemId: id == null ? null : '$id',
    movie: movie,
    title: title,
    seriesTitle: movie ? null : (series as Object?)?.toString(),
    season: movie ? null : number(row['parentIndex']),
    episode: movie ? null : number(row['index']),
    released: DateTime.tryParse('${row['originallyAvailableAt'] ?? ''}'),
    viewedAt: DateTime.fromMillisecondsSinceEpoch(viewed.toInt() * 1000),
  );
}

/// Un titre retiré, tel qu'on le cherche sur TMDB.
String removedKey(PlexSeance seance) =>
    '${seance.title}|${seance.released?.year}';

/// Les séances que l'état « vu » des titres ne dit pas déjà : celles d'avant
/// la dernière, et celles des titres retirés du serveur.
///
/// [played] sont les titres vus. Un titre encore là mais plus marqué « vu »
/// ([unseen]) n'en a aucune, comme sur Jellyfin : on l'a démarqué.
List<ViewingEvent> plexViewings(
    List<PlexSeance> history, List<ItemBaseModel> played,
    {required String serverKey,
    Map<String, WatchMark> marks = const {},
    Set<String> unseen = const {},
    Map<String, int> seriesTmdb = const {},
    Map<String, int> removedTmdb = const {}}) {
  final byId = {for (final item in played) item.id: item};
  final events = <ViewingEvent>[];
  for (final seance in history) {
    final item = byId[seance.itemId];
    if (item != null) {
      final last = item.userData.lastPlayed?.toLocal();
      if (last != null &&
          (ViewingEvent.dayOf(last) == ViewingEvent.dayOf(seance.viewedAt) ||
              last.difference(seance.viewedAt).abs() <
                  const Duration(hours: 1))) {
        continue;
      }
      // Marqué à la main puis revu : Plex a noté l'instant du marquage, le
      // journal garde la date choisie.
      final event = withMark(
          serverViewing(item, seance.viewedAt, serverKey,
              seriesTmdb: seriesTmdb[item.parentId]),
          seance.viewedAt,
          marks[item.id]);
      if (event != null) events.add(event);
    } else if (!unseen.contains(seance.itemId)) {
      events.add(_removed(seance, serverKey, removedTmdb[removedKey(seance)]));
    }
  }
  return events;
}

ViewingEvent _removed(PlexSeance seance, String serverKey, int? tmdb) =>
    ViewingEvent(
      identity: tmdb != null && seance.movie
          ? 'tmdb:movie:$tmdb'
          : seance.movie
              ? 'plex:${removedKey(seance)}'
              : 'plex:${seance.seriesTitle}|${seance.season}|${seance.episode}'
                  '|${seance.title}',
      kind: seance.movie ? 'movie' : 'episode',
      title: seance.title,
      seriesTitle: seance.seriesTitle,
      season: seance.season,
      episode: seance.episode,
      at: seance.viewedAt,
      sources: const {ViewingSource.jellyfin},
      servers: {serverKey},
      jellyfinServer: serverKey,
      tmdbId: seance.movie ? tmdb : null,
      year: seance.movie ? seance.released?.year : null,
    );

/// Le film de TMDB de même titre et de même année que chaque titre retiré.
/// Aucun, ou plusieurs : rien, on ne devine pas.
Future<Map<String, int>> matchRemoved(
    Iterable<PlexSeance> removed, LetterboxdResolver resolver) async {
  final found = <String, int>{};
  final asked = <String>{};
  for (final seance in removed) {
    final year = seance.released?.year;
    if (!seance.movie || year == null || !asked.add(removedKey(seance))) {
      continue;
    }
    final film = LetterboxdFilm(uri: 'plex:', title: seance.title, year: year);
    final match = exactLetterboxdMatch(film, [
      for (final work in await resolver.searchTitle(seance.title))
        if (!work.isSeries) work
    ]);
    if (match?.tmdbId case final id?) found[removedKey(seance)] = id;
  }
  return found;
}

/// Le client d'un compte Plex, ouvert ou non.
final plexHistoryClientProvider = Provider<PlexClient Function(AccountModel)>(
    (ref) => (account) => PlexClient(
        server: () =>
            (url: account.credentials.url, token: account.credentials.token),
        deviceId: account.credentials.deviceId,
        device: ref.read(plexDeviceProvider),
        gate: ref.read(plexGateProvider(account.credentials.serverId))));

/// La recherche TMDB par Seerr, s'il est configuré.
final plexRemovedClientProvider = Provider<LetterboxdResolver?>((ref) {
  final client = letterboxdDiscoveryClient(
      ref.watch(userProvider.select((user) => user?.seerrCredentials)));
  if (client == null) return null;
  ref.onDispose(client.close);
  return LetterboxdResolver(client);
});

/// Les séances passées d'un compte Plex, à ajouter à celles de ses titres vus.
final plexPastProvider = Provider(PlexPast.new);

class PlexPast {
  PlexPast(this.ref);
  final Ref ref;

  final _known = <String, List<PlexSeance>>{};
  final _asked = <String>{};

  /// L'historique du compte ; une panne lève, et le journal reste tel quel.
  Future<List<PlexSeance>> history(AccountModel account) async {
    final key = '${account.credentials.serverId}/${account.id}';
    final read = await readPlexHistory(
        ref.read(plexHistoryClientProvider)(account),
        accountId: plexAccountIdOf(account),
        name: account.name,
        known: _known[key] ?? const []);
    return _known[key] = read;
  }

  /// [played] sont les titres vus du serveur ; [present] rend, parmi des
  /// identifiants, ceux qui y sont encore. [only] limite aux séances de ces
  /// titres.
  Future<List<ViewingEvent>> viewings(AccountModel account,
      {required List<ItemBaseModel> played,
      required String serverKey,
      required Map<String, int> seriesTmdb,
      required Map<String, WatchMark> marks,
      required Future<Set<String>> Function(List<String> ids) present,
      Set<String>? only}) async {
    final all = await history(account);
    final seances = only == null
        ? all
        : [
            for (final s in all)
              if (only.contains(s.itemId)) s
          ];
    final seen = {for (final item in played) item.id};
    final missing = {
      for (final s in seances)
        if (s.itemId case final id? when !seen.contains(id)) id
    }.toList();
    final unseen = missing.isEmpty ? <String>{} : await present(missing);
    final removed = [
      for (final s in seances)
        if (!seen.contains(s.itemId) && !unseen.contains(s.itemId)) s
    ];
    return plexViewings(seances, played,
        serverKey: serverKey,
        marks: marks,
        unseen: unseen,
        seriesTmdb: seriesTmdb,
        removedTmdb: await _tmdb(removed));
  }

  static const _scope = 'plex:removed:v1';

  /// Le TMDB des films retirés, cherché une fois pour toutes. Sans Seerr ni
  /// clé TMDB, ils gardent leur titre.
  Future<Map<String, int>> _tmdb(List<PlexSeance> removed) async {
    final db = ref.read(appDatabaseProvider);
    final found = <String, int>{};
    final wanted = <String, PlexSeance>{};
    for (final seance in removed) {
      final key = removedKey(seance);
      if (!seance.movie || found.containsKey(key) || wanted.containsKey(key)) {
        continue;
      }
      final saved =
          int.tryParse((await db.getSetting(key, scope: _scope))?.value ?? '');
      if (saved != null) {
        found[key] = saved;
      } else if (!_asked.contains(key)) {
        wanted[key] = seance;
      }
    }
    if (wanted.isEmpty) return found;
    final client = ref.read(plexRemovedClientProvider);
    if (client == null) return found;
    try {
      final matches = await matchRemoved(wanted.values, client);
      _asked.addAll(wanted.keys);
      for (final MapEntry(:key, :value) in matches.entries) {
        await db.setSetting(key, '$value', scope: _scope);
      }
      found.addAll(matches);
    } catch (error) {
      _log.info('Titres retirés non cherchés (${error.runtimeType})');
    }
    return found;
  }
}
