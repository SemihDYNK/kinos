import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/items/series_model.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_images.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/image_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/recommendations/library_index/library_index_provider.dart';
import 'package:kinos/stats/other_servers_backfill.dart'
    show accountApiProvider;
import 'package:kinos/stats/viewing_log.dart';

final _log = Logger('Profiles');

/// La bibliothèque du serveur ouvert, d'après son index. Vide tant qu'il
/// n'est pas lu : jamais celle du serveur qu'on vient de quitter, que
/// `libraryIndexProvider` rend encore pendant qu'il se recharge.
final openLibraryProvider =
    NotifierProvider.autoDispose<OpenLibrary, List<ItemBaseModel>>(
        OpenLibrary.new);

class OpenLibrary extends AutoDisposeNotifier<List<ItemBaseModel>> {
  ServerSession? _session;
  List<ItemBaseModel> _items = const [];

  @override
  List<ItemBaseModel> build() {
    final session = ref.watch(serverSessionProvider);
    final index = ref.watch(libraryIndexProvider);
    if (index is AsyncData<List<ItemBaseModel>> && !index.isLoading) {
      _items = index.value;
    } else if (session != _session) {
      _items = const [];
    }
    _session = session;
    return _items;
  }
}

/// L'adresse de chaque serveur du profil, par sa clé.
final serverAddressesProvider =
    FutureProvider.autoDispose<Map<String, String>>((ref) async {
  final profile = ref.watch(currentProfileProvider);
  if (profile == null) return const {};
  final accounts = await ref.watch(sharedUtilityProvider).getAccounts();
  // Une affiche de Plex demande un en-tête, même depuis un autre serveur.
  accounts.forEach(PlexImageAccess.rememberAccount);
  return {
    for (final server in profile.servers)
      if (accounts.where(server.matches).firstOrNull case final account?)
        profile.serverKey(server.serverId): account.credentials.url,
  };
});

/// Un titre sur un autre serveur du profil que celui qui est ouvert.
typedef OriginTitle = ({ProfileServer server, String itemId, bool movie});

/// Les épisodes d'une saison du serveur ouvert : numéro → identifiant.
final localEpisodesProvider = FutureProvider.autoDispose
    .family<Map<int, String>, ({String seriesId, int season})>(
        (ref, key) async {
  ref.watch(serverSessionProvider);
  final response = await ref.read(jellyApiProvider).showsSeriesIdEpisodesGet(
      seriesId: key.seriesId, season: key.season, enableUserData: false);
  final items = response.body?.items;
  if (!response.isSuccessful || items == null) return const {};
  ref.keepAlive();
  return {
    for (final dto in items)
      if (dto.locationType != LocationType.virtual &&
          dto.parentIndexNumber == key.season)
        if ((dto.indexNumber, dto.id) case (final number?, final id?))
          number: id,
  };
});

final serverItemResolverProvider =
    Provider.autoDispose<ServerItemResolver>((ref) {
  final profile = ref.watch(currentProfileProvider);
  final serverKey = ref.watch(activeServerKeyProvider);
  // Un seul serveur : tout le journal vient de lui, rien à chercher.
  if ((profile?.servers.length ?? 1) < 2 && serverKey.isEmpty) {
    return ServerItemResolver(serverKey: serverKey, profile: profile);
  }
  return ServerItemResolver(
    serverKey: serverKey,
    profile: profile,
    library: ref.watch(openLibraryProvider),
    addresses: ref.watch(serverAddressesProvider).valueOrNull ?? const {},
    episodes: (key) => ref.read(localEpisodesProvider(key).future),
  );
});

/// Retrouve un titre du journal sur le serveur ouvert. Un identifiant
/// Jellyfin ne vaut que sur son serveur : celui d'un autre n'est jamais
/// demandé ici, on repasse par TMDB.
class ServerItemResolver {
  ServerItemResolver({
    required this.serverKey,
    this.profile,
    List<ItemBaseModel> library = const [],
    this.addresses = const {},
    this.episodes,
  }) {
    for (final item in library) {
      final tmdb = int.tryParse(item.overview.tmdbId ?? '');
      if (tmdb == null) continue;
      if (item is MovieModel) _films.putIfAbsent(tmdb, () => item);
      if (item is SeriesModel) _series.putIfAbsent(tmdb, () => item.id);
    }
  }

  final String serverKey;
  final KinosProfile? profile;
  final Map<String, String> addresses;
  final Future<Map<int, String>> Function(({String seriesId, int season}) key)?
      episodes;
  final _films = <int, ItemBaseModel>{};
  final _series = <int, String>{};

  bool _foreign(ViewingEvent event) =>
      event.jellyfinId != null && event.jellyfinServer != serverKey;

  /// Le film d'une séance vue sur un autre serveur, s'il est aussi ici.
  ItemBaseModel? film(ViewingEvent event) =>
      _foreign(event) && event.isMovie ? _films[event.tmdbId] : null;

  /// L'identifiant sur le serveur ouvert, quand on le sait sans rien
  /// demander : la séance vient d'ici, ou c'est un film de l'index.
  String? knownId(ViewingEvent event) =>
      _foreign(event) ? film(event)?.id : event.jellyfinId;

