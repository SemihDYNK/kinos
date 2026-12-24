import 'dart:async';

import 'package:chopper/chopper.dart' hide Level;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/ratings/end_rating.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/letterboxd/letterboxd_import_controller.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/playback_report_queue_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/stats/viewing_backfill.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/stats/viewing_recorder.dart';

import 'kinos_profile_test.dart' show TestUser, account, both;

final _ref = Provider<Ref>((ref) => ref);
final onA = account('a', 'moi', url: 'https://a.test');
final onB = account('b', 'moi-chez-b', url: 'https://b.test');

class _Online extends ConnectivityStatus {
  static int probes = 0;
  @override
  ConnectionState build() => ConnectionState.wifi;
  @override
  Future<void> checkConnectivity({bool immediate = false}) async => probes++;
}

/// Note où part chaque requête, et attend [hold] avant de répondre.
class _Chain implements Chain<String> {
  _Chain(this.sent, {this.hold, this.method = 'GET', this.onSent});
  final List<String> sent;
  final Future<void>? hold;
  final String method;
  final void Function()? onSent;

  @override
  Request get request =>
      Request(method, Uri.parse('/Items'), Uri.parse('https://x'));

  @override
  FutureOr<Response<String>> proceed(Request request) async {
    sent.add(request.baseUri.host);
    onSent?.call();
    await hold;
    return Response(http.Response('', 200), '');
  }
}

/// Un Jellyfin où tout est vu, qui prévient à chaque demande.
class _Server implements JellyService {
  void Function()? onRequest;
  Completer<void>? hold;
  final asked = <Symbol>[];
  bool played = true;

