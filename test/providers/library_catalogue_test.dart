import 'package:chopper/chopper.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/library_filter_model.dart';
import 'package:kinos/models/library_search/library_search_model.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/dashboard/genre_browse_provider.dart';
import 'package:kinos/providers/library_search_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:kinos/providers/user_provider.dart';

import '../widgets/seerr_discovery_section_test.dart' show TestUser;

const _titles = 700;

class _Library implements JellyService {
  final itemCalls = <Map<Symbol, dynamic>>[];
  final genreParents = <String?>[];

  Response<T> _ok<T>(T body) => Response(http.Response('', 200), body);

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final named = invocation.namedArguments;
    switch (invocation.memberName) {
      case #usersUserIdViewsGet:
        return Future.value(_ok(const BaseItemDtoQueryResult(items: [
          BaseItemDto(
              id: 'films', name: 'F', collectionType: CollectionType.movies),
          BaseItemDto(
              id: 'series', name: 'S', collectionType: CollectionType.tvshows),
        ])));
      case #genresGet:
        genreParents.add(named[#parentId] as String?);
        return Future.value(_ok(const BaseItemDtoQueryResult(
            items: [BaseItemDto(id: 'd', name: 'Drame')])));
      case #studiosGet || #yearsGet:
        return Future.value(_ok(const BaseItemDtoQueryResult(items: [])));
      case #itemsFilters2Get:
        return Future.value(_ok(const QueryFilters()));
      case #itemsGet:
        itemCalls.add(named);
        final start = named[#startIndex] as int? ?? 0;
        final limit = named[#limit] as int? ?? _titles;
        return Future.value(_ok(ServerQueryResult(items: [
          for (var i = start; i < _titles && i < start + limit; i++)
            MovieModel.fromBaseDto(BaseItemDto(id: '$i', name: '$i'), null)
        ], totalRecordCount: _titles)));
    }
    return super.noSuchMethod(invocation);
  }
}

class _Api extends JellyApi {
  _Api(this.api);
  final _Library api;
  @override
  JellyService build() => api;
}

void main() {
  late _Library api;
  late ProviderContainer container;
  final page = librarySearchProvider(const ValueKey('catalogue'));

  setUp(() {
    api = _Library();
    container = ProviderContainer(overrides: [
      userProvider.overrideWith(TestUser.new),
      jellyApiProvider.overrideWith(() => _Api(api)),
    ]);
    addTearDown(container.dispose);
  });

  Future<LibrarySearchModel> open(LibraryFilterModel? filters) async {
    await container
        .read(page.notifier)
        .initRefresh(parentIds: const [], filters: filters);
    return container.read(page);
  }

  test('« Parcourir tout le catalogue » shows the films, page by page',
      () async {
    final state = await open(const LibraryFilterModel(
        types: {KinosItemType.movie: true}, recursive: true));
    expect(state.posters, hasLength(500));
    expect(state.totalItemCount, _titles);
    expect(api.itemCalls.single[#includeItemTypes], [BaseItemKind.movie]);
    expect(api.itemCalls.single[#parentId], isNull);

    await container.read(page.notifier).loadMore();
    expect(container.read(page).posters.map((p) => p.id).toSet(),
        hasLength(_titles));
    await container.read(page.notifier).loadMore();
    expect(api.itemCalls, hasLength(2), reason: 'everything is loaded');
  });

  test('« Voir tout » of a genre asks for that genre, known or not', () async {
    final state = await open(const LibraryFilterModel(
        types: {KinosItemType.series: true},
        genres: {'Drame': true, 'Policier': true},
        recursive: true));
    expect(state.posters, isNotEmpty);
    expect(
        api.itemCalls.single[#genres], unorderedEquals(['Drame', 'Policier']));
    expect(api.genreParents, ['series']);
  });

  test('without a type, only films and series are asked for', () async {
    final state = await open(const LibraryFilterModel(
        years: {1990: true, 1991: true}, recursive: true));
    expect(state.posters, isNotEmpty);
    expect(api.itemCalls.single[#years], unorderedEquals([1990, 1991]));
    expect(api.itemCalls.single[#includeItemTypes],
        unorderedEquals([BaseItemKind.movie, BaseItemKind.series]));
  });

  test('turning the filters off keeps the catalogue on screen', () async {
    await open(const LibraryFilterModel(
        types: {KinosItemType.movie: true}, recursive: true));
    container.read(page.notifier).clearAllFilters();
    expect((await open(null)).posters, isNotEmpty);
  });

  test('a journal genre finds the names this server gives it', () {
    expect(genreVariants('Drama', ['Drame', 'Action', 'Drama']),
        unorderedEquals(['Drama', 'Drame']));
    expect(genreVariants('Western', ['Drame']), ['Western']);
  });

  test('a filter saved without a library opens the whole catalogue', () async {
    const saved = LibraryFilterModel(
        genres: {'Drame': true, 'Action': false}, recursive: true);
    expect((await open(saved)).posters, isNotEmpty);
    expect(api.itemCalls.single[#genres], ['Drame']);
  });

  test('the bare search page asks for nothing', () async {
    expect((await open(null)).posters, isEmpty);
    expect(api.itemCalls, isEmpty);
  });
}
