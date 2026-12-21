import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/plex/plex_client.dart';

import 'plex_support.dart';

const sections = {
  'Directory': [
    {'key': '6', 'type': 'movie', 'title': 'Films'},
    {'key': '2', 'type': 'show', 'title': 'Séries'},
    {'key': '3', 'type': 'artist', 'title': 'Musique'},
    {'key': '4', 'type': 'photo', 'title': 'Photos'},
  ]
};

const films = '/library/sections/6/all';
const shows = '/library/sections/2/all';

Map<String, dynamic> title(int id, String type,
        [Map<String, dynamic> more = const {}]) =>
    {'ratingKey': '$id', 'type': type, 'title': 'Titre $id', ...more};

void main() {
  late List<http.Request> sent;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sent = [];
  });

  /// Des titres rendus pour `/library/metadata/1,2,3`.
  Map<String, Object> whole(Iterable<int> ids, String type,
          {Set<int> gone = const {}}) =>
      {
        '/library/metadata/${ids.join(',')}': {
          'Metadata': [
            // Plex ne garde pas l'ordre demandé.
            for (final id in ids.toList().reversed)
              if (!gone.contains(id)) title(id, type)
          ]
        }
      };

  Future<BaseItemDtoQueryResult> items(Map<String, Object> answers,
      Future<dynamic> Function(JellyfinOpenApi api) ask) async {
    final api =
        await plexApi({'/library/sections/all': sections, ...answers}, sent);
    return (await ask(api)).body as BaseItemDtoQueryResult;
  }

  List<String> ids(BaseItemDtoQueryResult result) =>
      [for (final item in result.items!) item.id!];

  /// Ce que Plex reçoit pour une bibliothèque de films.
  Future<Map<String, String>> asked(
      Future<dynamic> Function(JellyfinOpenApi api) ask) async {
    await items({
      films: {'Metadata': []}
    }, ask);
    return sent.lastWhere((r) => r.url.path == films).url.queryParameters;
  }

  group('bibliothèques', () {
    test('seules celles de films et de séries sont des vues', () async {
      final views = await items({}, (api) => api.userViewsGet(userId: 'u'));
      expect(ids(views), ['section-6', 'section-2']);
      expect(views.items!.map((v) => v.collectionType),
          [CollectionType.movies, CollectionType.tvshows]);
    });

    test('section-6 liste la bibliothèque, 6 liste les enfants du titre 6',
        () async {
      final answers = {
        films: {
          'Metadata': [title(1, 'movie')]
        },
        '/library/metadata/6': {
          'Metadata': [title(6, 'season')]
        },
        '/library/metadata/6/children': {
          'Metadata': [title(60, 'episode')]
        },
      };
      final library = await items(answers,
          (api) => api.usersUserIdItemsGet(userId: 'u', parentId: 'section-6'));
      expect(ids(library), ['1']);
      expect(library.items!.single.parentId, 'section-6');
      expect(
          ids(await items(answers,
              (api) => api.usersUserIdItemsGet(userId: 'u', parentId: '6'))),
          ['60']);
    });

    test('une bibliothèque disparue rend 404', () async {
      final api = await plexApi({'/library/sections/all': sections}, sent);
      expect(
          (await api.usersUserIdItemsGet(userId: 'u', parentId: 'section-9'))
              .statusCode,
          404);
    });
  });

  group('filtres', () {
    const movies = [BaseItemKind.movie];

    test('chacun dans les mots de Plex', () async {
      final query = await asked((api) => api.usersUserIdItemsGet(
          userId: 'u',
          includeItemTypes: movies,
          genres: ['Comédie'],
          years: [2020, 2021],
          studioIds: ['studio-Un, Deux & Cie', 'studio-Trois'],
          officialRatings: ['PG-13'],
          minCommunityRating: 7,
          minDateLastSaved: DateTime.utc(2026, 1, 1),
          searchTerm: 'mer'));
      expect(query['type'], '1');
      expect(query['genre']!.split(','), containsAll(['Comédie', 'comedy']));
      expect(query['year'], '2020,2021');
      // Une virgule dans un nom ne sépare pas deux studios.
      expect(query['studio'], 'Un%2C%20Deux%20%26%20Cie,Trois');
      expect(query['contentRating'], 'PG-13');
      expect(query['audienceRating>'], '7');
      expect(query['updatedAt>'], '1767225600');
      expect(query['title'], 'mer');
      expect(query['includeGuids'], '1');
    });

    test('vu, non vu, en cours', () async {
      Future<Map<String, String>> with_(
              {List<ItemFilter>? filters, bool? played}) =>
          asked((api) => api.usersUserIdItemsGet(
              userId: 'u',
              includeItemTypes: movies,
              filters: filters,
              isPlayed: played));
      expect((await with_(played: true))['unwatched'], '0');
      expect((await with_(played: false))['unwatched'], '1');
      expect((await with_(filters: [ItemFilter.isplayed]))['unwatched'], '0');
      expect((await with_(filters: [ItemFilter.isunplayed]))['unwatched'], '1');
      expect(
          (await with_(filters: [ItemFilter.isresumable]))['inProgress'], '1');
      final both =
          await with_(filters: [ItemFilter.isplayed, ItemFilter.isunplayed]);
      expect(both.containsKey('unwatched'), isFalse);
    });

    test('un genre ou un studio ouvert comme un dossier', () async {
      expect(
          (await asked((api) => api.usersUserIdItemsGet(
              userId: 'u',
              parentId: 'genre-Drame',
              includeItemTypes: movies)))['genre'],
          contains('Drame'));
      expect(
          (await asked((api) => api.usersUserIdItemsGet(
              userId: 'u',
              parentId: 'studio-Trois',
              includeItemTypes: movies)))['studio'],
          'Trois');
    });

    test('ce que Plex ne sait pas faire échoue, jamais une liste fausse',
        () async {
      final api = await plexApi({'/library/sections/all': sections}, sent);
      for (final ask in [
        () => api.usersUserIdItemsGet(userId: 'u', isFavorite: true),
        () => api.usersUserIdItemsGet(userId: 'u', tags: ['a']),
        () => api.usersUserIdItemsGet(userId: 'u', isMissing: true),
        () => api
            .usersUserIdItemsGet(userId: 'u', filters: [ItemFilter.isfavorite]),
        () => api.usersUserIdItemsGet(
            userId: 'u', includeItemTypes: [BaseItemKind.playlist]),
        () => api.usersUserIdItemsGet(userId: 'u', hasSubtitles: true),
        () =>
            api.usersUserIdItemsGet(userId: 'u', sortBy: [ItemSortBy.airtime]),
      ]) {
        await expectLater(ask(), throwsA(isA<PlexUnsupported>()));
      }
      expect(sent.map((r) => r.url.path).toSet(), {'/library/sections/all'});
    });
  });

  test('chaque tri dans les mots de Plex', () async {
    const sorts = {
      ItemSortBy.sortname: 'titleSort',
      ItemSortBy.datecreated: 'addedAt',
      ItemSortBy.datelastcontentadded: 'addedAt',
      ItemSortBy.premieredate: 'originallyAvailableAt',
      ItemSortBy.productionyear: 'year',
      ItemSortBy.communityrating: 'audienceRating',
      ItemSortBy.criticrating: 'rating',
      ItemSortBy.dateplayed: 'lastViewedAt',
      ItemSortBy.playcount: 'viewCount',
      ItemSortBy.runtime: 'duration',
      ItemSortBy.officialrating: 'contentRating',
      ItemSortBy.random: 'random',
    };
    for (final MapEntry(:key, :value) in sorts.entries) {
      final query = await asked((api) => api.usersUserIdItemsGet(
          userId: 'u', includeItemTypes: [BaseItemKind.movie], sortBy: [key]));
      expect(query['sort'], value);
    }
    final query = await asked(
        (api) => api.usersUserIdItemsGet(userId: 'u', includeItemTypes: [
              BaseItemKind.movie
            ], sortBy: [
              ItemSortBy.isfolder,
              ItemSortBy.isfavoriteorliked,
              ItemSortBy.premieredate,
              ItemSortBy.sortname,
              ItemSortBy.name
            ], sortOrder: [
              SortOrder.descending
            ]));
    // Un seul ordre vaut pour tous.
    expect(query['sort'], 'originallyAvailableAt:desc,titleSort:desc');
  });

  group('pages', () {
    final answers = <String, Object>{
      films: {
        'Metadata': [
          for (var i = 0; i < 5; i++)
            title(100 + i, 'movie', {'addedAt': 50 - i * 10})
        ]
      },
      shows: {
        'Metadata': [
          for (var i = 0; i < 3; i++)
            title(200 + i, 'show', {'addedAt': 45 - i * 10})
        ]
      },
    };
    const both = [BaseItemKind.movie, BaseItemKind.series];

    test('sans tri : une bibliothèque après l’autre', () async {
      final seen = <String>[];
      for (var start = 0; start < 10; start += 3) {
        final part = await items(
            answers,
            (api) => api.usersUserIdItemsGet(
                userId: 'u',
                includeItemTypes: both,
                startIndex: start,
                limit: 3));
        expect(part.totalRecordCount, 8);
        seen.addAll(ids(part));
      }
      expect(seen, ['100', '101', '102', '103', '104', '200', '201', '202']);
    });

    test('triés par date : ordre commun, sans trou ni doublon', () async {
      final seen = <String>[];
      for (var start = 0; start < 9; start += 3) {
        final part = await items(
            answers,
            (api) => api.usersUserIdItemsGet(
                userId: 'u',
                includeItemTypes: both,
                sortBy: [ItemSortBy.datecreated],
                sortOrder: [SortOrder.descending],
                startIndex: start,
                limit: 3));
        expect(part.totalRecordCount, 8);
        seen.addAll(ids(part));
      }
      expect(seen, ['100', '200', '101', '201', '102', '202', '103', '104']);
    });

    test('au hasard : des deux, sans doublon', () async {
      final part = await items(
          answers,
          (api) => api.usersUserIdItemsGet(
              userId: 'u',
              includeItemTypes: both,
              sortBy: [ItemSortBy.random],
              limit: 6));
      expect(ids(part).toSet(), hasLength(6));
      expect(ids(part).any((id) => id.startsWith('2')), isTrue);
    });

    test('page trop loin, et bibliothèque vide', () async {
      final far = await items(
          answers,
          (api) => api.usersUserIdItemsGet(
              userId: 'u', parentId: 'section-6', startIndex: 50, limit: 5));
      expect(far.items, isEmpty);
      expect(far.totalRecordCount, 5);
      final empty = await items({
        films: {'size': 0}
      }, (api) => api.usersUserIdItemsGet(userId: 'u', parentId: 'section-6'));
      expect(empty.items, isEmpty);
      expect(empty.totalRecordCount, 0);
    });

    test('limit 0 : le compte seul', () async {
      final count = await items(
          answers,
          (api) => api.usersUserIdItemsGet(
              userId: 'u', includeItemTypes: both, limit: 0));
      expect(count.items, isEmpty);
      expect(count.totalRecordCount, 8);
    });

    test('sans limite : la bibliothèque entière, en plusieurs fois', () async {
      final all = await items({
        films: {
          'Metadata': [for (var i = 0; i < 1100; i++) title(i, 'movie')]
        }
      }, (api) => api.usersUserIdItemsGet(userId: 'u', parentId: 'section-6'));
      expect(ids(all).toSet(), hasLength(1100));
      expect(sent.where((r) => r.url.path == films), hasLength(3));
    });
  });

  group('par identifiants', () {
    test('un titre disparu manque, les autres gardent l’ordre demandé',
        () async {
      final found = await items(whole([3, 1, 2], 'movie', gone: {1}),
          (api) => api.usersUserIdItemsGet(userId: 'u', ids: ['3', '1', '2']));
      expect(ids(found), ['3', '2']);
    });

    test('tous disparus : liste vide', () async {
      final found = await items(
          {}, (api) => api.usersUserIdItemsGet(userId: 'u', ids: ['8', '9']));
      expect(found.items, isEmpty);
    });

    test('par paquets de 50', () async {
      final wanted = [for (var i = 1; i <= 120; i++) i];
      final found = await items(
          {
            ...whole(wanted.sublist(0, 50), 'movie'),
            ...whole(wanted.sublist(50, 100), 'movie'),
            ...whole(wanted.sublist(100), 'movie'),
          },
          (api) => api.usersUserIdItemsGet(
              userId: 'u', ids: [for (final id in wanted) '$id']));
      expect(ids(found), [for (final id in wanted) '$id']);
    });

    test('non vus seulement : filtré ici', () async {
      final found = await items(
          {
            '/library/metadata/1,2': {
              'Metadata': [
                title(1, 'movie', {'viewCount': 1}),
                title(2, 'movie')
              ]
            }
          },
          (api) => api.usersUserIdItemsGet(
              userId: 'u', ids: ['1', '2'], isPlayed: false));
      expect(ids(found), ['2']);
    });

    test('une bibliothèque ou un genre aussi', () async {
      final found = await items(
          {},
          (api) => api.usersUserIdItemsGet(
              userId: 'u', ids: ['section-2', 'genre-Drame']));
      expect(found.items!.map((i) => i.name), ['Séries', 'Drame']);
    });
  });

  group('fiches entières', () {
    test('les personnes demandées : chaque titre relu', () async {
      final found = await items(
          {
            films: {
              'Metadata': [title(1, 'movie'), title(2, 'movie')]
            },
            '/library/metadata/1,2': {
              'Metadata': [
                for (final id in [1, 2])
                  title(id, 'movie', {
                    'Role': [
                      {'tag': 'Jo', 'tagKey': 'k$id'}
                    ]
                  })
              ]
            },
          },
          (api) => api.usersUserIdItemsGet(
              userId: 'u', parentId: 'section-6', fields: [ItemFields.people]));
      expect(found.items!.map((i) => i.people!.single.id),
          ['person-k1', 'person-k2']);
      expect(found.items!.first.mediaSources, isEmpty);
      expect(found.totalRecordCount, 2);
    });

    test('sans elles, une seule demande', () async {
      await items(
          {
            films: {
              'Metadata': [title(1, 'movie')]
            }
          },
          (api) => api.usersUserIdItemsGet(
              userId: 'u', parentId: 'section-6', fields: [ItemFields.genres]));
      expect(sent.map((r) => r.url.path), ['/library/sections/all', films]);
    });

    test('une fiche porte ses fichiers, et demande ses chapitres', () async {
      final api = await plexApi({
        '/library/metadata/1': {
          'Metadata': [
            title(1, 'movie', {
              'Media': [
                {'id': 5, 'Part': []}
              ]
            })
          ]
        }
      }, sent);
      final film = (await api.itemsItemIdGet(userId: 'u', itemId: '1')).body!;
      expect(film.mediaSources!.single.id, '5');
      expect(sent.single.url.queryParameters['includeChapters'], '1');
    });

    test('un titre inconnu demandé seul rend 404', () async {
      final api = await plexApi({}, sent);
      expect((await api.itemsItemIdGet(itemId: '9')).statusCode, 404);
      expect((await api.itemsItemIdGet(itemId: 'zz')).statusCode, 404);
    });
  });

  group('ce que contient un titre', () {
    final answers = <String, Object>{
      '/library/metadata/20': {
        'Metadata': [title(20, 'show')]
      },
      '/library/metadata/20/children': {
        'Metadata': [title(21, 'season')]
      },
      '/library/metadata/20/allLeaves': {
        'Metadata': [title(22, 'episode'), title(23, 'episode')]
      },
      '/library/metadata/30': {
        'Metadata': [title(30, 'collection')]
      },
      '/library/collections/30/children': {
        'Metadata': [
          title(1, 'movie', {'year': 2001}),
          title(2, 'movie', {'year': 1999}),
        ]
      },
    };

    test('une série : ses saisons, ou ses épisodes si on les demande',
        () async {
      expect(
          ids(await items(answers,
              (api) => api.usersUserIdItemsGet(userId: 'u', parentId: '20'))),
          ['21']);
      expect(
          ids(await items(
              answers,
              (api) => api.usersUserIdItemsGet(
                  userId: 'u',
                  parentId: '20',
                  recursive: true,
                  includeItemTypes: [BaseItemKind.episode]))),
          ['22', '23']);
    });

    test('une collection, triée ici', () async {
      final found = await items(
          answers,
          (api) => api.usersUserIdItemsGet(
              userId: 'u',
              parentId: '30',
              sortBy: [ItemSortBy.productionyear]));
      expect(ids(found), ['2', '1']);
    });

    test('les collections de toutes les bibliothèques', () async {
      final found = await items(
          {
            '/library/sections/6/collections': {
              'Metadata': [title(30, 'collection')]
            },
            '/library/sections/2/collections': {
              'Metadata': [title(31, 'collection')]
            },
          },
          (api) => api.usersUserIdItemsGet(
              userId: 'u', includeItemTypes: [BaseItemKind.boxset]));
      expect(ids(found), ['30', '31']);
      expect(found.items!.first.type, BaseItemKind.boxset);
    });
  });
}
