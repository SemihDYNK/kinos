import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_editing.dart';
import 'package:kinos/util/jellyfin_extension.dart';

import 'plex_support.dart';

const film = {
  'ratingKey': '10',
  'type': 'movie',
  'title': 'Le Phare',
  'originalTitle': 'The Lighthouse',
  'summary': 'Deux gardiens.',
  'contentRating': 'R',
  'studio': 'Studio Un',
  'originallyAvailableAt': '2020-02-01',
  'addedAt': 1700000000,
  'librarySectionID': 6,
  'thumb': '/library/metadata/10/thumb/1',
  'art': '/library/metadata/10/art/1',
  'Genre': [
    {'tag': 'Comedy'},
    {'tag': 'Comédie'},
    {'tag': 'Drame'},
  ],
};
const show = {
  'ratingKey': '20',
  'type': 'show',
  'title': 'La Série',
  'librarySectionID': 2,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<http.Request> sent;
  late JellyfinOpenApi api;

  Map<String, Object> answers([Map<String, Object> more = const {}]) => {
        '/library/metadata/10': {
          'Metadata': [film]
        },
        '/library/metadata/10,20': {
          'Metadata': [film, show]
        },
        '/library/sections/all': {
          'Directory': [
            {
              'key': '6',
              'type': 'movie',
              'title': 'Films',
              'agent': 'tv.plex.agents.movie',
              'language': 'fr-FR'
            },
          ]
        },
        '/library/sections/6/all': {},
        ...more,
      };

  Future<void> start([Map<String, Object> more = const {}]) async {
    SharedPreferences.setMockInitialValues({});
    plugIn();
    sent = [];
    api = await plexApi(answers(more), sent);
  }

  http.Request last() => sent.last;
  Future<Map<String, dynamic>> read() async =>
      (await api.itemsItemIdGet(itemId: '10')).body!.toJson();
  Future<void> save(Map<String, dynamic> body) async {
    final answer = await api.itemsItemIdPost(
        itemId: '10', body: BaseItemDto.fromJson(body));
    expect(answer.isSuccessful, isTrue);
  }

  Iterable<http.Request> writes() =>
      sent.where((request) => request.method != 'GET');

  test('une fiche rendue telle quelle n’écrit rien', () async {
    await start();
    await save(await read());
    expect(writes(), isEmpty);
  });

  test('seuls les champs changés sont écrits, et verrouillés', () async {
    await start();
    await save({
      ...await read(),
      'Name': 'Le Phare & la mer',
      'PremiereDate': '2020-03-02T00:00:00.000Z',
    });
    expect(last().method, 'PUT');
    expect(last().url.path, '/library/sections/6/all');
    expect(last().url.queryParameters, {
      'type': '1',
      'id': '10',
      'title.value': 'Le Phare & la mer',
      'title.locked': '1',
      'originallyAvailableAt.value': '2020-03-02',
      'originallyAvailableAt.locked': '1',
    });
  });

  test('un titre vide n’est jamais écrit', () async {
    await start();
    await save({...await read(), 'Name': '  '});
    expect(writes(), isEmpty);
  });

  test('genres : ajouter garde les autres, retirer retire les deux langues',
      () async {
    await start();
    final item = await read();
    await save({
      ...item,
      'Genres': [...item['Genres'], 'Mystère']
    });
    var query = last().url.queryParameters;
    expect([for (var i = 0; i < 4; i++) query['genre[$i].tag.tag']],
        ['Comedy', 'Comédie', 'Drame', 'Mystère']);
    expect(query.containsKey('genre[].tag.tag-'), isFalse);
    expect(query['genre.locked'], '1');

    await save({
      ...item,
      'Genres': ['Drame']
    });
    query = last().url.queryParameters;
    expect(query['genre[0].tag.tag'], 'Drame');
    expect(query.containsKey('genre[1].tag.tag'), isFalse);
    expect(query['genre[].tag.tag-'], 'Comedy,Com%C3%A9die');
  });

  test('un logo que Plex n’a pas choisi n’est pas dit choisi', () async {
    Future<List<ImageType?>> current(Object images) async {
      await start({
        '/library/metadata/10': {
          'Metadata': [
            {'ratingKey': '10', 'type': 'movie', 'title': 'X', 'Image': images}
          ]
        },
      });
      return [
        for (final image
            in (await api.itemsItemIdImagesGet(itemId: '10')).body!)
          image.imageType
      ];
    }

    expect(await current(const []), isEmpty);
    expect(
        await current([
          {'type': 'clearLogo', 'url': '/library/metadata/10/clearLogo/1'}
        ]),
        [ImageType.logo]);
  });

  test('une image déjà chez Plex est choisie, une autre est envoyée', () async {
    const key = '/library/metadata/10/file?url=metadata%3A%2F%2Fposters%2Fx_1';
    await start({
      '/library/metadata/10/posters': {
        'Metadata': [
          {
            'key': key,
            'ratingKey': 'metadata://posters/x_1',
            'provider': 'tmdb'
          }
        ]
      },
      '/library/metadata/10/poster': {},
      '/library/metadata/10/arts': {},
      '/library/metadata/10/clearLogo': {},
    });
    final images = await api.itemsItemIdRemoteImagesGet(
        itemId: '10', type: ItemsItemIdRemoteImagesGetType.primary);
    final image = images.body!.images!.single;
    expect(image.providerName, 'tmdb');
    expect(image.url, isNot(contains('jeton')));

    await api.itemsItemIdRemoteImagesDownloadPost(
        itemId: '10',
        type: ItemsItemIdRemoteImagesDownloadPostType.primary,
        imageUrl: image.url);
    expect((last().method, last().url.path),
        ('PUT', '/library/metadata/10/poster'));
    expect(last().url.queryParameters['url'], 'metadata://posters/x_1');

    await api.itemsItemIdRemoteImagesDownloadPost(
        itemId: '10',
        type: ItemsItemIdRemoteImagesDownloadPostType.logo,
        imageUrl: 'https://images.test/logo.png?a=1&url=2');
    expect(last().url.path, '/library/metadata/10/clearLogo');
    expect(last().url.queryParameters['url'],
        'https://images.test/logo.png?a=1&url=2');

    final bytes = Uint8List.fromList([137, 80, 78, 71, 0, 255]);
    final uploaded =
        await api.itemIdImagesImageTypePost(ImageType.backdrop, '10', bytes);
    expect(uploaded!.isSuccessful, isTrue);
    expect((last().method, last().url.path),
        ('POST', '/library/metadata/10/arts'));
    expect(last().bodyBytes, bytes);

    // Plex n'a pas de vignette : rien ne part.
    final before = sent.length;
    await expectLater(
        api.itemIdImagesImageTypePost(ImageType.thumb, '10', bytes),
        throwsA(isA<PlexUnsupported>()));
    expect(sent.length, before);
  });

  test('identifier : les propositions, puis celle qu’on choisit', () async {
    await start({
      '/library/metadata/10/matches': {
        'SearchResult': [
          {
            'guid': 'plex://movie/abc',
            'name': 'The Lighthouse',
            'year': 2019,
            'score': 98
          },
          {'name': 'sans identifiant'},
        ]
      },
      '/library/metadata/10/match': {},
    });
    final found = await api.itemsRemoteSearchMoviePost(
        body: const MovieInfoRemoteSearchQuery(
            itemId: '10', searchInfo: MovieInfo(name: 'Phare', year: 2019)));
    final query = last().url.queryParameters;
    expect(query, {
      'manual': '1',
      'title': 'Phare',
      'year': '2019',
      'agent': 'tv.plex.agents.movie',
      'language': 'fr-FR'
    });
    final result = found.body!.single;
    expect((result.name, result.productionYear), ('The Lighthouse', 2019));

    await api.itemsRemoteSearchApplyItemIdPost(itemId: '10', body: result);
    expect((last().method, last().url.path),
        ('PUT', '/library/metadata/10/match'));
    expect(last().url.queryParameters['guid'], 'plex://movie/abc');
  });

  test('actualiser un titre ou une bibliothèque', () async {
    await start({
      '/library/metadata/10/refresh': {},
      '/library/sections/6/refresh': {},
    });
    await api.itemsItemIdRefreshPost(itemId: '10');
    expect((last().method, last().url.path),
        ('PUT', '/library/metadata/10/refresh'));
    await api.itemsItemIdRefreshPost(itemId: 'section-6');
    expect(last().url.path, '/library/sections/6/refresh');
  });

  test('une collection par bibliothèque, puis ajout et retrait', () async {
    await start({
      '/library/collections': {},
      '/library/collections/90/items': {},
      '/library/collections/90/items/10': {},
    });
    final made = await api.collectionsPost(name: 'Mer', ids: ['10', '20']);
    expect(made.isSuccessful, isTrue);
    expect([
      for (final request in writes())
        (
          request.method,
          request.url.queryParameters['sectionId'],
          request.url.queryParameters['type'],
          request.url.queryParameters['uri']
        )
    ], [
      (
        'POST',
        '6',
        '1',
        'server://abc/com.plexapp.plugins.library/library/metadata/10'
      ),
      (
        'POST',
        '2',
        '2',
        'server://abc/com.plexapp.plugins.library/library/metadata/20'
      ),
    ]);
    await api.collectionsCollectionIdItemsPost(collectionId: '90', ids: ['10']);
    expect((last().method, last().url.path),
        ('PUT', '/library/collections/90/items'));
    await api
        .collectionsCollectionIdItemsDelete(collectionId: '90', ids: ['10']);
    expect((last().method, last().url.path),
        ('DELETE', '/library/collections/90/items/10'));
  });

  test('supprimer : le titre demandé, jamais une bibliothèque', () async {
    await start({
      '/library/metadata/90': {
        'Metadata': [
          {'ratingKey': '90', 'type': 'collection', 'title': 'Mer'}
        ]
      },
      '/library/collections/90': {},
    });
    await api.itemsItemIdDelete(itemId: '10');
    expect(
        (last().method, last().url.path), ('DELETE', '/library/metadata/10'));
    await api.itemsItemIdDelete(itemId: '90');
    expect((last().method, last().url.path),
        ('DELETE', '/library/collections/90'));

    final before = writes().length;
    for (final id in ['section-6', '10,20', 'person-1']) {
      final answer = await api.itemsItemIdDelete(itemId: id);
      expect(answer.isSuccessful, isFalse, reason: id);
    }
    expect(writes().length, before);
  });

  test('le serveur dit qui est propriétaire', () async {
    Future<UserPolicy> policy(Map<String, Object> more) async {
      await start(more);
      return (await api.usersMeGet()).body!.policy!;
    }

    final guest = await policy({'/accounts': 403});
    expect(guest.enableCollectionManagement, isFalse);
    expect(guest.enableContentDeletion, isFalse);
    final owner = await policy({
      '/accounts': {'Account': []},
      '/': {'allowMediaDeletion': true}
    });
    expect(owner.enableCollectionManagement, isTrue);
    expect(owner.enableContentDeletion, isTrue);
    expect(owner.isAdministrator, isFalse);
    final careful = await policy({
      '/accounts': {'Account': []},
      '/': <String, Object>{}
    });
    expect(careful.enableCollectionManagement, isTrue);
    expect(careful.enableContentDeletion, isFalse);
  });

  test('un refus du serveur se voit', () async {
    await start({'/library/sections/6/all': 403});
    final answer = await api.itemsItemIdPost(
        itemId: '10',
        body: BaseItemDto.fromJson({...await read(), 'Name': 'Autre'}));
    expect(answer.isSuccessful, isFalse);
    expect(answer.statusCode, 403);
  });

  test('plexImageChoice', () {
    expect(plexImageChoice('https://a.test/x.jpg'), 'https://a.test/x.jpg');
    expect(plexImageChoice(''), '');
  });
}
