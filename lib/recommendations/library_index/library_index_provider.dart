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

/// Augmenté pour relancer la synchro (tirer pour rafraîchir, lecture
/// terminée, titre marqué vu).
final libraryIndexRefreshProvider = StateProvider<int>((ref) => 0);

/// États vu / pas vu que l'utilisateur vient de changer, appliqués tout de
/// suite par-dessus l'index, jusqu'à la synchro suivante.
final libraryPlayedOverridesProvider =
    StateProvider<Map<String, bool>>((ref) => const {});

/// Calme attendu après le dernier marquage avant de relancer la synchro.
/// Marquer une saison envoie une requête par épisode : une synchro chacune
/// relisait toute la bibliothèque des dizaines de fois et bloquait le
/// serveur.
const libraryMarkQuiet = Duration(seconds: 20);

class _MarkedSync {
  _MarkedSync(this.ref);
  final Ref ref;
  Timer? _timer;

  void schedule() {
    _timer?.cancel();
    _timer = Timer(libraryMarkQuiet,
        () => ref.read(libraryIndexRefreshProvider.notifier).state++);
  }
}

final _markedSyncProvider = Provider((ref) {
  final sync = _MarkedSync(ref);
  ref.onDispose(() => sync._timer?.cancel());
  return sync;
});

/// À appeler quand le serveur a accepté un changement d'état vu : affiché
/// tout de suite, confirmé par une seule synchro pour tout un lot.
void noteLibraryPlayed(Ref ref, String? itemId, {required bool played}) {
  if (!useLibraryIndex || itemId == null) return;
  ref
      .read(libraryPlayedOverridesProvider.notifier)
      .update((state) => {...state, itemId: played});
  scheduleLibrarySync(ref.read);
}

/// Une synchro de la bibliothèque après [libraryMarkQuiet] de calme :
/// plusieurs actions à la suite n'en lancent qu'une.
void scheduleLibrarySync(T Function<T>(ProviderListenable<T> provider) read) =>
    read(_markedSyncProvider).schedule();

/// Le dernier index publié, gardé en mémoire : une relance de la synchro
/// repart de lui sans relire le disque, et republie la même liste si rien
/// n'a changé.
class _IndexMemory {
  String? scope;
  String raw = '';
  List<LibraryJson> items = const [];
  List<ItemBaseModel> models = const [];
  DateTime syncedAt = DateTime(0);
}

final _indexMemoryProvider = Provider((ref) => _IndexMemory());

/// Efface l'index du profil actif, sur disque et en mémoire : la
/// bibliothèque est rechargée en entier (tout de suite si l'accueil est
/// ouvert, sinon à son prochain affichage).
Future<void> clearLibraryIndex(
    T Function<T>(ProviderListenable<T> provider) read) async {
  final user = read(userProvider);
  if (user == null) return;
  await DiscoveryCache(read(appDatabaseProvider),
          'library:${user.credentials.serverId}:${user.id}', _indexMaxAge)
      .delete(libraryIndexKey);
  read(_indexMemoryProvider).scope = null;
  read(libraryIndexRefreshProvider.notifier).state++;
}

/// Issue de la dernière synchro : `null` tant qu'elle court, sans liste si
/// elle a échoué.
final _librarySyncProvider =
    StateProvider<({List<ItemBaseModel>? items})?>((ref) => null);

/// La bibliothèque telle que le serveur vient de la confirmer, jamais
/// l'index du disque seul : pour qui ne doit pas se fier à un état périmé
/// (exclusions de « À découvrir »). Lève une [StateError] si la synchro a
/// échoué.
Future<List<ItemBaseModel>> syncedLibrary(Ref ref) {
  final done = Completer<List<ItemBaseModel>>();
  final alive = ref.listen(libraryIndexProvider, (_, __) {});
  final result = ref.listen(_librarySyncProvider, (_, next) {
    if (next == null || done.isCompleted) return;
    if (next.items case final items?) {
      done.complete(items);
    } else {
      done.completeError(StateError('Bibliothèque indisponible'));
    }
  }, fireImmediately: true);
  return done.future.whenComplete(() {
    result.close();
    alive.close();
  });
}

