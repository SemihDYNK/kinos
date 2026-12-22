import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/items/series_model.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_item_resolver.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';

import 'seen_elsewhere.dart';
import 'stats_screen.dart' show viewingEventsProvider;
import 'viewing_log.dart';

/// Une série du serveur ouvert dont le dernier épisode vu l'a été sur un
/// autre serveur du profil.
typedef FollowedSeries = ({
  String seriesId,
  int season,
  int episode,
  DateTime at,
});

/// Au plus tant de séries suivies : chacune demande ses épisodes au serveur.
const _followedLimit = 8;

int _order(int season, int episode) => season * 100000 + episode;

/// Les séries de [library] à suivre d'après [events], la plus récente
/// d'abord. Une série dont le dernier épisode vu l'a été ici, seul ou aussi,
/// n'y est pas : le serveur sait déjà où on en est.
List<FollowedSeries> followedSeries(
    List<ViewingEvent> events, List<ItemBaseModel> library, String serverKey,
    {required DateTime since}) {
  final last = <int, ViewingEvent>{};
  for (final e in events) {
    final id = e.seriesTmdbId;
    if (id == null ||
        e.isMovie ||
        !e.completed ||
        !e.knowsDay ||
        e.servers.isEmpty ||
        (e.season ?? 0) < 1 ||
        (e.episode ?? 0) < 1) {
      continue;
    }
    final known = last[id];
    final order = known == null ? 1 : e.at.compareTo(known.at);
    if (known == null ||
        order > 0 ||
        order == 0 &&
            _order(e.season!, e.episode!) >
                _order(known.season!, known.episode!)) {
      last[id] = e;
    }
  }
  final found = <FollowedSeries>[
    for (final item in library)
      if (item is SeriesModel)
        if (last[int.tryParse(item.overview.tmdbId ?? '')] case final e?
            when !e.servers.contains(serverKey) && !e.at.isBefore(since))
          (seriesId: item.id, season: e.season!, episode: e.episode!, at: e.at)
  ]..sort((a, b) => b.at.compareTo(a.at));
  return found.take(_followedLimit).toList();
}

/// L'épisode à voir après [series] : le premier, dans l'ordre, qui n'a été vu
/// ni ici ni ailleurs. Null si la série est finie.
EpisodeModel? nextEpisode(FollowedSeries series, List<EpisodeModel> episodes,
    Set<String> seenElsewhere) {
  final after = [
    for (final e in episodes)
      if (e.season > 0 &&
          _order(e.season, e.episode) > _order(series.season, series.episode) &&
          !e.userData.played &&
          !seenElsewhere.contains('${series.seriesId}|${e.season}|${e.episode}'))
        e
  ]..sort((a, b) =>
      _order(a.season, a.episode).compareTo(_order(b.season, b.episode)));
  return after.firstOrNull;
}

/// Ce que « Continuer à regarder » prend des autres serveurs du profil. Rien
/// n'est écrit sur le serveur ouvert.
class FollowedElsewhere {
  const FollowedElsewhere({this.series = const [], this.films = const {}});

  /// Chaque série, et son épisode suivant s'il est ici.
  final List<({FollowedSeries at, EpisodeModel? next})> series;

  /// Les films finis ailleurs, et quand.
  final Map<String, DateTime> films;

  /// La rangée [items] avec les reprises des autres serveurs. Un épisode d'ici
  /// plus avancé reste ; un épisode déjà dépassé ailleurs, ou un film fini
  /// ailleurs depuis, s'en va. [addSeries] : la rangée montre des séries.
  List<ItemBaseModel> applyTo(List<ItemBaseModel> items,
      {bool addSeries = true}) {
    if (series.isEmpty && films.isEmpty) return items;
    final followed = {for (final s in series) s.at.seriesId: s};
    final ahead = <String>{};
    final kept = <ItemBaseModel>[];
    for (final item in items) {
      if (item is EpisodeModel) {
        if (followed[item.parentId] case final s?) {
          if (_order(item.season, item.episode) <=
              _order(s.at.season, s.at.episode)) {
            continue;
          }
          ahead.add(s.at.seriesId);
        }
      } else if (item is MovieModel) {
        final finished = films[item.id], started = item.userData.lastPlayed;
        if (finished != null &&
            started != null &&
            finished.isAfter(started)) {
          continue;
        }
      }
      kept.add(item);
    }
    if (!addSeries) return kept;
    for (final s in series.reversed) {
      final next = s.next;
      if (next == null || ahead.contains(s.at.seriesId)) continue;
      // Avant ce qui a été regardé moins récemment ; les épisodes « à suivre »
      // n'ont pas de date, ils viennent après.
      final index = kept.indexWhere((item) =>
          item.userData.lastPlayed?.isBefore(s.at.at) ?? true);
      kept.insert(index < 0 ? kept.length : index, next);
    }
    return kept;
  }
}

typedef _SeasonKey = ({String seriesId, int season});

final _seasonEpisodesProvider = FutureProvider.autoDispose
    .family<List<EpisodeModel>, _SeasonKey>((ref, key) async {
  ref.watch(serverSessionProvider);
  final response = await ref.read(jellyApiProvider).showsSeriesIdEpisodesGet(
    seriesId: key.seriesId,
    season: key.season,
    enableUserData: true,
    imageTypeLimit: 1,
    enableImageTypes: const [
      ImageType.logo,
      ImageType.thumb,
      ImageType.primary,
      ImageType.backdrop,
    ],
    fields: const [
      ItemFields.parentid,
      ItemFields.overview,
      ItemFields.mediastreams,
      ItemFields.mediasources,
    ],
  );
  final items = response.body?.items;
  if (!response.isSuccessful || items == null) {
    throw StateError('Réponse ${response.statusCode} du serveur');
  }
  final episodes = [
    for (final dto in items)
      if (dto.locationType != LocationType.virtual &&
          dto.parentIndexNumber == key.season)
        if (ItemBaseModel.fromBaseDto(dto, ref) case final EpisodeModel e) e
  ];
  ref.keepAlive();
  return episodes;
});

final followedElsewhereProvider =
    FutureProvider.autoDispose<FollowedElsewhere>((ref) async {
  if (!ref.watch(currentProfileProvider
      .select((profile) => (profile?.servers.length ?? 1) > 1))) {
    return const FollowedElsewhere();
  }
  final events = ref.watch(viewingEventsProvider).valueOrNull ?? const [];
  final library = ref.watch(openLibraryProvider);
  final serverKey = ref.watch(activeServerKeyProvider);
  final seen = ref.watch(seenElsewhereProvider);
  final window = ref.watch(clientSettingsProvider
      .select((s) => s.nextUpDateCutoff ?? const Duration(days: 28)));
  final targets = followedSeries(events, library, serverKey,
      since: DateTime.now().subtract(window));

  Future<EpisodeModel?> next(FollowedSeries series) async {
    try {
      // La fin de la saison en cours, puis la suivante.
      for (final season in [series.season, series.season + 1]) {
        final episodes = await ref.read(_seasonEpisodesProvider(
            (seriesId: series.seriesId, season: season)).future);
        final found = nextEpisode(series, episodes, seen.episodes);
        if (found != null) return found;
      }
    } on ServerChangedException {
      rethrow;
    } catch (_) {
      // Sans réponse, la rangée garde ce que dit le serveur ouvert.
    }
    return null;
  }

  final episodes = await Future.wait(targets.map(next));
  return FollowedElsewhere(films: seen.films, series: [
    for (final (index, at) in targets.indexed) (at: at, next: episodes[index])
  ]);
});
