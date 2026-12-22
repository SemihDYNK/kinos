import 'dart:async';

import 'package:chopper/chopper.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/stats/viewing_backfill.dart';
import 'package:kinos/stats/viewing_recorder.dart';

import '../profiles/kinos_profile_test.dart' show account;
import '../recommendations/discovery_connection_test.dart' show Profile;

class Server implements JellyService {
  final requests = <Map<Symbol, dynamic>>[];
  final played = {'film1', 'film2', 'ep1', 'ep2'};
  Completer<void>? hold;

  bool failing = false;
  static const parents = {'ep1': 'saison', 'ep2': 'saison'};

  @override
  dynamic noSuchMethod(Invocation call) {
    if (call.memberName != #usersUserIdItemsGet) {
      return super.noSuchMethod(call);
    }
    final args = call.namedArguments;
    requests.add(args);
    return _answer(args);
  }

  Future<Response<BaseItemDtoQueryResult>> _answer(
      Map<Symbol, dynamic> args) async {
    await hold?.future;
    if (failing) return Response(http.Response('', 500), null);
    final ids = args[#ids] as List<String>?;
    final kinds = args[#includeItemTypes] as List<BaseItemKind>;
    if (kinds.contains(BaseItemKind.series)) {
      return Response(
          http.Response('', 200),
          const BaseItemDtoQueryResult(items: [
            BaseItemDto(
                id: 'serie',
                name: 'Série',
                type: BaseItemKind.series,
                providerIds: {'Tmdb': '70'})
          ]));
    }
    final items = [
      for (final id in ['film1', 'film2', 'ep1', 'ep2'])
        if (ids == null || ids.contains(id))
          if (args[#parentId] == null || parents[id] == args[#parentId])
            if (args[#isPlayed] != true || played.contains(id))
              if (kinds.contains(id.startsWith('film')
                  ? BaseItemKind.movie
                  : BaseItemKind.episode))
                dto(id)
    ];
    return Response(
        http.Response('', 200), BaseItemDtoQueryResult(items: items));
  }

  BaseItemDto dto(String id) => BaseItemDto(
      id: id,
      name: id,
      type: id.startsWith('film') ? BaseItemKind.movie : BaseItemKind.episode,
      seriesId: id.startsWith('film') ? null : 'serie',
      userData: UserItemDataDto(
          played: played.contains(id),
          lastPlayedDate:
              played.contains(id) ? DateTime.utc(2026, 5, 4, 12) : null));
}

class Api extends JellyApi {
  Api(this.server);
  final Server server;
  @override
  JellyService build() => server;
}

final _ref = Provider<Ref>((ref) => ref);

void main() {
  late Server server;
  late ProviderContainer container;

  setUp(() {
    server = Server();
    container = ProviderContainer(overrides: [
      userProvider.overrideWith(Profile.new),
      appDatabaseProvider
          .overrideWith((ref) => AppDatabase(ref, NativeDatabase.memory())),
      jellyApiProvider.overrideWith(() => Api(server)),
    ]);
    addTearDown(container.dispose);
  });

  Future<Set<String?>> journal() async => {
        for (final e in await container.read(viewingLogStoreProvider)!.all())
          e.jellyfinId
      };
  ItemBaseModel item(BaseItemDto dto) =>
      ItemBaseModel.fromBaseDto(dto, container.read(_ref));

  test('un marquage ne relit que son titre', () async {
    final backfill = container.read(viewingBackfillProvider);
    await backfill.rebuild();
    expect(await journal(), {'film1', 'film2', 'ep1', 'ep2'});

    server.requests.clear();
    server.played.remove('film1');
    await backfill.refresh(item(server.dto('film1')));
    expect(server.requests, hasLength(1));
    expect(server.requests.single[#ids], ['film1']);
    expect(await journal(), {'film2', 'ep1', 'ep2'});

    server.played.add('film1');
    await backfill.refresh(item(server.dto('film1')));
    expect(await journal(), {'film1', 'film2', 'ep1', 'ep2'});
  });

  test('plusieurs serveurs : marquer un épisode garde sa série', () async {
    final several = ProviderContainer(overrides: [
      userProvider.overrideWith(Profile.new),
      appDatabaseProvider
          .overrideWith((ref) => AppDatabase(ref, NativeDatabase.memory())),
      jellyApiProvider.overrideWith(() => Api(server)),
      currentProfileProvider.overrideWithValue(
          KinosProfile.single(account('a', 'moi')).copyWith(servers: [
        ProfileServer.of(account('a', 'moi')),
        ProfileServer.of(account('b', 'moi'))
      ])),
    ]);
    addTearDown(several.dispose);
    final backfill = several.read(viewingBackfillProvider);
    Future<Set<int?>> series() async => {
          for (final e in await several.read(viewingLogStoreProvider)!.all())
            if (!e.isMovie) e.seriesTmdbId
        };
    await backfill.rebuild();
    expect(await series(), {70});
    server.requests.clear();
    await backfill.refresh(item(server.dto('ep1')));
    expect(await series(), {70});
    // L'épisode, puis sa série seulement.
    expect(server.requests.map((r) => r[#ids]), [
      ['ep1'],
      ['serie']
    ]);
  });

  test('ouvrir les Statistiques relit le serveur, une fois par période',
      () async {
    final backfill = container.read(viewingBackfillProvider);
    server.failing = true;
    expect(await backfill.rebuildIfStale(), isFalse);
    // En panne, il n'a pas été lu : l'ouverture suivante réessaie.
    server.failing = false;
    expect(await backfill.rebuildIfStale(), isTrue);
    expect(await journal(), {'film1', 'film2', 'ep1', 'ep2'});
    server.requests.clear();
    expect(await backfill.rebuildIfStale(), isFalse);
    expect(server.requests, isEmpty);
  });

  test('un serveur en panne ne vide pas le journal', () async {
    final backfill = container.read(viewingBackfillProvider);
    await backfill.rebuild();
    server.failing = true;
    await backfill.rebuild();
    await backfill.refresh(item(server.dto('film1')));
    expect(await journal(), {'film1', 'film2', 'ep1', 'ep2'});
  });

  test('une saison : une seule requête pour ses épisodes', () async {
    final backfill = container.read(viewingBackfillProvider);
    await backfill.rebuild();
    server.requests.clear();
    server.played.removeAll({'ep1', 'ep2'});
    await backfill.refresh(
        item(const BaseItemDto(id: 'saison', type: BaseItemKind.season)));
    expect(server.requests, hasLength(1));
    expect(server.requests.single[#parentId], 'saison');
    expect(await journal(), {'film1', 'film2'});
  });

  test('des relectures complètes simultanées en partagent une', () async {
    final backfill = container.read(viewingBackfillProvider);
    server.hold = Completer<void>();
    final first = backfill.rebuild();
    // Attendre que la première soit partie.
    while (server.requests.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    final others = [for (var i = 0; i < 5; i++) backfill.rebuild()];
    server.hold!.complete();
    await Future.wait([first, ...others]);
    // Deux requêtes par relecture : celle en cours, et une pour les cinq.
    expect(server.requests, hasLength(4));
  });
}