/// Films et séries du profil, vus et non vus.
///
/// Publie d'abord l'index gardé sur disque, puis, seulement si quelque
/// chose a changé, la bibliothèque à jour après une synchro légère (cf.
/// [syncLibraryIndex]). Sans index : chargement complet.
final libraryIndexProvider =
    StreamProvider.autoDispose<List<ItemBaseModel>>((ref) {
  final (userId, serverId) =
      ref.watch(userProvider.select((u) => (u?.id, u?.credentials.serverId)));
  ref.watch(libraryIndexRefreshProvider);
  final api = ref.read(jellyApiProvider);
  final preview = ref.read(unwatchedLibraryFirstPageProvider.notifier);
  final overrides = ref.read(libraryPlayedOverridesProvider.notifier);
  final memory = ref.read(_indexMemoryProvider);
  final synced = ref.read(_librarySyncProvider.notifier);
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
    int? total;
    Future<PageResult<LibraryJson>> page(
        {required int startIndex, required int limit}) async {
      // Une synchro remplacée s'arrête là, sans demander la suite.
      if (!active) throw StateError('Synchro remplacée');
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
        totalRecordCount: total ??=
            response.body?.totalRecordCount ?? items.length,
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
    // Une page tronquée ferait passer des titres pour supprimés.
    if (result.items.length != total) {
      throw StateError('Bibliothèque incomplète');
    }
    return result.items;
  }

  Future<void> run() async {
    // Hors de la phase de construction du fournisseur.
    await Future<void>.value();
    if (!active) return;
    preview.state = null;
    synced.state = null;

    final scope = userId == null ? null : 'library:$serverId:$userId';
    final cache = scope == null
        ? null
        : DiscoveryCache(ref.read(appDatabaseProvider), scope, _indexMaxAge);

    String? savedRaw;
    List<LibraryJson>? saved;
    DateTime? savedAt;
    List<ItemBaseModel>? savedModels;
    if (scope != null && memory.scope == scope) {
      savedRaw = memory.raw;
      saved = memory.items;
      savedAt = memory.syncedAt;
      savedModels = memory.models;
    } else {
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
    }

    void remember(String raw, List<LibraryJson> items,
        List<ItemBaseModel> models, DateTime syncedAt) {
      if (scope == null) return;
      memory
        ..scope = scope
        ..raw = raw
        ..items = items
        ..models = models
        ..syncedAt = syncedAt;
    }

    if (saved != null) {
      savedModels ??= await models(saved);
      if (!active) return;
      remember(savedRaw!, saved, savedModels, savedAt!);
      controller.add(savedModels);
    }

    final started = DateTime.now();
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
      if (active && synced.mounted) synced.state = (items: null);
      // Serveur injoignable : l'index du disque reste affiché.
      if (saved == null) rethrow;
      return;
    }
    if (!active) return;

    final raw = await encodeLibraryIndex(fresh);
    // Serveur changé ou index effacé pendant l'encodage : ne rien réécrire.
    if (!active) return;
    if (raw == savedRaw) {
      memory.syncedAt = started;
      await cache?.touch(libraryIndexKey);
      if (active && synced.mounted) synced.state = (items: savedModels);
    } else {
      await cache?.writeRaw(libraryIndexKey, raw);
      final items = await models(fresh);
      if (!active) return;
      remember(raw, fresh, items, started);
      controller.add(items);
      if (synced.mounted) synced.state = (items: items);
    }
    // Le serveur a parlé : ses états vu remplacent ceux posés à la main.
    if (active && overrides.mounted && overrides.state.isNotEmpty) {
      overrides.state = const {};
    }
  }

  run().catchError((Object error, StackTrace stack) {
    if (active) controller.addError(error, stack);
  });
  return controller.stream;
});
