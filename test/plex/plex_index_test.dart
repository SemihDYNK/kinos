import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_translator.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/library_index/library_index_provider.dart';

import 'plex_support.dart';

class _User extends User {
  @override
  AccountModel? build() => plexAccount();
}

class _Online extends ConnectivityStatus {
  @override
  ConnectionState build() => ConnectionState.ethernet;
  @override
  Future<void> checkConnectivity({bool immediate = false}) async {}
}

const _stamp = 1700000000;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// 300 films et 120 séries ; une liste ne donne que trois rôles, comme Plex.
  final library = <PlexJson>[
    for (var i = 0; i < 420; i++)
      {
        'ratingKey': '${1000 + i}',
        'type': i < 300 ? 'movie' : 'show',
        'title': 'Titre $i',
        'updatedAt': _stamp,
        'Genre': [
          {'tag': 'Drame'}
        ],
        'Role': [
          for (var r = 0; r < 12; r++)
            {'tag': 'Rôle $r', 'id': r, 'tagKey': 'r$r'}
        ],
      }
  ];

  Object section(Uri uri, String type) => {
        'Metadata': [
          for (final item in library)
            if (item['type'] == type &&
                (item['updatedAt'] as int) >=
                    int.parse(uri.queryParameters['updatedAt>'] ?? '0'))
              {...item, 'Role': (item['Role'] as List).take(3).toList()}
        ]
      };

  test('420 titres avec leur distribution, puis les seuls titres modifiés',
      () async {
    SharedPreferences.setMockInitialValues({});
    final sent = <http.Request>[];
    final api = await plexApi({
      '/library/sections/all': {
        'Directory': [
          {'key': '1', 'type': 'movie', 'title': 'Films'},
          {'key': '2', 'type': 'show', 'title': 'Séries'},
        ]
      },
      '/library/sections/1/all': (Uri uri) => section(uri, 'movie'),
      '/library/sections/2/all': (Uri uri) => section(uri, 'show'),
      '*': (Uri uri) {
        final ids = uri.pathSegments.last.split(',').toSet();
        return {
          'Metadata': [
            for (final item in library)
              if (ids.contains(item['ratingKey'])) item
          ]
        };
      },
    }, sent);
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      userProvider.overrideWith(_User.new),
      sharedPreferencesProvider.overrideWithValue(prefs),
      appDatabaseProvider
          .overrideWith((ref) => AppDatabase(ref, NativeDatabase.memory())),
      connectivityStatusProvider.overrideWith(_Online.new),
      openPlexApiProvider.overrideWithValue(api),
    ]);
    addTearDown(container.dispose);

    Iterable<int> batches() => sent
        .where((r) => r.url.path.startsWith('/library/metadata/'))
        .map((r) => r.url.pathSegments.last.split(',').length);
    final keep = container.listen(libraryIndexProvider, (_, __) {});
    addTearDown(keep.close);
    Future<List<ItemBaseModel>> synced() =>
        container.read(FutureProvider((ref) => syncedLibrary(ref)).future);

    final all = await synced();
    expect(all, hasLength(420));
    expect(all.whereType<MovieModel>(), hasLength(300));
    expect(all.every((item) => item.overview.people.length == 12), isTrue);
    expect(batches().fold(0, (sum, n) => sum + n), 420);
    expect(batches().every((n) => n <= 50), isTrue);

    // Un film a changé il y a peu : lui seul est relu.
    sent.clear();
    library[7] = {
      ...library[7],
      'title': 'Nouveau nom',
      'updatedAt': DateTime.now().millisecondsSinceEpoch ~/ 1000,
    };
    container.read(libraryIndexRefreshProvider.notifier).state++;
    // La synchro précédente reste lisible jusqu'au départ de la nouvelle.
    await container.pump();
    await Future<void>.delayed(Duration.zero);
    final next = await synced();
    expect(next, hasLength(420));
    expect(next.where((item) => item.name == 'Nouveau nom'), hasLength(1));
    expect(next.every((item) => item.overview.people.length == 12), isTrue);
    expect(batches(), [1]);
  });
}
