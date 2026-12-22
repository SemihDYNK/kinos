import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/letterboxd/letterboxd_providers.dart'
    show letterboxdScopeProvider;
import 'package:kinos/letterboxd/letterboxd_store.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_history.dart';
import 'package:kinos/plex/plex_translator.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/util/request_pacing.dart' show requestTimeout;

import 'stats_screen.dart' show viewingEventsProvider;
import 'viewing_backfill.dart';
import 'viewing_log.dart';
import 'viewing_recorder.dart';

final _log = Logger('Viewing');

/// Un serveur inactif est relu au plus à cette fréquence.
const otherServersRefresh = Duration(hours: 12);

/// Le temps laissé à l'accueil avant de lire les autres serveurs.
const otherServersDelay = Duration(seconds: 30);

/// Quand chaque serveur inactif a été lu pour la dernière fois, d'un profil.
class ServerReadStore {
  ServerReadStore(this.db, String profileScope)
      : scope = '$profileScope:servers:v1';
  final AppDatabase db;
  final String scope;

  Future<DateTime?> read(String serverKey) async {
    final row = await db.getSetting('read:$serverKey', scope: scope);
    final at = int.tryParse(row?.value ?? '');
    return at == null ? null : DateTime.fromMillisecondsSinceEpoch(at);
  }

  Future<void> write(String serverKey, DateTime at) =>
      db.setSetting('read:$serverKey', '${at.millisecondsSinceEpoch}',
          scope: scope);
}

final serverReadStoreProvider = Provider.autoDispose<ServerReadStore?>((ref) {
  final scope = ref.watch(letterboxdScopeProvider);
  return scope == null
      ? null
      : ServerReadStore(ref.watch(appDatabaseProvider),
          scope.replaceFirst('letterboxd:', 'kinos:'));
});

/// Les dates de lecture des serveurs du profil : clé du serveur → date.
final serverReadDatesProvider =
    FutureProvider.autoDispose<Map<String, DateTime>>((ref) async {
  final store = ref.watch(serverReadStoreProvider);
  final profile = ref.watch(currentProfileProvider);
  if (store == null || profile == null) return const {};
  final dates = <String, DateTime>{};
  for (final server in profile.servers) {
    final key = profile.serverKey(server.serverId);
    if (await store.read(key) case final at?) dates[key] = at;
  }
  return dates;
});

/// Le client d'un compte, avec son adresse et son jeton à lui, quel que soit
/// le serveur ouvert.
final accountApiProvider = Provider<JellyfinOpenApi Function(AccountModel)>(
    (ref) => (account) => isPlexServer(account.credentials.serverId)
        ? plexApiForAccount(ref, account)
        : createJellyfinApiForAccount(
            ref, account.credentials.url, account.credentials.header(ref)));

final otherServersBackfillProvider =
    Provider<OtherServersBackfill>((ref) => OtherServersBackfill(ref));

/// Rapporte au journal les séances des serveurs du profil qui ne sont pas
/// ouverts : ce qu'on y regarde ailleurs (télé, téléphone).
class OtherServersBackfill {
  OtherServersBackfill(this.ref);
  final Ref ref;

  static const _page = 200;
  Future<void>? _running;

  /// Lit les serveurs dont c'est l'heure, ou tous si [force]. Un appel
  /// pendant une lecture la partage.
  Future<void> run({bool force = false}) =>
      _running ??= _run(force).whenComplete(() => _running = null);

