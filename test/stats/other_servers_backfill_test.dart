import 'package:chopper/chopper.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/stats/other_servers_backfill.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/stats/viewing_recorder.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account;

final a = account('a', 'moi', token: 'jeton-a');
final b = account('b', 'moi-b', token: 'jeton-b');
final c = account('c', 'moi-c', token: 'jeton-c');
final profile = KinosProfile.single(a).copyWith(servers: [
  for (final account in [a, b, c]) ProfileServer.of(account)
]);

class _Accounts implements SharedUtility {
  @override
  Future<List<AccountModel>> getAccounts() async => [a, b, c];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Le Jellyfin d'un compte : [films] films vus, ou une panne.
class _Remote implements JellyfinOpenApi {
  _Remote(this.token, this.calls);
  final String token;
  final List<(String, String?, int?)> calls;
  int status = 200;
  int films = 1;
  void Function()? onRequest;

  @override
  dynamic noSuchMethod(Invocation call) {
    if (call.memberName != #usersUserIdItemsGet) {
      return super.noSuchMethod(call);
    }
    return _answer(call.namedArguments);
  }

  Future<Response<BaseItemDtoQueryResult>> _answer(
      Map<Symbol, dynamic> args) async {
    final start = args[#startIndex] as int;
    final kind = (args[#includeItemTypes] as List<BaseItemKind>).single;
    calls.add((token, args[#userId] as String?, start));
    onRequest?.call();
    if (status != 200) return Response(http.Response('', status), null);
    return Response(
        http.Response('', 200),
        BaseItemDtoQueryResult(items: [
          if (kind == BaseItemKind.movie)
            for (var i = start; i < films && i < start + 200; i++)
              BaseItemDto(
                  id: '$token-$i',
                  name: '$token $i',
                  type: kind,
                  userData: UserItemDataDto(
                      played: true, lastPlayedDate: DateTime.utc(2026, 5, 4)))
        ]));
  }
}

void main() {
  late ProviderContainer container;
  late TestUser user;
  late Map<String, _Remote> remotes;
  late List<(String, String?, int?)> calls;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    user = TestUser(a);
    calls = [];
    remotes = {
      for (final account in [a, b, c])
        account.id: _Remote(account.credentials.token, calls)
    };
    late AppDatabase db;
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      sharedUtilityProvider.overrideWithValue(_Accounts()),
      userProvider.overrideWith(() => user),
      offlineStateProvider.overrideWithValue(false),
      accountApiProvider.overrideWithValue((account) => remotes[account.id]!),
      appDatabaseProvider.overrideWith(
          (ref) => db = AppDatabase(ref, NativeDatabase.memory())),
    ]);
    container.read(appDatabaseProvider);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    container.read(userProvider);
    await container.read(profilesProvider.notifier).save(profile);
  });

  Future<void> run({bool force = false}) =>
      container.read(otherServersBackfillProvider).run(force: force);
  Future<Set<String?>> journal() async => {
        for (final e in await container.read(viewingLogStoreProvider)!.all())
          e.localKey
      };

  test('reads each inactive server with its own token and user id', () async {
    remotes[b.id]!.films = 250;
    await run();
    expect({for (final (token, user, _) in calls) (token, user)},
        {('jeton-b', 'moi-b'), ('jeton-c', 'moi-c')});
    // Par pages de 200.
    expect(calls, contains(('jeton-b', 'moi-b', 200)));
    final seen = await journal();
    expect(seen, hasLength(251));
    expect(
        seen, containsAll(['jellyfin:b:jeton-b-249', 'jellyfin:c:jeton-c-0']));
    calls.clear();
    // Relu il y a moins de douze heures : on le laisse tranquille.
    await run();
    expect(calls, isEmpty);
    remotes[b.id]!.films = 0;
    await run(force: true);
    expect(await journal(), {'jellyfin:c:jeton-c-0'});
  });

  test('a failing server keeps its séances, the others are read', () async {
    await run();
    remotes[b.id]!.status = 401;
    remotes[c.id]!.films = 2;
    final before = await container
        .read(serverReadStoreProvider)!
        .read(b.credentials.serverId);
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await run(force: true);
    expect(await journal(), {
      'jellyfin:b:jeton-b-0',
      'jellyfin:c:jeton-c-0',
      'jellyfin:c:jeton-c-1'
    });
    final dates = await container.read(serverReadDatesProvider.future);
    expect(dates['b'], before);
    expect(dates['c']!.isAfter(before!), isTrue);
    expect(dates.containsKey(''), isFalse);
  });

  test('another profile opened midway: nothing is written', () async {
    remotes[b.id]!.onRequest = () => user.become(account('z', 'quelqu\'un'));
    await run();
    expect(await journal(), isEmpty);
    user.become(a);
    expect(await journal(), isEmpty);
    expect(calls, hasLength(1));
  });

  test('a server of its own has nothing else to read', () async {
    await container.read(profilesProvider.notifier).remove(profile.id);
    await run(force: true);
    expect(calls, isEmpty);
  });

  test('reading B again keeps what Kinos noted there', () async {
    await container.read(viewingLogStoreProvider)!.add(ViewingEvent(
        identity: 'jellyfin:b:jeton-b-0',
        kind: 'movie',
        title: 'Film',
        at: DateTime(2026, 1, 1, 21),
        sources: const {ViewingSource.kinos},
        servers: const {'b'},
        jellyfinId: 'jeton-b-0',
        jellyfinServer: 'b'));
    remotes[b.id]!.films = 0;
    await run();
    expect(await journal(), {'jellyfin:b:jeton-b-0', 'jellyfin:c:jeton-c-0'});
  });
}
