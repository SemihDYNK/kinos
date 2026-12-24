import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:kinos/letterboxd/letterboxd_providers.dart'
    show letterboxdScopeProvider;
import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart'
    show letterboxdDiarySyncProvider;
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/ratings/end_rating.dart';

import 'viewing_log.dart';
import 'watch_date/watch_date.dart';

final _log = Logger('Viewing');

/// Le journal de visionnage du profil actif.
final viewingLogStoreProvider = Provider.autoDispose<ViewingLogStore?>((ref) {
  final scope = ref.watch(letterboxdScopeProvider);
  return scope == null
      ? null
      : ViewingLogStore(ref.watch(appDatabaseProvider),
          scope.replaceFirst('letterboxd:', 'kinos:'));
});

/// Les dates choisies en marquant un titre comme vu, du profil actif.
final watchMarkStoreProvider = Provider.autoDispose<WatchMarkStore?>((ref) {
  final scope = ref.watch(letterboxdScopeProvider);
  return scope == null
      ? null
      : WatchMarkStore(ref.watch(appDatabaseProvider),
          scope.replaceFirst('letterboxd:', 'kinos:'));
});

final viewingRecorderProvider =
    Provider<ViewingRecorder>((ref) => ViewingRecorder(ref));

/// Une séance plus courte n'est pas notée (un essai, une bande-annonce).
const minimumViewing = Duration(minutes: 2);

/// Part du titre au-delà de laquelle il compte comme vu en entier.
const completedFraction = .9;

/// Métadonnées d'un titre pour le journal, tirées de sa fiche Jellyfin.
({
  int? tmdbId,
  int? year,
  List<String> genres,
  List<String> directors,
  List<String> cast,
  List<String> studios,
}) viewingMetadata(ItemBaseModel item) {
  final overview = item.overview;
  return (
    tmdbId: int.tryParse(overview.tmdbId ?? ''),
    year: overview.yearAired,
    genres: [
      for (final g in overview.genreItems) g.name,
      if (overview.genreItems.isEmpty) ...overview.genres,
    ],
    directors: [for (final p in overview.directors) p.name],
    cast: [
      for (final p
          in overview.people.where((p) => p.type == PersonKind.actor).take(3))
        p.name
    ],
    studios: [for (final s in overview.studios) s.name],
  );
}

/// Note chaque lecture de Kinos dans le journal : son début, puis à son
/// arrêt, le temps regardé et le titre. Le mode incognito, déjà respecté en
/// amont, n'arrive jamais ici.
class ViewingRecorder {
  ViewingRecorder(this.ref);
  final Ref ref;

  final _sessions =
      <String, ({int startTicks, DateTime at, ServerSession? server})>{};

  /// Le temps de noter le film sur Letterboxd après l'avoir vu : le journal
  /// est relu alors, pour que la note et la critique rejoignent le ticket
  /// sans attendre la relecture habituelle (toutes les 12 h).
  static const letterboxdDelay = Duration(minutes: 15);
  Timer? _letterboxd;

  void started(String? itemId, int positionTicks) {
    if (itemId == null) return;
    _sessions[itemId] = (
      startTicks: positionTicks,
      at: DateTime.now(),
      server: ref.read(serverSessionProvider)
    );
  }

  /// Quitté avant sa première image : rien n'a été regardé, même si l'arrêt
  /// porte la position de reprise.
  void forget(String itemId) => _sessions.remove(itemId);

  /// Une lecture commencée à [at], pour les tests : une séance de moins de
  /// deux minutes n'est pas notée.
  @visibleForTesting
  void sessionForTest(String itemId, DateTime at) => _sessions[itemId] =
      (startTicks: 0, at: at, server: ref.read(serverSessionProvider));

  final _saving = <Future<void>>{};

  /// Les séances arrêtées sont notées. À attendre avant de quitter un
  /// compte : la fiche du titre se lit encore chez lui. Jamais longtemps,
  /// un serveur muet ne doit pas retenir la personne.
  Future<void> settled({Duration limit = const Duration(seconds: 5)}) =>
      Future.wait([..._saving])
          .then<void>((_) {})
          .timeout(limit, onTimeout: () {});