  /// La saison où chercher l'épisode d'une séance vue ailleurs.
  ({String seriesId, int season})? season(ViewingEvent event) {
    final series =
        _foreign(event) && !event.isMovie ? _series[event.seriesTmdbId] : null;
    return series == null || event.season == null || (event.episode ?? 0) <= 0
        ? null
        : (seriesId: series, season: event.season!);
  }

  /// L'identifiant de la séance sur le serveur ouvert, ou null si le titre
  /// n'y est pas.
  Future<String?> localId(ViewingEvent event) async {
    final key = season(event);
    if (key == null || episodes == null) return knownId(event);
    try {
      return (await episodes!(key))[event.episode];
    } on ServerChangedException {
      rethrow;
    } catch (_) {
      return null;
    }
  }

  /// L'identifiant d'un film de Letterboxd sur le serveur ouvert.
  String? localWorkId(LetterboxdWork work) =>
      work.jellyfinId == null || work.jellyfinServer == serverKey
          ? work.jellyfinId
          : work.isSeries
              ? null
              : _films[work.tmdbId]?.id;

  /// Le titre là où il a été vu : null s'il vient du serveur ouvert, ou d'un
  /// serveur retiré du profil.
  OriginTitle? originOf(ViewingEvent event) {
    if (!_foreign(event)) return null;
    final server = profile?.servers
        .where((s) => profile!.serverKey(s.serverId) == event.jellyfinServer)
        .firstOrNull;
    return server == null
        ? null
        : (server: server, itemId: event.jellyfinId!, movie: event.isMovie);
  }

  /// Vrai si la séance a été vue sur Plex. Une séance qui ne vient d'aucun
  /// serveur a été reconnue par celui qui est ouvert.
  bool seenOnPlex(ViewingEvent event) {
    bool plex(String key) => key.isEmpty
        ? profile?.servers.any((s) =>
                profile!.serverKey(s.serverId).isEmpty &&
                isPlexServer(s.serverId)) ??
            false
        : isPlexServer(key);
    final keys =
        event.jellyfinId == null ? event.servers : {event.jellyfinServer};
    return keys.isEmpty ? plex(serverKey) : keys.every(plex);
  }

  /// L'image d'une séance chez son serveur d'origine. L'adresse ne porte
  /// jamais de jeton.
  String? originImageUrl(ViewingEvent event, {bool backdrop = false}) {
    final address = addresses[event.jellyfinServer];
    final origin = originOf(event);
    return origin == null || address == null || address.isEmpty
        ? null
        : itemImageUrl(address, event.jellyfinId!,
            backdrop: backdrop, plex: isPlexServer(origin.server.serverId));
  }

  ImageData? originImage(ViewingEvent event, {bool backdrop = false}) =>
      switch (originImageUrl(event, backdrop: backdrop)) {
        final url? => ImageData(path: url, key: url),
        null => null,
      };
}

/// L'identifiant de [event] sur le serveur ouvert, à suivre depuis un
/// widget : null tant qu'on ne le sait pas, ou si le titre n'y est pas.
String? watchLocalId(WidgetRef ref, ViewingEvent event) {
  final resolver = ref.watch(serverItemResolverProvider);
  final season = resolver.season(event);
  return season == null
      ? resolver.knownId(event)
      : ref.watch(localEpisodesProvider(season)).valueOrNull?[event.episode];
}

/// Vrai si l'image se charge ; remplacé dans les tests.
final imageLoadsProvider =
    Provider<Future<bool> Function(ImageProvider)>((ref) => _loads);

Future<bool> _loads(ImageProvider image) {
  final done = Completer<bool>();
  final stream = image.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  void finish(bool loaded) {
    if (!done.isCompleted) done.complete(loaded);
  }

  listener = ImageStreamListener((info, _) {
    info.dispose();
    finish(true);
  }, onError: (_, __) => finish(false));
  stream.addListener(listener);
  return done.future
      .timeout(const Duration(seconds: 10), onTimeout: () => false)
      .whenComplete(() => stream.removeListener(listener));
}

/// L'affiche d'un titre chez son serveur d'origine : celle de la série pour
/// un épisode. Null si ce serveur ne répond pas, pour passer à la suivante.
final originPosterProvider = FutureProvider.autoDispose
    .family<ImageData?, OriginTitle>((ref, title) async {
  try {
    final accounts = await ref.read(sharedUtilityProvider).getAccounts();
    final account = accounts.where(title.server.matches).firstOrNull;
    if (account == null || account.credentials.url.isEmpty) return null;
    var id = title.itemId;
    if (!title.movie) {
      final response = await ref
          .read(accountApiProvider)(account)
          .usersUserIdItemsGet(
              userId: account.id,
              ids: [id],
              enableUserData: false,
              enableTotalRecordCount: false)
          .timeout(const Duration(seconds: 10));
      final series = response.body?.items?.firstOrNull?.seriesId;
      if (series == null) return null;
      id = series;
    }
    PlexImageAccess.rememberAccount(account);
    final url = itemImageUrl(account.credentials.url, id,
        plex: isPlexServer(account.credentials.serverId));
    final image = ImageData(path: url, key: url);
    if (!await ref.read(imageLoadsProvider)(image.imageProvider)) return null;
    ref.keepAlive();
    return image;
  } catch (error) {
    // Le type seul : l'erreur peut citer l'adresse.
    _log.info('Affiche introuvable chez son serveur (${error.runtimeType})');
    return null;
  }
});
