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
  ]
};

Map<String, dynamic> title(int id, String type,
        [Map<String, dynamic> more = const {}]) =>
    {'ratingKey': '$id', 'type': type, 'title': 'Titre $id', ...more};

Map<String, dynamic> episode(int id,
        {int season = 1,
        int number = 1,
        int show = 20,
        Map<String, dynamic> more = const {}}) =>
    title(id, 'episode', {
      'index': number,
      'parentIndex': season,
      'parentRatingKey': '${show + season}',
      'grandparentRatingKey': '$show',
      'librarySectionID': 2,
      ...more
    });

void main() {
  late List<http.Request> sent;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sent = [];
  });

  Future<JellyfinOpenApi> open(Map<String, Object> answers) =>
      plexApi({'/library/sections/all': sections, ...answers}, sent);
  List<String> ids(List<BaseItemDto>? items) =>
      [for (final item in items!) item.id!];
  List<String> names(List<BaseItemDto>? items) =>
      [for (final item in items!) item.name!];

  group('une série', () {
    final leaves = <String, Object>{
      '/library/metadata/20/allLeaves': {
        'Metadata': [
          episode(1, season: 0),
          episode(2, number: 1),
          episode(3, number: 2),
          episode(4, season: 2, number: 1),
          episode(5, season: 2, number: 2),
        ]
      },
      '/library/metadata/22/children': {
        'Metadata': [
          episode(4, season: 2, number: 1),
          episode(5, season: 2, number: 2)
        ]
      },
    };

    test('ses saisons, sans l’entrée « tous les épisodes »', () async {
      final api = await open({
        '/library/metadata/20/children': {
          'Metadata': [
            {'title': 'Tous les épisodes', 'key': '/x'},
            title(21, 'season', {'index': 1, 'leafCount': 2}),
          ]
        }
      });
      final seasons = (await api.showsSeriesIdSeasonsGet(seriesId: '20')).body!;
      expect(ids(seasons.items), ['21']);
      expect(seasons.items!.single.indexNumber, 1);
    });

    test('ses épisodes, tous ou d’une saison', () async {
      final api = await open(leaves);
      Future<List<String>> ask({int? season, String? seasonId}) async =>
          ids((await api.showsSeriesIdEpisodesGet(
                  seriesId: '20', season: season, seasonId: seasonId))
              .body!
              .items);
      expect(await ask(), ['1', '2', '3', '4', '5']);
      expect(await ask(season: 0), ['1']);
      expect(await ask(season: 2), ['4', '5']);
      expect(await ask(seasonId: '22'), ['4', '5']);
    });

    test('par pages, avec le total', () async {
      final api = await open(leaves);
      final page = (await api.showsSeriesIdEpisodesGet(
              seriesId: '20', startIndex: 3, limit: 5))
          .body!;
      expect(ids(page.items), ['4', '5']);
      expect(page.totalRecordCount, 5);
    });

    test('adjacentTo rend l’épisode d’avant et d’après, d’une saison à l’autre',
        () async {
      final api = await open(leaves);
      Future<List<String>> around(String id) async => ids(
          (await api.showsSeriesIdEpisodesGet(seriesId: '20', adjacentTo: id))
              .body!
              .items);
      expect(await around('3'), ['2', '3', '4']);
      expect(await around('1'), ['1', '2']);
      expect(await around('5'), ['4', '5']);
      expect(await around('99'), isEmpty);
    });

    test('des épisodes manquants : Plex ne les connaît pas', () async {
      final api = await open(leaves);
      await expectLater(
          api.showsSeriesIdEpisodesGet(seriesId: '20', isMissing: true),
          throwsA(isA<PlexUnsupported>()));
    });
  });

  test('un épisode en cours est dans « reprendre », pas dans « à suivre »',
      () async {
    final started = episode(1, more: {'viewOffset': 5000, 'lastViewedAt': 10});
    final api = await open({
      '/library/onDeck': {
        'Metadata': [
          started,
          episode(2, number: 2),
          title(9, 'movie', {'librarySectionID': 6})
        ]
      },
      '/library/sections/2/all': {
        'Metadata': [started]
      },
      '/library/sections/6/all': {
        'Metadata': [
          title(9, 'movie', {'viewOffset': 5000, 'lastViewedAt': 20})
        ]
      },
    });
    final resume = (await api.userItemsResumeGet(limit: 10)).body!;
    // Le dernier regardé d'abord, films et épisodes mêlés.
    expect(ids(resume.items), ['9', '1']);
    for (final request
        in sent.where((r) => r.url.path.endsWith('/all')).skip(1)) {
      expect(request.url.queryParameters['inProgress'], '1');
      expect(request.url.queryParameters['sort'], 'lastViewedAt:desc');
    }
    expect(ids((await api.showsNextUpGet()).body!.items), ['2']);
    expect(ids((await api.showsNextUpGet(parentId: 'section-2')).body!.items),
        ['2']);
    expect(ids((await api.showsNextUpGet(parentId: 'section-6')).body!.items),
        isEmpty);
  });

  test('« à suivre » du serveur vide : liste vide, sans erreur', () async {
    final api = await open({
      '/library/onDeck': {'size': 0}
    });
    final next = await api.showsNextUpGet();
    expect(next.isSuccessful, isTrue);
    expect(next.body!.items, isEmpty);
  });

  test('reprendre de la musique : rien, sans rien demander', () async {
    final api = await open({});
    expect(
        (await api.userItemsResumeGet(mediaTypes: [MediaType.audio]))
            .body!
            .items,
        isEmpty);
    expect(sent, isEmpty);
  });

  group('ajouts récents', () {
    test('trois épisodes d’une série : une seule carte', () async {
      final api = await open({
        '/library/sections/2/all': {
          'Metadata': [
            episode(3, number: 3, more: {'addedAt': 90}),
            episode(8, show: 30, more: {'addedAt': 80}),
            episode(2, number: 2, more: {'addedAt': 70}),
            episode(1, more: {'addedAt': 60}),
          ]
        },
        '/library/metadata/20': {
          'Metadata': [title(20, 'show')]
        },
      });
      final latest = (await api.usersUserIdItemsLatestGet(
              userId: 'u', parentId: 'section-2'))
          .body!;
      expect(ids(latest), ['20', '8']);
      expect(latest.map((i) => i.type),
          [BaseItemKind.series, BaseItemKind.episode]);
    });

    test('films et séries ensemble, du plus récent', () async {
      final api = await open({
        '/library/sections/6/all': {
          'Metadata': [
            title(1, 'movie', {'addedAt': 85}),
            title(2, 'movie', {'addedAt': 10})
          ]
        },
        '/library/sections/2/all': {
          'Metadata': [
            episode(8, more: {'addedAt': 90})
          ]
        },
      });
      final latest =
          (await api.usersUserIdItemsLatestGet(userId: 'u', limit: 2)).body!;
      expect(ids(latest), ['8', '1']);
    });
  });

  test('titres proches, dans la limite demandée', () async {
    final api = await open({
      '/library/metadata/1/similar': {
        'Metadata': [for (var i = 2; i < 9; i++) title(i, 'movie')]
      }
    });
    final similar =
        (await api.itemsItemIdSimilarGet(itemId: '1', limit: 3)).body!;
    expect(ids(similar.items), ['2', '3', '4']);
  });

  test('les bonus portent leur sorte', () async {
    final api = await open({
      '/library/metadata/1/extras': {
        'Metadata': [
          title(5, 'clip', {'subtype': 'trailer'}),
          title(6, 'clip', {'subtype': 'behindTheScenes'}),
        ]
      }
    });
    final extras = (await api.itemsItemIdSpecialFeaturesGet(itemId: '1')).body!;
    expect(extras.map((e) => e.extraType),
        [ExtraType.trailer, ExtraType.behindthescenes]);
  });

  group('genres, studios et années', () {
    final lists = <String, Object>{
      '/library/sections/6/genre': {
        'Directory': [
          {'key': '1', 'title': 'Drame'},
          {'key': '2', 'title': 'Comedy'},
          {'key': '3', 'title': 'Comédie'},
        ]
      },
      '/library/sections/2/genre': {
        'Directory': [
          {'key': '1', 'title': 'Drama'},
          {'key': '4', 'title': 'Suspense'},
        ]
      },
      '/library/sections/6/studio': {
        'Directory': [
          {'key': 'Deux%20Mers', 'title': 'Deux Mers'},
          {'key': 'Aube', 'title': 'Aube'},
        ]
      },
      '/library/sections/2/studio': {
        'Directory': [
          {'key': 'Aube', 'title': 'Aube'},
        ]
      },
      '/library/sections/6/year': {
        'Directory': [
          {'key': '2020', 'title': '2020'},
          {'key': '1999', 'title': '1999'},
        ]
      },
    };

    test('un genre écrit de deux façons n’apparaît qu’une fois', () async {
      final api = await open(lists);
      expect(names((await api.genresGet()).body!.items),
          ['Comédie', 'Drame', 'Suspense']);
      expect(names((await api.genresGet(parentId: 'section-2')).body!.items),
          ['Drame', 'Suspense']);
      expect(
          names((await api.genresGet(includeItemTypes: [BaseItemKind.movie]))
              .body!
              .items),
          ['Comédie', 'Drame']);
    });

    test('studios et années', () async {
      final api = await open(lists);
      expect(
          names((await api.studiosGet()).body!.items), ['Aube', 'Deux Mers']);
      final found = (await api.studiosGet(searchTerm: 'mers')).body!.items!;
      expect(found.single.id, 'studio-Deux Mers');
      // Les filtres de la bibliothèque demandent aussi `recursive`.
      expect(
          names((await api.yearsGet(parentId: 'section-6', recursive: true))
              .body!
              .items),
          ['1999', '2020']);
    });

    test('dans une série ou une collection, rien à filtrer', () async {
      final api = await open(lists);
      expect((await api.genresGet(parentId: '20')).body!.items, isEmpty);
      final filters = (await api.itemsFilters2Get(parentId: 'section-6')).body!;
      expect(filters.tags, isEmpty);
      expect(filters.genres!.map((g) => g.name), ['Comédie', 'Drame']);
    });
  });

  group('les personnes', () {
    final answers = <String, Object>{
      '/library/people/aaa': {
        'Directory': [
          {'id': 1, 'tag': 'Jo Martin', 'tagKey': 'aaa', 'thumb': 'https://p'}
        ]
      },
      '/library/people/aaa/media': {
        'Metadata': [
          title(1, 'movie', {'originallyAvailableAt': '2001-01-01'}),
          title(2, 'movie', {'originallyAvailableAt': '2010-01-01'}),
          title(3, 'show'),
          // Joué et réalisé.
          title(1, 'movie', {'originallyAvailableAt': '2001-01-01'}),
        ]
      },
      '/hubs/search': {
        'Hub': [
          {
            'type': 'movie',
            'Metadata': [title(1, 'movie')]
          },
          {
            'type': 'actor',
            'Directory': [
              {'id': 1, 'tag': 'Jo Martin', 'tagKey': 'aaa'},
              {'id': 2, 'tag': 'Jo Martinez', 'tagKey': 'ccc'},
            ]
          },
          {
            'type': 'director',
            'Directory': [
              {'id': 9, 'tag': 'Jo Martin', 'tagKey': 'aaa'}
            ]
          },
        ]
      },
      '/library/sections/6/director': {
        'Directory': [
          {'key': '9', 'title': 'Ana Roy'}
        ]
      },
    };

    test('la page d’une personne réunit ses films, sans doublon', () async {
      final api = await open(answers);
      final person = (await api.itemsItemIdGet(itemId: 'person-aaa')).body!;
      expect(person.name, 'Jo Martin');
      expect(person.type, BaseItemKind.person);
      final films = (await api.usersUserIdItemsGet(
              userId: 'u',
              personIds: ['person-aaa'],
              includeItemTypes: [BaseItemKind.movie],
              sortBy: [ItemSortBy.premieredate],
              sortOrder: [SortOrder.descending],
              limit: 25))
          .body!;
      expect(ids(films.items), ['2', '1']);
    });

    test('par leur nom', () async {
      final api = await open(answers);
      expect(
          (await api.personsNameGet(name: 'jo martin')).body!.id, 'person-aaa');
      expect((await api.personsNameGet(name: 'Personne')).statusCode, 404);
      expect(names((await api.personsGet(searchTerm: 'Jo')).body!.items),
          ['Jo Martin', 'Jo Martinez']);
    });

    test('les réalisateurs d’une bibliothèque', () async {
      final api = await open({
        ...answers,
        '/library/sections/2/director': {'size': 0}
      });
      final people =
          (await api.personsGet(personTypes: ['Director'], limit: 200)).body!;
      expect(ids(people.items), ['person-9']);
    });
  });

  test('les langues des réglages de lecture', () async {
    final cultures = (await (await open({})).localizationCulturesGet()).body!;
    expect(cultures.map((c) => c.threeLetterISOLanguageName),
        containsAll(['fra', 'eng', 'jpn']));
  });
}