  Future<void> stopped(String? itemId, int positionTicks) {
    final saving = _stopped(itemId, positionTicks);
    _saving.add(saving);
    return saving.whenComplete(() => _saving.remove(saving));
  }

  Future<void> _stopped(String? itemId, int positionTicks) async {
    if (itemId == null) return;
    final session = _sessions.remove(itemId);
    if (session == null) return;
    // Lu avant toute attente : l'arrêt rapporté oublie les titres notés.
    final rated = ref.read(endRatingsProvider).countsAsSeen(itemId);
    // Commencée sur un autre serveur : l'identifiant y désigne autre chose.
    if (session.server != ref.read(serverSessionProvider)) return;
    try {
      await onThisServer(
          ref,
          (check) => _record(
              itemId,
              (startTicks: session.startTicks, at: session.at),
              positionTicks,
              check,
              rated: rated));
    } on ServerChangedException {
      _log.warning('Séance non notée ($itemId) : serveur changé');
    } catch (error) {
      _log.warning('Séance non notée ($itemId) : $error');
    }
  }

  Future<void> _record(String itemId, ({int startTicks, DateTime at}) session,
      int positionTicks, void Function() check,
      {bool rated = false}) async {
    final store = ref.read(viewingLogStoreProvider);
    if (store == null) return;
    final serverKey = ref.read(activeServerKeyProvider);
    // Le temps regardé : l'avance dans le titre, bornée par le temps écoulé
    // (un saut en avant ne compte pas comme regardé).
    final advanced =
        Duration(microseconds: (positionTicks - session.startTicks) ~/ 10);
    final elapsed = DateTime.now().difference(session.at);
    final watched = advanced < elapsed ? advanced : elapsed;
    if (watched < minimumViewing) return;
    final api = ref.read(jellyApiProvider);
    final item = (await api.usersUserIdItemsItemIdGet(itemId: itemId)).body;
    if (item is! MovieModel && item is! EpisodeModel) return;
    final runtime = item!.overview.runTime;
    final position = Duration(microseconds: positionTicks ~/ 10);
    final completed = rated ||
        item.userData.played ||
        (runtime != null &&
            runtime > Duration.zero &&
            position.inSeconds >= runtime.inSeconds * completedFraction);
    // Un épisode prend les genres et le casting de sa série.
    var meta = viewingMetadata(item);
    int? seriesTmdb;
    if (item is EpisodeModel && item.parentId != null) {
      final series =
          (await api.usersUserIdItemsItemIdGet(itemId: item.parentId)).body;
      if (series != null) {
        final s = viewingMetadata(series);
        seriesTmdb = s.tmdbId;
        meta = (
          tmdbId: s.tmdbId,
          year: meta.year ?? s.year,
          genres: s.genres,
          directors: meta.directors,
          cast: s.cast,
          studios: s.studios,
        );
      }
    }
    check();
    final movie = item is MovieModel;
    // Letterboxd ne tient que les films. Un second film vu dans le quart
    // d'heure repousse la relecture : une seule requête pour les deux.
    if (movie) {
      _letterboxd?.cancel();
      _letterboxd = Timer(
          letterboxdDelay,
          () =>
              ref.read(letterboxdDiarySyncProvider.notifier).sync(force: true));
    }
    await store.add(ViewingEvent(
      identity: movie && meta.tmdbId != null
          ? 'tmdb:movie:${meta.tmdbId}'
          : localIdentity(serverKey, item.id),
      kind: movie ? 'movie' : 'episode',
      title: item.name,
      seriesTitle: item is EpisodeModel ? item.seriesName : null,
      season: item is EpisodeModel ? item.season : null,
      episode: item is EpisodeModel ? item.episode : null,
      at: session.at,
      watchedSeconds: watched.inSeconds,
      runtimeSeconds: runtime?.inSeconds,
      completed: completed,
      sources: const {ViewingSource.kinos},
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
    ));
  }
}
