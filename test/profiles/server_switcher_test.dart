import 'dart:async';

import 'package:chopper/chopper.dart' hide Level;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_switcher.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/playback_report_queue_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/stats/viewing_recorder.dart';

import '../support/fake_secure_storage_platform.dart';
import 'kinos_profile_test.dart' show account;

final onA = account('a', 'moi', url: 'https://a.test');
final onB = account('b', 'moi-chez-b', url: 'https://b.test');
final onC = account('c', 'moi-chez-c', url: 'https://c.test');
final serverA = ProfileServer.of(onA);
final serverB = ProfileServer.of(onB);
final serverC = ProfileServer.of(onC);

class _User extends User {
  _User(this.initial);
  final AccountModel? initial;
  @override
  AccountModel? build() => initial;
}

class _Online extends ConnectivityStatus {
  @override
  ConnectionState build() => ConnectionState.wifi;
  @override
  Future<void> checkConnectivity({bool immediate = false}) async {}
}

/// Un Jellyfin où le film est vu, qui note chez qui part chaque demande.
class _Server implements JellyService {
  _Server(this.ref);
  @override
  final Ref ref;
  final asked = <String>[];

  @override
  dynamic noSuchMethod(Invocation call) {
    final name = '${call.memberName}'.split('"')[1];
    // L'accueil, construit au passage : sans rapport avec ce qu'on mesure.
    if (!name.contains('Resume')) {
      asked.add('${ref.read(userProvider)?.credentials.serverId}:$name');
    }
    if (call.memberName == #usersUserIdItemsItemIdGet) {
      const film = BaseItemDto(
          id: 'film',
          name: 'Film',
          type: BaseItemKind.movie,
          userData: UserItemDataDto(played: true));
      return Future.value(Response(
          http.Response('', 200), ItemBaseModel.fromBaseDto(film, null)));
    }
    return Future<Response<dynamic>>.value(
        Response(http.Response('', 204), null));
  }
}

class _Api extends JellyApi {
  _Api(this.make);
  final _Server Function(Ref ref) make;
  @override
  JellyService build() => make(ref);
}

void main() {
  late ProviderContainer container;
  late AppDatabase db;
  late _Server server;
  late Future<void> Function() stopPlayer;

  Future<void> open(AccountModel start, {List<AccountModel>? saved}) async {
    TestWidgetsFlutterBinding.ensureInitialized();
    FakeSecureStoragePlatform.install();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    stopPlayer = () async {};
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userProvider.overrideWith(() => _User(start)),
      connectivityStatusProvider.overrideWith(_Online.new),
      jellyApiProvider.overrideWith(() => _Api((ref) => server = _Server(ref))),
      playerStopProvider.overrideWithValue(() => stopPlayer()),
      appDatabaseProvider.overrideWith(
          (ref) => db = AppDatabase(ref, NativeDatabase.memory())),
    ]);
    container
      ..read(appDatabaseProvider)
      ..read(jellyApiProvider)
      ..read(userProvider);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    // Comme l'app : la liste est lue (et migrée) avant toute écriture.
    final accounts = container.read(sharedUtilityProvider);
    await accounts.getAccounts();
    await accounts.saveAccounts(saved ?? [onA, onB, onC]);
    await container.read(profilesProvider.notifier).save(
        KinosProfile.single(onA)
            .copyWith(servers: [serverA, serverB, serverC]));
  }

  Future<bool> switchTo(ProfileServer target) =>
      container.read(serverSwitcherProvider.notifier).switchTo(target);
  String? opened() => container.read(userProvider)?.credentials.serverId;

  test('stop report and séance go to A before the switch', () async {
    await open(onA);
    final recorder = container.read(viewingRecorderProvider);
    recorder.sessionForTest('film', DateTime(2026, 5, 4, 21));
    stopPlayer = () async => unawaited(recorder.stopped('film', 36000000000));
    expect(await switchTo(serverB), isTrue);
    expect(opened(), 'b');
    expect(server.asked, ['a:usersUserIdItemsItemIdGet']);
    final event = (await container.read(viewingLogStoreProvider)!.all()).single;
    expect(event.localKey, 'jellyfin:film');
    expect(container.read(serverSwitcherProvider), isNull);
  });

  test('a player stuck does not block the switch', () async {
    await open(onA);
    stopPlayer = () => Completer<void>().future;
    final watch = Stopwatch()..start();
    expect(await switchTo(serverB), isTrue);
    expect(opened(), 'b');
    expect(watch.elapsed, lessThan(const Duration(seconds: 7)));
  });

  test('the profile id never becomes null', () async {
    await open(onA);
    final ids = <String?>[];
    final sub = container.listen(
        currentProfileProvider, (_, next) => ids.add(next?.id),
        fireImmediately: true);
    addTearDown(sub.close);
    expect(await switchTo(serverB), isTrue);
    expect(await switchTo(serverA), isTrue);
    await container.pump();
    expect(ids.toSet(), {'["a","moi"]'});
  });

  test('two quick choices end on the last one', () async {
    await open(onA);
    final answers = await Future.wait([switchTo(serverB), switchTo(serverC)]);
    expect(answers, [true, true]);
    expect(opened(), 'c');
    // Revenir sur le serveur ouvert annule le changement.
    await Future.wait([switchTo(serverB), switchTo(serverC)]);
    expect(opened(), 'c');
  });

  test('an account without its token leaves the open server', () async {
    await open(onA, saved: [onA]);
    expect(await switchTo(serverB), isFalse);
    expect(opened(), 'a');
    expect(container.read(serverSwitcherProvider), isNull);
    // L'échec ne bloque pas la suite.
    expect(await switchTo(serverA), isTrue);
  });

  test('incognito writes neither séance nor report', () async {
    await open(onA);
    final incognito = onB.copyWith(incognitoMode: true);
    await container.read(sharedUtilityProvider).saveAccounts([onA, incognito]);
    expect(await switchTo(serverB), isTrue);
    final recorder = container.read(viewingRecorderProvider);
    recorder.started('film', 0);
    await recorder.stopped('film', 36000000000);
    await recorder.settled();
    expect(await container.read(viewingLogStoreProvider)!.all(), isEmpty);
    expect(await db.getPendingPlaybackEvents.get(), isEmpty);
  });

  test('pending reports of B leave when B is active again', () async {
    await open(onB);
    await db.enqueuePlaybackEvent(
        itemId: 'film',
        eventType: PlaybackQueueEventType.stop,
        positionTicks: 1);
    await switchTo(serverA);
    await container
        .read(playbackReportQueueWorkerProvider.notifier)
        .drainQueue();
    expect(server.asked, isEmpty);
    await switchTo(serverB);
    await container
        .read(playbackReportQueueWorkerProvider.notifier)
        .drainQueue();
    expect(server.asked, isNotEmpty);
    expect(server.asked, everyElement(startsWith('b:')));
    expect(await db.getPendingPlaybackEvents.get(), isEmpty);
  });
}
