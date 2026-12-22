import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/items/season_model.dart';
import 'package:kinos/models/items/series_model.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/user_provider.dart';

import '../stats_screen.dart' show viewingEventsProvider;
import '../viewing_backfill.dart';
import '../viewing_log.dart' show DatePrecision;
import '../viewing_recorder.dart';
import 'watch_date.dart';

final _log = Logger('WatchDate');

/// Le dernier choix de date de la session : « Comme le précédent ».
final lastWatchDateProvider = StateProvider<WatchDate?>((ref) => null);

final watchDateServiceProvider =
    Provider<WatchDateService>((ref) => WatchDateService(ref));

/// La date du jour où l'épisode précédent a été vu, s'il l'a été.
/// Le titre relu sur le serveur, pour les choix du menu (série ou film,
/// date de sortie).
final watchTargetProvider = FutureProvider.autoDispose
    .family<ItemBaseModel, ItemBaseModel>(
        (ref, item) => ref.read(watchDateServiceProvider).resolve(item));

final previousEpisodeDayProvider =
    FutureProvider.autoDispose.family<DateTime?, String>((ref, id) async {
  final api = ref.read(jellyApiProvider);
  final item = (await api.usersUserIdItemsItemIdGet(itemId: id)).body;
  if (item is! EpisodeModel) return null;
  final response = await api.showsSeriesIdEpisodesGet(
      seriesId: item.parentId, adjacentTo: id, enableUserData: true);
  final items = response.body?.items ?? const <BaseItemDto>[];
  final index = items.indexWhere((e) => e.id == id);
  if (index <= 0) return null;
  final previous = items[index - 1].userData;
  if (previous?.played != true) return null;
  return previous?.lastPlayedDate?.toLocal();
});

/// Marque un titre comme vu à la date choisie, et le retient pour le
/// journal : Jellyfin garde la date, Kinos ce qu'on en sait vraiment.
class WatchDateService {
  WatchDateService(this.ref);
  final Ref ref;

  /// Renvoie les données utilisateur du titre une fois marqué ; null si le
  /// serveur a changé en route (une série se marque épisode par épisode).
  Future<UserData?> mark(ItemBaseModel item, WatchDate date) async {
    try {
      return await onThisServer(ref, (_) => _mark(item, date));
    } on ServerChangedException {
      return null;
    }
  }

  Future<UserData?> _mark(ItemBaseModel item, WatchDate date) async {
    // Une tuile peut porter un titre incomplet (une série relue comme un
    // film) : le titre est relu sur le serveur avant de choisir comment
    // le marquer.
    item = await resolve(item);
    // Maintenant : le marquage d'avant, rien à retenir.
    if (date is WatchNow) {
      final response =
          await ref.read(userProvider.notifier).markAsPlayed(true, item.id);
      unawaited(_refreshJournal(item));
      return response?.body;
    }
    final api = ref.read(jellyApiProvider);
    // Retenus avant les envois : ils restent ceux de ce serveur.
    final serverKey = ref.read(activeServerKeyProvider);
    final store = ref.read(watchMarkStoreProvider);
    if (date is! WatchNow) {
      ref.read(lastWatchDateProvider.notifier).state = date;
    }
    final precision = precisionOf(date);
    final marks = <String, WatchMark>{};
    // Plex ne prend pas de date : celle qu'il note sert à reconnaître ce
    // marquage.
    final plex = isPlexServer(
        ref.read(userProvider.select((user) => user?.credentials.serverId)));

    Future<UserData?> post(String id, DateTime? at) async {
      final response = await api.usersUserIdPlayedItemsItemIdPost(
          itemId: id, datePlayed: at);
      return response.isSuccessful ? UserData.fromDto(response.body) : null;
    }

    UserData? result;
    final container = item is SeriesModel || item is SeasonModel;
    final perEpisode =
        container && (date is WatchAtRelease || date is WatchDuring);
    if (!perEpisode) {
      final at = switch (date) {
        WatchNow() => DateTime.now(),
        WatchAtRelease() => _release(item),
        _ => uniformDate(date, release: _release(item)),
      };
      // Une date de sortie inconnue : l'année de sortie, sinon inconnue.
      final known = date is WatchAtRelease && at == null
          ? (item.overview.yearAired == null
              ? const WatchUnknown()
              : WatchInYear(item.overview.yearAired!))
          : null;
      final sent =
          known == null ? at! : uniformDate(known, release: _release(item))!;
      result = await post(item.id, sent);
      if (date is! WatchNow) {
        final mark = WatchMark(
            sent: sent,
            precision: known == null ? precision : precisionOf(known),
            kept: plex ? result?.lastPlayed : null);
        marks[item.id] = mark;
        if (container) {
          for (final episode in await _episodes(item)) {
            marks[episode.id] = mark;
          }
        }
      }
    } else {
      final episodes = await _episodes(item);
      final dated = date is WatchDuring
          ? [
              for (final day
                  in spreadDays(date.start, date.end, episodes.length))
                WatchMark(sent: day, precision: DatePrecision.day)
            ]
          : await _airMarks(item, episodes);
      // Deux à la fois : chaque marquage écrit dans la base du serveur.
      for (var i = 0; i < episodes.length; i += 2) {
        await Future.wait([
          for (var k = i; k < (i + 2).clamp(0, episodes.length); k++)
            post(episodes[k].id, dated[k].sent).then((data) {
              if (plex) dated[k] = dated[k].keptAt(data?.lastPlayed);
            }),
        ]);
      }
      for (var k = 0; k < episodes.length; k++) {
        marks[episodes[k].id] = dated[k];
      }
      result =
          (await api.usersUserIdItemsItemIdGet(itemId: item.id)).body?.userData;
    }
    if (marks.isNotEmpty) {
      await store?.putAll(marks,
          serverKey: serverKey);
    }
    unawaited(_refreshJournal(item));
    return result;
  }

