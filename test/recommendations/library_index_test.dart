import 'dart:async';
import 'dart:convert';

import 'package:chopper/chopper.dart';
import 'package:drift/native.dart';
// ignore: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/library_index/library_index.dart';
import 'package:kinos/recommendations/library_index/library_index_provider.dart';
import 'package:kinos/recommendations/providers/recommendation_providers.dart';

import 'discovery_connection_test.dart' show Profile;

BaseItemDto film(String id, {List<String> genres = const ['Drama']}) =>
    BaseItemDto(id: id, name: id, type: BaseItemKind.movie, genres: genres);

class FakeLibrary implements JellyService {
  var films = [film('a'), film('b')];
  final played = <String>{};
  final modified = <String>{};
  final calls = <String>[];
  var fail = false;
  var truncated = false;

  @override
  dynamic noSuchMethod(Invocation call) {
    if (call.memberName != #usersUserIdItemsGet) {
      return super.noSuchMethod(call);
    }
    final args = call.namedArguments;
    final lean = (args[#fields] as List).length == 1;
    final ids = args[#ids] as List<String>?;
    final since = args[#minDateLastSaved] != null;
    calls.add(lean
        ? 'léger'
        : since
            ? 'modifiés'
            : ids != null
                ? 'ajouts'
                : 'complet');
    if (fail) throw StateError('Serveur injoignable');
    BaseItemDto seen(BaseItemDto f, {bool lean = false}) => BaseItemDto(
        id: f.id,
        name: f.name,
        type: f.type,
        genres: lean ? null : f.genres,
        userData: UserItemDataDto(played: played.contains(f.id)));
    final items = [
      for (final f in films)
        if (lean ||
            (since && modified.contains(f.id)) ||
            (ids?.contains(f.id) ?? false) ||
            (!since && ids == null))
          seen(f, lean: lean)
    ];
    return Future.value(Response(
        http.Response('', 200),
        BaseItemDtoQueryResult(
            items: items,
            totalRecordCount: items.length + (truncated ? 1 : 0))));
  }
}

class Api extends JellyApi {
  Api(this.library);
  final FakeLibrary library;
  @override
  JellyService build() => library;
}

void main() {
  test('encodé par tranches : le même texte que jsonEncode', () async {
    for (final count in [
      0,
      1,
      libraryEncodeSlice,
      libraryEncodeSlice * 2 + 1
    ]) {
      final items = [
        for (var i = 0; i < count; i++)
          compactLibraryItem(film('é"$i\n', genres: ['Comédie', '科幻']).toJson())
      ];
      final raw = await encodeLibraryIndex(items);
      expect(raw, jsonEncode(items), reason: '$count titres');
      expect(decodeLibraryIndex(raw), hasLength(count));
    }
  });

  group('syncLibraryIndex', () {
    Future<List<LibraryJson>> sync(
        List<LibraryJson> previous, Map<String, List<LibraryJson>> server) {
      return syncLibraryIndex(
          previous: previous,
          since: DateTime(2026),
          fetch: ({lean = false, since, ids}) async => lean
              ? server['léger']!
              : since != null
                  ? server['modifiés'] ?? []
                  : [
                      for (final item in server['ajouts'] ?? <LibraryJson>[])
                        if (ids!.contains(item['Id'])) item
                    ]);
    }

    test('l\'inventaire léger ne vide ni les genres ni les personnes',
        () async {
      // Tel que le client Jellyfin le rend : vide, jamais absent.
      final lean = compactLibraryItem(
          BaseItemDto.fromJson(const {'Id': 'a', 'Name': 'Nouveau nom'})
              .toJson());
      expect(lean['People'], isEmpty);
      final known = <String, dynamic>{
        'Id': 'a',
        'Name': 'Ancien nom',
        'People': [
          {'Name': 'Jo', 'Id': 'p'}
        ],
        'Genres': ['Drama'],
        'GenreItems': [
          {'Name': 'Drama', 'Id': 'g'}
        ],
        'Studios': [
          {'Name': 'S', 'Id': 's'}
        ],
        'Tags': ['mer'],
      };
      final result = (await sync([
        known
      ], {
        'léger': [lean]
      }))
          .single;
      expect(result['Name'], 'Nouveau nom');
      for (final key in ['People', 'Genres', 'GenreItems', 'Studios', 'Tags']) {
        expect(result[key], known[key], reason: key);
      }
    });

    test('ajout, modification, suppression et état vu', () async {
      final result = await sync([
        {
          'Id': 'a',
          'Genres': ['Drama']
        },
        {
          'Id': 'b',
          'Genres': ['Drama']
        },
        {
          'Id': 'c',
          'Genres': ['Drama']
        },
      ], {
        'léger': [
          {'Id': 'd'},
          {
            'Id': 'b',
            'UserData': {'Played': true}
          },
          {'Id': 'c'},
        ],
        'modifiés': [
          {
            'Id': 'c',
            'Genres': ['Comedy']
          }
        ],
        'ajouts': [
          {
            'Id': 'd',
            'Genres': ['Horror']
          }
        ],
      });
      expect(result, [
        {
          'Id': 'd',
          'Genres': ['Horror']
        },
        {
          'Id': 'b',
          'Genres': ['Drama'],
          'UserData': {'Played': true}
        },
        {
          'Id': 'c',
          'Genres': ['Comedy']
        },
      ]);
    });

    test('un titre sans métadonnées fait échouer la synchro', () {
      expect(
          sync([], {
            'léger': [
              {'Id': 'a'}
            ]
          }),
          throwsStateError);
    });

    test('un index illisible est refusé', () {
      expect(() => decodeLibraryIndex('{}'), throwsFormatException);
      expect(() => decodeLibraryIndex('[{"Id":"a"},{"Id":"a"}]'),
          throwsFormatException);
    });

    test('les personnes sont allégées', () {
      expect(
          compactLibraryItem({
            'Id': 'a',
            'People': [
              {'Name': 'X', 'Type': 'Actor', 'ImageBlurHashes': {}}
            ]
          }),
          {
            'Id': 'a',
            'People': [
              {'Name': 'X', 'Type': 'Actor'}
            ]
          });
    });
  });

  group('libraryIndexProvider', () {
    late FakeLibrary library;
    late ProviderContainer container;
    late List<List<String>> published;

    Future<void> settle(int calls) async {
      for (var i = 0; i < 200 && library.calls.length < calls; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }

    setUp(() {
      library = FakeLibrary();
      container = ProviderContainer(overrides: [
        userProvider.overrideWith(Profile.new),
        jellyApiProvider.overrideWith(() => Api(library)),
        appDatabaseProvider
            .overrideWith((ref) => AppDatabase(ref, NativeDatabase.memory())),
      ]);
      addTearDown(container.dispose);
      final db = container.read(appDatabaseProvider);
      addTearDown(db.close);
      published = [];
      final subscription = container.listen<AsyncValue<List<ItemBaseModel>>>(
          libraryIndexProvider, (_, next) {
        // Un rafraîchissement garde l'ancienne valeur, marquée en cours.
        if (next case AsyncData(:final value) when !next.isLoading) {
          published.add([for (final item in value) item.id]);
        }
      });
      addTearDown(subscription.close);
    });

    Future<void> relaunch() async {
      published.clear();
      library.calls.clear();
      container.invalidate(libraryIndexProvider);
    }

    test('premier lancement : chargement complet', () async {
      await settle(1);
      expect(library.calls, ['complet']);
      expect(published, [
        ['a', 'b']
      ]);
    });

    test('rien n\'a changé : l\'index du disque, une seule publication',
        () async {
      await settle(1);
      await relaunch();
      await settle(2);
      expect(library.calls, ['léger', 'modifiés']);
      expect(published, [
        ['a', 'b']
      ]);
    });

    test('la bibliothèque a changé : l\'index, puis la version à jour',
        () async {
      await settle(1);
      library
        ..films = [film('b'), film('c')]
        ..played.add('b');
      await relaunch();
      await settle(3);
      expect(library.calls, ['léger', 'modifiés', 'ajouts']);
      expect(published, [
        ['a', 'b'],
        ['b', 'c']
      ]);
      expect((await container.read(unwatchedLibraryProvider.future)).single.id,
          'c');
      expect((await container.read(playedItemsProvider.future)).single.id, 'b');
    });

    test('titre marqué vu : appliqué tout de suite, puis confirmé', () async {
      final unwatched = container.listen(unwatchedLibraryProvider, (_, __) {});
      addTearDown(unwatched.close);
      await settle(1);
      library.calls.clear();
      // Le serveur n'a pas encore répondu à la synchro : seul le marquage
      // local fait foi.
      container.read(libraryPlayedOverridesProvider.notifier).state = {
        'a': true
      };
      await Future<void>.delayed(Duration.zero);
      expect([for (final i in unwatched.read().requireValue) i.id], ['b']);
      final played = await container.read(playedItemsProvider.future);
      expect(played.single.id, 'a');
      expect(played.single.userData.played, isTrue);

      library.played.add('a');
      container.read(libraryIndexRefreshProvider.notifier).state++;
      await settle(2);
      expect(container.read(libraryPlayedOverridesProvider), isEmpty);
      expect([for (final i in unwatched.read().requireValue) i.id], ['b']);
    });

    test('saison marquée : affichée tout de suite, une seule synchro',
        () async {
      await settle(1);
      library.calls.clear();
      var syncs = 0;
      container.listen(libraryIndexRefreshProvider, (_, __) => syncs++);
      final marker = Provider((ref) => ref);
      final ref = container.read(marker);
      fakeAsync((async) {
        for (var i = 0; i < 24; i++) {
          noteLibraryPlayed(ref, 'episode$i', played: true);
          async.elapse(const Duration(seconds: 1));
        }
        expect(container.read(libraryPlayedOverridesProvider), hasLength(24));
        expect(syncs, 0);
        async.elapse(libraryMarkQuiet);
        expect(syncs, 1);
        async.elapse(const Duration(minutes: 5));
        expect(syncs, 1);
      });
    });

    test('synchro remplacée : elle ne demande pas la suite', () async {
      await settle(1);
      library.calls.clear();
      for (var i = 0; i < 10; i++) {
        container.read(libraryIndexRefreshProvider.notifier).state++;
        await container.pump();
      }
      await settle(2);
      expect(library.calls.where((call) => call == 'modifiés'), hasLength(1));
    });

    test('relance sans changement : la même liste, rien à recalculer',
        () async {
      await settle(1);
      final first = container.read(libraryIndexProvider).requireValue;
      library.calls.clear();
      container.read(libraryIndexRefreshProvider.notifier).state++;
      await settle(2);
      expect(library.calls, ['léger', 'modifiés']);
      expect(
          identical(container.read(libraryIndexProvider).requireValue, first),
          isTrue);
    });

    test('synchro confirmée : la version du serveur, jamais l\'index seul',
        () async {
      final confirmed = FutureProvider.autoDispose(syncedLibrary);
      await settle(1);
      library.films = [film('b'), film('c')];
      await relaunch();
      await Future<void>.delayed(Duration.zero);
      final items = await container.read(confirmed.future);
      expect([for (final item in items) item.id], ['b', 'c']);

      library.fail = true;
      await relaunch();
      await Future<void>.delayed(Duration.zero);
      container.invalidate(confirmed);
      await expectLater(container.read(confirmed.future), throwsStateError);
    });

    test('inventaire tronqué : refusé, l\'index précédent est gardé', () async {
      await settle(1);
      library.truncated = true;
      await relaunch();
      await settle(1);
      expect(published, [
        ['a', 'b']
      ]);
    });

    test('cache vidé : la bibliothèque est rechargée en entier', () async {
      await settle(1);
      library.calls.clear();
      await clearLibraryIndex(container.read);
      await settle(1);
      expect(library.calls, ['complet']);
    });

    test('index effacé pendant l\'encodage : pas réécrit', () async {
      await settle(1);
      library.films = [
        for (var i = 0; i < libraryEncodeSlice * 6; i++) film('$i')
      ];
      // L'aperçu de ce chargement paraît juste avant l'encodage.
      final encoding = Completer<void>();
      container.listen(unwatchedLibraryFirstPageProvider, (_, next) {
        if (next?.length == library.films.length && !encoding.isCompleted) {
          encoding.complete();
        }
      });
      await clearLibraryIndex(container.read);
      await encoding.future.timeout(const Duration(seconds: 5));
      library.fail = true;
      await clearLibraryIndex(container.read);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final db = container.read(appDatabaseProvider);
      expect(await db.select(db.discoveryCacheEntries).get(), isEmpty);
    });

    test('serveur injoignable : l\'index du disque reste', () async {
      await settle(1);
      library.fail = true;
      await relaunch();
      await settle(1);
      expect(published, [
        ['a', 'b']
      ]);
      expect(container.read(libraryIndexProvider).hasError, isFalse);
    });
  });
}
