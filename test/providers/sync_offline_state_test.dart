import 'dart:convert';
import 'dart:io';

import 'package:chopper/chopper.dart' show ChopperHttpException, Response;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart'
    show BaseItemKind;
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart'
    show BaseItemDto;
import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/models/syncing/sync_item.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/sync_provider.dart';
import 'package:kinos/providers/user_provider.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account;

class _Online extends ConnectivityStatus {
  @override
  ConnectionState build() => ConnectionState.ethernet;
  @override
  Future<void> checkConnectivity({bool immediate = false}) async {}
}

class _Server implements JellyService {
  /// Chaque envoi : le titre, et s'il est vu.
  final sent = <(String, bool)>[];
  int Function(String id) status = (_) => 200;
  Future<void> Function() whileSending = () async {};

  @override
  Future<Response<UserData>?> userItemsItemIdUserDataPost(
      {String? itemId, required UserData? body}) async {
    sent.add((itemId!, body!.played));
    await whileSending();
    final answer = http.Response('', status(itemId));
    if (answer.statusCode != 200) {
      throw ChopperHttpException(Response<UserData>(answer, null));
    }
    return Response<UserData>(answer, body);
  }

  @override
  dynamic noSuchMethod(Invocation call) => super.noSuchMethod(call);
}

class _Api extends JellyApi {
  _Api(this.server);
  final _Server server;
  @override
  JellyService build() => server;
}

/// Un titre téléchargé, marqué hors ligne.
SyncedItem _marked(String id, {bool played = true}) => SyncedItem(
    id: id,
    userId: 'moi',
    sortName: id,
    unSyncedData: true,
    userData: UserData(played: played));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  late AppDatabase db;
  late _Server server;
  late Directory folder;

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('kinos-sync');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => folder.path);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    server = _Server();
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userProvider.overrideWith(() => TestUser(account('salon', 'moi'))),
      connectivityStatusProvider.overrideWith(_Online.new),
      jellyApiProvider.overrideWith(() => _Api(server)),
      appDatabaseProvider.overrideWith(
          (ref) => db = AppDatabase(ref, NativeDatabase.memory())),
      syncProvider.overrideWith((ref) => SyncNotifier(ref, folder)),
    ]);
    container.read(appDatabaseProvider);
    addTearDown(() async {
      container.dispose();
      await db.close();
      folder.deleteSync(recursive: true);
    });
    await db.insertItem(_marked('a'));
    await db.insertItem(_marked('b'));
  });

  /// Envoie ce qui reste à envoyer, jusqu'au bout.
  Future<void> send() async {
    final sync = container.read(syncProvider.notifier);
    await sync.updateSyncStates();
    do {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    } while (sync.updatingSyncStatus);
  }

  Future<bool> waiting(String id) async =>
      (await db.getItem(id).getSingle()).unSyncedData;

  test('un titre retiré du serveur ne retient pas les suivants', () async {
    server.status = (id) => id == 'a' ? 404 : 200;
    await send();
    expect(server.sent, [('a', true), ('b', true)]);
    expect(await waiting('b'), isFalse);
    // Rien n'est perdu, mais il n'est pas redemandé sans cesse.
    expect(await waiting('a'), isTrue);
    await send();
    expect(server.sent, hasLength(2));
  });

  test('un serveur en panne arrête l\'envoi, qui reprend ensuite', () async {
    server.status = (_) => 503;
    await send();
    expect(server.sent.map((s) => s.$1).toSet(), {'a'});
    expect(await waiting('a'), isTrue);
    expect(await waiting('b'), isTrue);

    server.status = (_) => 200;
    await send();
    expect(await waiting('a'), isFalse);
    expect(await waiting('b'), isFalse);
  });

  /// Le marquage s'écrit sans qu'on l'attende.
  Future<void> written() =>
      Future<void>.delayed(const Duration(milliseconds: 100));

  test('une saison marquée hors ligne envoie aussi ses épisodes', () async {
    final season = Directory('${folder.path}/saison')..createSync();
    File('${season.path}/data.json').writeAsStringSync(jsonEncode(
        const BaseItemDto(id: 's', name: 'Saison 1', type: BaseItemKind.season)
            .toJson()));
    await db.insertItem(SyncedItem(
        id: 's',
        userId: 'moi',
        path: season.path,
        userData: const UserData()));
    final before = DateTime.utc(2026, 1, 1);
    for (final (id, data) in [
      ('s-1', const UserData()),
      ('s-2', UserData(played: true, lastPlayed: before)),
    ]) {
      await db.insertItem(
          SyncedItem(id: id, parentId: 's', userId: 'moi', userData: data));
    }

    await container
        .read(syncProvider.notifier)
        .updatePlayedItem('s', datePlayed: DateTime.utc(2026, 5), played: true);
    await written();
    await send();

    expect(server.sent, containsAll([('s', true), ('s-1', true)]));
    expect(await waiting('s-1'), isFalse);
    Future<DateTime?> seenAt(String id) async =>
        (await db.getItem(id).getSingle()).userData?.lastPlayed?.toUtc();
    expect(await seenAt('s-1'), DateTime.utc(2026, 5));
    // Déjà vu avant : il garde sa date.
    expect(await seenAt('s-2'), before);
  });

  test('un changement envoyé n\'annule pas celui qui attend encore', () async {
    // Ce qui attend ne part pas : ouvrir Kinos l'enverrait aussitôt.
    server.status = (_) => 503;
    final sync = container.read(syncProvider.notifier);
    await sync.updateFavoriteItem('a',
        isFavorite: true, responseSuccessful: true);
    await sync.updatePlayedItem('b', played: false, responseSuccessful: true);
    await written();
    expect(await waiting('a'), isTrue);
    expect(await waiting('b'), isTrue);
    expect((await db.getItem('a').getSingle()).userData?.isFavourite, isTrue);
    expect((await db.getItem('b').getSingle()).userData?.played, isFalse);
  });

  test('un titre changé pendant son envoi repart avec son nouvel état',
      () async {
    var changed = false;
    server.whileSending = () async {
      if (changed) return;
      changed = true;
      await db.insertItem(_marked('a', played: false));
    };
    await send();
    expect(server.sent.where((s) => s.$1 == 'a'), [('a', true), ('a', false)]);
    expect((await db.getItem('a').getSingle()).userData?.played, isFalse);
    expect(await waiting('a'), isFalse);
  });

  test('ce qui vaut pour un titre, et ce qui vaut pour tout le serveur', () {
    for (final status in [400, 403, 404, 500]) {
      expect(refusesOnlyThisItem(status), isTrue, reason: '$status');
    }
    for (final status in [200, 401, 408, 429, 502, 503, 504]) {
      expect(refusesOnlyThisItem(status), isFalse, reason: '$status');
    }
  });
}