  /// Le titre tel que Jellyfin le connaît (son vrai type, ses dates) ;
  /// celui de la tuile si le serveur ne répond pas.
  Future<ItemBaseModel> resolve(ItemBaseModel item) async {
    try {
      final fresh = (await ref
              .read(jellyApiProvider)
              .usersUserIdItemsItemIdGet(itemId: item.id))
          .body;
      return fresh ?? item;
    } catch (_) {
      return item;
    }
  }

  /// Marque comme non vu (la progression repart de zéro), et relit le
  /// journal.
  Future<UserData?> unmark(ItemBaseModel item) async {
    item = await resolve(item);
    final response =
        await ref.read(userProvider.notifier).markAsPlayed(false, item.id);
    unawaited(_refreshJournal(item));
    return response?.body;
  }

  /// La date de sortie d'un film ou d'un épisode ; null si Jellyfin ne la
  /// connaît pas (un film sans date y reçoit « maintenant »).
  DateTime? _release(ItemBaseModel item) {
    final date = switch (item) {
      MovieModel(:final premiereDate) => premiereDate,
      EpisodeModel(:final dateAired) => dateAired,
      _ => null,
    };
    if (date == null ||
        date.isAfter(DateTime.now().subtract(const Duration(days: 1)))) {
      return null;
    }
    return noon(date.toLocal());
  }

  /// Les épisodes vus d'une série ou d'une saison, dans l'ordre ; les
  /// épisodes spéciaux à la fin.
  Future<List<EpisodeModel>> _episodes(ItemBaseModel item) async {
    final api = ref.read(jellyApiProvider);
    final response = await api.showsSeriesIdEpisodesGet(
      seriesId: item is SeasonModel ? item.seriesId : item.id,
      seasonId: item is SeasonModel ? item.id : null,
      isMissing: false,
    );
    final episodes = [
      for (final dto in response.body?.items ?? const <BaseItemDto>[])
        if (ItemBaseModel.fromBaseDto(dto, ref) case final EpisodeModel e)
          if (e.dateAired == null || e.dateAired!.isBefore(DateTime.now())) e
    ];
    int order(EpisodeModel e) => e.season == 0 ? 1 << 20 : e.season;
    episodes.sort((a, b) => order(a) != order(b)
        ? order(a).compareTo(order(b))
        : a.episode.compareTo(b.episode));
    return episodes;
  }

  /// Chaque épisode à sa date de diffusion. Sans date dans Jellyfin
  /// (des saisons entières d'anime n'en ont pas), l'année de sa saison,
  /// comptée à l'année près ; sans année non plus, hors journal. Jamais la
  /// date d'un autre épisode : une saison entière s'y empilerait.
  Future<List<WatchMark>> _airMarks(
      ItemBaseModel item, List<EpisodeModel> episodes) async {
    final years = <int, int>{};
    if (episodes.any((e) => e.dateAired == null)) {
      try {
        final response = await ref
            .read(jellyApiProvider)
            .showsSeriesIdSeasonsGet(
                seriesId: item is SeasonModel ? item.seriesId : item.id);
        for (final season in response.body?.items ?? const <BaseItemDto>[]) {
          final year = season.premiereDate?.year ?? season.productionYear;
          if (season.indexNumber != null && year != null) {
            years[season.indexNumber!] = year;
          }
        }
      } catch (error) {
        _log.warning('Années des saisons inconnues : $error');
      }
    }
    final fallback = _release(item) ?? noon(DateTime(2000));
    return [
      for (final e in episodes)
        if (e.dateAired case final aired?)
          WatchMark(sent: noon(aired.toLocal()), precision: DatePrecision.day)
        else if (years[e.season] case final year?)
          WatchMark(
              sent: DateTime(year, 1, 1, 12), precision: DatePrecision.year)
        else
          WatchMark(sent: fallback, precision: null),
    ];
  }

  Future<void> _refreshJournal(ItemBaseModel item) async {
    try {
      await ref.read(viewingBackfillProvider).refresh(item);
      ref.invalidate(viewingEventsProvider);
    } catch (error) {
      _log.warning('Journal non relu après un marquage : $error');
    }
  }
}