  @override
  dynamic noSuchMethod(Invocation call) {
    if (call.memberName == #usersUserIdPlayedItemsItemIdPost) {
      asked.add(call.memberName);
      played = true;
      return Future.value(Response(
          http.Response('', 200), const UserItemDataDto(played: true)));
    }
    if (call.memberName == #usersUserIdItemsItemIdGet) return _item(call);
    if (call.memberName != #usersUserIdItemsGet) {
      return super.noSuchMethod(call);
    }
    return _items(call);
  }

  BaseItemDto get _film => BaseItemDto(
      id: 'film',
      name: 'Film',
      type: BaseItemKind.movie,
      userData: UserItemDataDto(
          played: played, lastPlayedDate: DateTime.utc(2026, 5)));

  Future<Response<BaseItemDtoQueryResult>> _items(Invocation call) async {
    asked.add(call.memberName);
    onRequest?.call();
    final kinds = call.namedArguments[#includeItemTypes] as List<BaseItemKind>;
    return Response(
        http.Response('', 200),
        BaseItemDtoQueryResult(
            items: [if (kinds.contains(BaseItemKind.movie)) _film]));
  }

  Future<Response<ItemBaseModel>> _item(Invocation call) async {
    asked.add(call.memberName);
    onRequest?.call();
    await hold?.future;
    return Response(
        http.Response('', 200), ItemBaseModel.fromBaseDto(_film, null));
  }
}

class _Api extends JellyApi {
  _Api(this.server);
  final _Server server;
  @override
  JellyService build() => server;
}

void main() {
  late ProviderContainer container;
  late TestUser user;
  late AppDatabase db;
  late _Server server;

  Future<void> open(AccountModel? start) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    user = TestUser(start);
    server = _Server();
    _Online.probes = 0;
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userProvider.overrideWith(() => user),
      connectivityStatusProvider.overrideWith(_Online.new),
      jellyApiProvider.overrideWith(() => _Api(server)),
      appDatabaseProvider.overrideWith(
          (ref) => db = AppDatabase(ref, NativeDatabase.memory())),
    ]);
    container.read(appDatabaseProvider);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    container.read(userProvider);
    await container.read(profilesProvider.notifier).save(both);
  }

  Ref ref() => container.read(_ref);
  Future<Response<String>> request(_Chain chain) async =>
      JellyRequest(ref()).intercept(chain);
  final changed = throwsA(isA<ServerChangedException>());

  test('a task started on A sends nothing to B', () async {
    await open(onA);
    final sent = <String>[];
    final task = onThisServer(ref(), (_) async {
      await request(_Chain(sent, method: 'POST'));
      user.become(onB);
      await request(_Chain(sent, method: 'POST'));
    });
    await expectLater(task, changed);
    expect(sent, ['a.test']);
    // Une fois finie, elle ne lie plus rien.
    await request(_Chain(sent));
    expect(sent, ['a.test', 'b.test']);
  });

  test('what a finished task leaves behind follows the open server', () async {
    await open(onA);
    final sent = <String>[];
    final later = Completer<void>();
    late Future<void> left;
    await onThisServer(ref(), (_) async {
      left = later.future.then((_) => request(_Chain(sent)));
    });
    user.become(onB);
    later.complete();
    await left;
    expect(sent, ['b.test']);
  });

  test('a response from A arriving on B is dropped, without a probe', () async {
    await open(onA);
    final sent = <String>[];
    final hold = Completer<void>();
    final pending = request(_Chain(sent, hold: hold.future));
    final expectation = expectLater(pending, changed);
    await Future<void>.delayed(Duration.zero);
    user.become(onB);
    hold.complete();
    await expectation;
    expect(_Online.probes, 0);
  });

  test('a request waiting for its turn is dropped', () async {
    await open(onA);
    final sent = <String>[];
    final hold = Completer<void>();
    final running = [
      for (var i = 0; i < 6; i++)
        expectLater(request(_Chain(sent, hold: hold.future)), changed)
    ];
    await Future<void>.delayed(Duration.zero);
    final waiting = expectLater(request(_Chain(sent)), changed);
    await Future<void>.delayed(Duration.zero);
    expect(sent, hasLength(6));
    user.become(onB);
    hold.complete();
    await Future.wait([...running, waiting]);
    expect(sent, everyElement('a.test'));
    expect(sent, hasLength(6));
  });

  test('signing out does not drop a request', () async {
    await open(onA);
    final sent = <String>[];
    await request(_Chain(sent, onSent: () => user.become(null)));
    expect(sent, ['a.test']);
    // Sans compte (écran de connexion), rien n'est lié.
    expect(await onThisServer(ref(), (_) async => 1), 1);
  });

  test('a rebuild interrupted by a switch writes nothing', () async {
    await open(onA);
    server.onRequest = () => user.become(onB);
    await container.read(viewingBackfillProvider).rebuild();
    expect(await container.read(viewingLogStoreProvider)!.all(), isEmpty);
    server.onRequest = null;
    await container.read(viewingBackfillProvider).rebuild();
    expect(
        (await container.read(viewingLogStoreProvider)!.all()).single.localKey,
        'jellyfin:b:film');
  });

  test('a refresh queued on A does not ask B', () async {
    await open(onA);
    final film = ItemBaseModel.fromBaseDto(server._film, ref());
    final refresh = container.read(viewingBackfillProvider).refresh(film);
    user.become(onB);
    await refresh;
    expect(server.asked, isEmpty);
  });

  test('a séance is never noted on another server', () async {
    await open(onA);
    final recorder = container.read(viewingRecorderProvider);
    const hour = 36000000000;
    recorder.started('film', 0);
    user.become(onB);
    await recorder.stopped('film', hour);
    expect(server.asked, isEmpty);
    expect(await container.read(viewingLogStoreProvider)!.all(), isEmpty);
  });

  test('a queue drained on A keeps its entries, without a failure', () async {
    await open(onA);
    for (final item in ['un', 'deux']) {
      await db.enqueuePlaybackEvent(
          itemId: item,
          eventType: PlaybackQueueEventType.stop,
          positionTicks: 1);
    }
    server.onRequest = () {
      user.become(onB);
      // Ce que lève une requête dont la réponse arrive chez l'autre.
      throw const ServerChangedException();
    };
    await container
        .read(playbackReportQueueWorkerProvider.notifier)
        .drainQueue();
    while (server.asked.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(server.asked, hasLength(1));
    user.become(onA);
    final left = await db.getPendingPlaybackEvents.get();
    expect(left, hasLength(2));
    expect(left.map((e) => e.attempts), everyElement(0));
  });

  test('a Letterboxd import started on A marks nothing on B', () async {
    await open(onA);
    final sub = container.listen(letterboxdImportProvider, (_, __) {});
    addTearDown(sub.close);
    final onAImport = container.read(letterboxdImportProvider.notifier);
    expect(onAImport.isCurrent(), isTrue);
    user.become(onB);
    expect(onAImport.isCurrent(), isFalse);
    expect(container.read(letterboxdImportProvider.notifier),
        isNot(same(onAImport)));
    expect(server.asked, isEmpty);
  });

  test('a film rated during its credits is marked seen once stopped', () async {
    await open(onA);
    server.played = false;
    final ratings = container.read(endRatingsProvider);
    final film = ItemBaseModel.fromBaseDto(server._film, ref());
    await ratings.rate(film, 9);
    expect(
        container
            .read(kinosRatingsProvider)[playedRatingIdentity(
                film, container.read(activeServerKeyProvider))]
            ?.value,
        9);
    // Rien au serveur avant l'arrêt ; la séance, elle, est entière.
    expect(server.asked, isEmpty);
    final recorder = container.read(viewingRecorderProvider);
    recorder.sessionForTest('film', DateTime(2026, 5, 4, 21));
    final noted = recorder.stopped('film', 36000000000);
    await ratings.reported('film');
    await noted;
    final log = container.read(viewingLogStoreProvider)!;
    expect((await log.all()).single.completed, isTrue);
    const mark = #usersUserIdPlayedItemsItemIdPost;
    expect(server.asked.where((s) => s == mark), hasLength(1));
    // Un second rapport ne marque pas deux fois, ni un film déjà vu.
    await ratings.reported('film');
    await ratings.rate(film, 8);
    await ratings.reported('film');
    expect(server.asked.where((s) => s == mark), hasLength(1));
    // Noté sur A, rapporté une fois B ouvert : rien n'est marqué sur B.
    server.played = false;
    await ratings.rate(film, 7);
    user.become(onB);
    await ratings.reported('film');
    expect(server.asked.where((s) => s == mark), hasLength(1));
  });

  test('a film left before its first frame is not noted', () async {
    await open(onA);
    final recorder = container.read(viewingRecorderProvider);
    recorder.sessionForTest('film', DateTime(2026, 5, 4, 21));
    recorder.forget('film');
    // L'arrêt porte la reprise, une heure : ce n'est pas une heure regardée.
    await recorder.stopped('film', 36000000000);
    expect(await container.read(viewingLogStoreProvider)!.all(), isEmpty);
  });

  test('a film stopped right before leaving is noted', () async {
    await open(onA);
    final recorder = container.read(viewingRecorderProvider);
    const hour = 36000000000;
    recorder.sessionForTest('film', DateTime(2026, 5, 4, 21));
    // Comme le rapport d'arrêt : sans attendre.
    unawaited(recorder.stopped('film', hour));
    await recorder.settled();
    final log = container.read(viewingLogStoreProvider)!;
    user.become(null);
    expect((await log.all()).single.sources, {ViewingSource.kinos});
    // Un serveur muet ne retient personne.
    user.become(onA);
    server.hold = Completer<void>();
    recorder.sessionForTest('film', DateTime(2026, 5, 5, 21));
    unawaited(recorder.stopped('film', hour));
    await recorder.settled(limit: const Duration(milliseconds: 20));
    server.hold!.complete();
    await recorder.settled();
  });
}
