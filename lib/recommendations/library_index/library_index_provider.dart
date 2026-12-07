import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/engine/paginated_fetch.dart';
import 'package:kinos/recommendations/library_index/library_index.dart';
import 'package:kinos/recommendations/seerr/discovery_cache.dart';

/// `false` : retour au téléchargement complet à chaque lancement.
const useLibraryIndex = true;

/// Champs lourds de l'index, ceux dont les rangées tirent leurs traits.
const libraryIndexFields = [
  ItemFields.genres,
  ItemFields.people,
  ItemFields.studios,
  ItemFields.tags,
  ItemFields.providerids,
  ItemFields.originaltitle,
];

const _itemTypes = [BaseItemKind.movie, BaseItemKind.series];

/// Sans lancement pendant ce délai, l'index est reconstruit.
const _indexMaxAge = Duration(days: 30);

/// Recouvrement de la fenêtre « modifiés depuis » : horloges du poste et
/// du serveur, et durée de la synchro précédente.
const _sinceMargin = Duration(hours: 1);

const _fullPageSize = 200;
const _fullConcurrency = 4;

/// Premier sous-ensemble de la bibliothèque non vue, publié dès la
/// première page d'un chargement complet (premier lancement, index absent
/// ou périmé), bien avant la fin. `null` sinon, et remis à `null` au début
/// de chaque chargement : jamais un résidu affiché comme frais.
///
/// Réservé aux rangées dont l'identité ne dépend pas de la représentativité
/// de l'échantillon (bien notés, longs métrages), cf.
/// `homeCatalogInventoryResultProvider`.
final unwatchedLibraryFirstPageProvider =
    StateProvider<List<ItemBaseModel>?>((ref) => null);

/// Films et séries du profil, vus et non vus.
///
/// Publie d'abord l'index gardé sur disque, puis, seulement si quelque
/// chose a changé, la bibliothèque à jour après une synchro légère (cf.
/// [syncLibraryIndex]). Sans index : chargement complet.
final libraryIndexProvider =
    StreamProvider.autoDispose<List<ItemBaseModel>>((ref) {
  final (userId, serverId) =
      ref.watch(userProvider.select((u) => (u?.id, u?.credentials.serverId)));
  final api = ref.read(jellyApiProvider);
  final preview = ref.read(unwatchedLibraryFirstPageProvider.notifier);
  final controller = StreamController<List<ItemBaseModel>>();
  var active = true;
  ref.onDispose(() {
    active = false;
    controller.close();
  });

  Future<List<ItemBaseModel>> models(List<LibraryJson> items) async {
    final result = <ItemBaseModel>[];
    for (var i = 0; i < items.length; i++) {
      result
          .add(ItemBaseModel.fromBaseDto(BaseItemDto.fromJson(items[i]), ref));
      // Par tranches : ne pas tenir le fil principal d'une traite.
      if (i % 100 == 99) await Future<void>.delayed(Duration.zero);
    }
    return result;
  }

  Future<List<LibraryJson>> fetch(
      {bool lean = false, DateTime? since, List<String>? ids}) async {
    final full = !lean && since == null && ids == null;
    Future<PageResult<LibraryJson>> page(
        {required int startIndex, required int limit}) async {
      final response = await api.usersUserIdItemsGet(
        recursive: true,
        includeItemTypes: _itemTypes,
        fields: lean ? const [ItemFields.providerids] : libraryIndexFields,
        enableUserData: true,
        enableTotalRecordCount: true,
        startIndex: startIndex,
        limit: limit,
        ids: ids,
        minDateLastSaved: since?.toUtc(),
      );
      final items = response.body?.items;
      if (!response.isSuccessful || items == null) {
        throw StateError('Bibliothèque indisponible');
      }
      return (
        items: [for (final item in items) compactLibraryItem(item.toJson())],
        totalRecordCount: response.body?.totalRecordCount ?? items.length,
      );
    }

    final result = await fetchAllPagesConcurrently<LibraryJson>(
      page,
      pageSize: full ? _fullPageSize : (lean ? 500 : 200),
      concurrency: full ? _fullConcurrency : 1,
      onFirstPage: !full
          ? null
          : (items) async {
              final first = await models(items);
              if (active && preview.mounted) {
                preview.state = [
                  for (final item in first)
                    if (!item.userData.played) item
                ];
              }
            },
    );
    return result.items;
  }

  Future<void> run() async {
    // Hors de la phase de construction du fournisseur.
    await Future<void>.value();
    if (!active) return;
    preview.state = null;

    final cache = userId == null
        ? null
        : DiscoveryCache(ref.read(appDatabaseProvider),
            'library:$serverId:$userId', _indexMaxAge);

    String? savedRaw;
    List<LibraryJson>? saved;
    DateTime? savedAt;
    try {
      final row = await cache?.readRaw(libraryIndexKey);
      if (row != null) {
        saved = await compute(decodeLibraryIndex, row.payload);
        savedRaw = row.payload;
        savedAt = row.capturedAt;
      }
    } catch (_) {
      saved = null;
    }
    if (!active) return;

    if (saved != null) {
      final items = await models(saved);
      if (!active) return;
      controller.add(items);
    }

    final List<LibraryJson> fresh;
    try {
      fresh = saved == null
          ? await fetch()
          : await syncLibraryIndex(
              fetch: fetch,
              previous: saved,
              since: savedAt!.subtract(_sinceMargin),
            );
    } catch (_) {
      // Serveur injoignable : l'index du disque reste affiché.
      if (saved == null) rethrow;
      return;
    }
    if (!active) return;

    final raw = encodeLibraryIndex(fresh);
    if (raw == savedRaw) {
      await cache?.touch(libraryIndexKey);
      return;
    }
    await cache?.writeRaw(libraryIndexKey, raw);
    final items = await models(fresh);
    if (active) controller.add(items);
  }

  run().catchError((Object error, StackTrace stack) {
    if (active) controller.addError(error, stack);
  });
  return controller.stream;
});
