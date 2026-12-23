import 'dart:convert';

import 'package:chopper/chopper.dart' as chopper;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/items/overview_model.dart';
import 'package:kinos/models/items/person_model.dart';
import 'package:kinos/models/items/series_model.dart';
import 'package:kinos/profiles/servers/server_item_resolver.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:kinos/recommendations/seerr/discovery_client.dart';
import 'package:kinos/upcoming/entity/entity_providers.dart';
import 'package:kinos/upcoming/entity/title_in_library.dart';

// Sans `ref`, un film n'a pas ses identifiants dans `overview`.
MovieModel _movie(String id, String tmdb) =>
    MovieModel.fromBaseDto(BaseItemDto(id: id, name: id), null)
        .copyWith(overview: OverviewModel(providerIds: {'Tmdb': tmdb}));

class _Library extends OpenLibrary {
  _Library(this.items);
  final List<ItemBaseModel> items;
  @override
  List<ItemBaseModel> build() => items;
}

class _Service implements JellyService {
  _Service({this.personTmdb, this.titles = const []});
  final String? personTmdb;
  final List<ItemBaseModel> titles;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #usersUserIdItemsItemIdGet) {
      return Future.value(chopper.Response<ItemBaseModel>(
          http.Response('', 200),
          PersonModel.fromBaseDto(
              BaseItemDto(
                  id: 'person-1',
                  name: 'Steve McQueen',
                  providerIds:
                      personTmdb == null ? null : {'Tmdb': personTmdb}),
              null)));
    }
    if (invocation.memberName == #itemsGet) {
      return Future.value(chopper.Response(
          http.Response('', 200), ServerQueryResult(items: titles)));
    }
    return super.noSuchMethod(invocation);
  }
}

class _Api extends JellyApi {
  _Api(this.service);
  final JellyService service;
  @override
  JellyService build() => service;
}

Future<int?> _resolve(_Service service, List<String> asked) async {
  final container = ProviderContainer(overrides: [
    jellyApiProvider.overrideWith(() => _Api(service)),
    entityClientProvider.overrideWithValue(() => DiscoveryClient(
        baseUrl: Uri.parse('http://seerr.test'),
        headers: const {},
        interval: Duration.zero,
        client: MockClient((request) async {
          final path = request.url.path.split('/api/v1/').last;
          asked.add(path);
          return http.Response(
              jsonEncode(switch (path) {
                'movie/76203' => {
                    'credits': {
                      'cast': [
                        {'id': 5, 'name': 'Chiwetel Ejiofor'}
                      ],
                      'crew': [
                        {'id': 72983, 'name': 'Steve McQueen'}
                      ],
                    }
                  },
                'search' => {
                    'results': [
                      {'id': 9, 'mediaType': 'movie', 'name': 'Steve McQueen'},
                      {
                        'id': 13565,
                        'mediaType': 'person',
                        'name': 'Steve McQueen'
                      },
                    ]
                  },
                _ => <String, dynamic>{},
              }),
              path == 'movie/404' ? 404 : 200);
        }))),
  ]);
  addTearDown(container.dispose);
  final provider = personTmdbProvider((id: 'person-1', name: ''));
  final sub = container.listen(provider, (_, __) {});
  addTearDown(sub.close);
  return container.read(provider.future);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a title is found in the open library without any id from Seerr',
      () async {
    final series = SeriesModel.fromBaseDto(
            const BaseItemDto(id: 's', name: 's'), null)
        .copyWith(overview: const OverviewModel(providerIds: {'Tmdb': '28'}));
    final container = ProviderContainer(overrides: [
      openLibraryProvider.overrideWith(() => _Library([
            series,
            _movie('apocalypse', '28'),
          ])),
    ]);
    addTearDown(container.dispose);
    expect((await findInLibrary(container, (movie: true, id: 28)))?.id,
        'apocalypse');
    expect((await findInLibrary(container, (movie: false, id: 28)))?.id, 's');
    expect(await findInLibrary(container, (movie: true, id: 29)), isNull);
  });

  test('the id given by the server is used, Seerr is not asked', () async {
    final asked = <String>[];
    expect(await _resolve(_Service(personTmdb: '72983'), asked), 72983);
    expect(asked, isEmpty);
  });

  test('on Plex, the person is read in the credits, never a namesake',
      () async {
    final asked = <String>[];
    expect(
        await _resolve(
            _Service(titles: [_movie('a', '404'), _movie('b', '76203')]),
            asked),
        72983);
    expect(asked, ['movie/404', 'movie/76203']);
  });

  test('no usable title: the person is searched by name', () async {
    expect(await _resolve(_Service(), []), 13565);
  });
}