  Future<void> _run(bool force) async {
    final profile = ref.read(currentProfileProvider);
    if (profile == null || profile.servers.length < 2) return;
    if (ref.read(offlineStateProvider)) return;
    final reads = ref.read(serverReadStoreProvider);
    final log = ref.read(viewingLogStoreProvider);
    final marks = ref.read(watchMarkStoreProvider);
    final scope = ref.read(letterboxdScopeProvider);
    if (reads == null || log == null || marks == null || scope == null) {
      return;
    }

    // Le même profil, avec ce serveur, et qui n'est pas celui qu'on regarde
    // (le journal du serveur ouvert se relit de son côté).
    bool concerns(ProfileServer server) {
      final now = ref.read(currentProfileProvider);
      final open = ref.read(serverSessionProvider);
      return now?.id == profile.id &&
          now!.servers.any((s) =>
              s.serverId == server.serverId && s.userId == server.userId) &&
          !(open?.serverId == server.serverId && open?.userId == server.userId);
    }

    final accounts = await ref.read(sharedUtilityProvider).getAccounts();
    var changed = false;
    for (final server in profile.servers) {
      if (!concerns(server)) continue;
      final key = profile.serverKey(server.serverId);
      final last = await reads.read(key);
      if (!force &&
          last != null &&
          DateTime.now().difference(last) < otherServersRefresh) {
        continue;
      }
      final account = accounts.where(server.matches).firstOrNull;
      if (account == null || account.credentials.token.isEmpty) continue;
      try {
        final api = ref.read(accountApiProvider)(account);
        Future<List<ItemBaseModel>> items(BaseItemKind kind,
                {bool played = true}) =>
            _items(api, account.id, kind,
                played: played, wanted: () => concerns(server));
        final played = [
          ...await items(BaseItemKind.movie),
          ...await items(BaseItemKind.episode),
        ];
        final seriesTmdb = {
          for (final series in await items(BaseItemKind.series, played: false))
            if (viewingMetadata(series).tmdbId case final id?) series.id: id
        };
        final dates = await marks.all(serverKey: key);
        // Plex garde chaque séance, pas seulement la dernière.
        final past = isPlexServer(server.serverId)
            ? await ref.read(plexPastProvider).viewings(account,
                played: played,
                serverKey: key,
                seriesTmdb: seriesTmdb,
                marks: dates,
                present: (ids) => _present(api, account.id, ids))
            : const <ViewingEvent>[];
        final snapshot =
            await LetterboxdStore(ref.read(appDatabaseProvider), scope).read();
        final before = await log.all();
        if (!concerns(server)) continue;
        await log
            .replaceServer(key, before: before, snapshot: snapshot, jellyfin: [
          ...jellyfinViewings(played,
              marks: dates, serverKey: key, seriesTmdb: seriesTmdb),
          ...past,
        ]);
        await reads.write(key, DateTime.now());
        changed = true;
      } on ServerChangedException {
        continue;
      } catch (error) {
        // Éteint, injoignable ou déconnecté : ses séances restent, les
        // autres serveurs se lisent. Le type seul : l'erreur peut citer
        // l'adresse.
        _log.warning('Un serveur inactif n\'a pas pu être lu '
            '(${error.runtimeType})');
      }
    }
    if (changed) {
      ref.invalidate(viewingEventsProvider);
      ref.invalidate(serverReadDatesProvider);
    }
  }

  /// Parmi [ids], les titres encore sur le serveur.
  Future<Set<String>> _present(
      JellyfinOpenApi api, String userId, List<String> ids) async {
    final found = <String>{};
    for (var i = 0; i < ids.length; i += 50) {
      final response = await api
          .usersUserIdItemsGet(
              userId: userId,
              ids: ids.sublist(i, (i + 50).clamp(0, ids.length)),
              enableImages: false)
          .timeout(requestTimeout);
      final items = response.body?.items;
      if (!response.isSuccessful || items == null) {
        throw StateError('Réponse ${response.statusCode} du serveur');
      }
      found.addAll([
        for (final item in items)
          if (item.id case final id?) id
      ]);
    }
    return found;
  }

  /// Tout [kind], par pages, une requête à la fois.
  Future<List<ItemBaseModel>> _items(
      JellyfinOpenApi api, String userId, BaseItemKind kind,
      {required bool played, required bool Function() wanted}) async {
    final found = <ItemBaseModel>[];
    while (true) {
      if (!wanted()) throw const ServerChangedException();
      final response = await api
          .usersUserIdItemsGet(
              userId: userId,
              recursive: true,
              isPlayed: played ? true : null,
              includeItemTypes: [kind],
              fields: kind == BaseItemKind.movie
                  ? viewingFields
                  : const [ItemFields.providerids],
              sortBy: const [ItemSortBy.datecreated],
              startIndex: found.length,
              limit: _page,
              enableImages: false,
              enableUserData: true,
              enableTotalRecordCount: false)
          .timeout(requestTimeout);
      final page = response.body?.items;
      if (!response.isSuccessful || page == null) {
        throw StateError('Réponse ${response.statusCode} du serveur');
      }
      found.addAll(
          [for (final dto in page) ItemBaseModel.fromBaseDto(dto, ref)]);
      if (page.length < _page) return found;
    }
  }
}
