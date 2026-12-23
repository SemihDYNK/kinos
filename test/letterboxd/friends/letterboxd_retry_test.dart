import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kinos/letterboxd/friends/letterboxd_friends_client.dart';
import 'package:kinos/letterboxd/friends/letterboxd_friends_dialog.dart';
import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart';
import 'package:kinos/letterboxd/friends/letterboxd_friends_store.dart';
import 'package:kinos/letterboxd/letterboxd_providers.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/theme/app_theme.dart';

import '../../widgets/seerr_discovery_section_test.dart' show TestUser;

void main() {
  late ProviderContainer container;
  late LetterboxdFriendsStore store;
  late List<String> asked;

  Future<void> start() async {
    asked = [];
    container = ProviderContainer(overrides: [
      userProvider.overrideWith(TestUser.new),
      offlineStateProvider.overrideWithValue(false),
      letterboxdScopeProvider.overrideWith((ref) => 'letterboxd:v1:test'),
      appDatabaseProvider
          .overrideWith((ref) => AppDatabase(ref, NativeDatabase.memory())),
      letterboxdFriendsClientProvider.overrideWithValue(LetterboxdFriendsClient(
          spacing: Duration.zero,
          backgroundSpacing: Duration.zero,
          client: MockClient((request) async {
            asked.add(request.url.path);
            return http.Response('', 403,
                headers: {'cf-mitigated': 'challenge'});
          }))),
    ]);
    container.listen(letterboxdFriendsSyncProvider, (_, __) {});
    container.listen(letterboxdDiarySyncProvider, (_, __) {});
    store = container.read(letterboxdFriendsStoreProvider)!;
    await store.saveAccount(const LetterboxdFriendsAccount(username: 'ana'));
    // Une pause gardée d'un lancement précédent.
    await store.savePause(DateTime.now().add(const Duration(hours: 5)));
  }

  /// Le journal part en même temps, sans être attendu.
  Future<void> journalDone() async {
    while (container.read(letterboxdDiarySyncProvider)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  Future<void> stop() async {
    await container.read(appDatabaseProvider).close();
    container.dispose();
  }

  test('a pause from an earlier launch is shown, and nobody is asked',
      () async {
    await start();
    addTearDown(stop);
    await container.read(letterboxdFriendsSyncProvider.notifier).sync();
    await journalDone();
    final state = container.read(letterboxdFriendsSyncProvider);
    expect(state.error, 'paused');
    expect(state.retried, isFalse);
    expect(asked, isNot(contains('/ana/following/')));
    // Le refus du journal au démarrage ne repousse pas le prochain essai.
    expect((await store.pausedUntil())!.difference(DateTime.now()).inHours,
        lessThan(6));
  });

  test('retrying by hand asks again, and a new refusal pauses again', () async {
    await start();
    addTearDown(stop);
    await container
        .read(letterboxdFriendsSyncProvider.notifier)
        .sync(force: true);
    await journalDone();
    final state = container.read(letterboxdFriendsSyncProvider);
    expect(asked, isNotEmpty);
    expect(state.error, 'paused');
    expect(state.retried, isTrue);
    expect((await store.pausedUntil())!.difference(DateTime.now()).inHours,
        greaterThan(20));
  });

  test('only a retry by hand lifts the pause for the journal', () async {
    await start();
    addTearDown(stop);
    final journal = container.read(letterboxdDiarySyncProvider.notifier);
    await journal.sync(force: true);
    expect(asked, hasLength(1));
    // En pause : la relecture après un film n'insiste pas.
    await journal.sync(force: true);
    expect(asked, hasLength(1));
    await journal.sync(retry: true);
    expect(asked, hasLength(2));
    expect(container.read(letterboxdDiaryRefreshProvider)?.kind,
        DiaryRefreshKind.paused);
    expect((await store.pausedUntil())!.difference(DateTime.now()).inHours,
        greaterThan(20));
  });

  test('the end of a pause says which day', () {
    final now = DateTime(2026, 12, 31, 14, 5);
    expect(
        letterboxdPauseEnd(DateTime(2026, 12, 31, 14, 35), now: now), '14:35');
    expect(letterboxdPauseEnd(DateTime(2027, 1, 1, 9, 5), now: now),
        'demain, 09:05');
    expect(letterboxdPauseEnd(DateTime(2027, 1, 3, 9, 5), now: now),
        '03/01, 09:05');
  });

  testWidgets('a refused account offers to retry now', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        letterboxdScopeProvider.overrideWith((ref) => null),
        letterboxdFriendsAccountProvider.overrideWith(
            (ref) async => const LetterboxdFriendsAccount(username: 'ana')),
        letterboxdFriendsSyncProvider.overrideWith((ref) => _Refused(ref)),
        userProvider.overrideWith(TestUser.new),
      ],
      child: MaterialApp(
          theme: buildAppTheme(density: AppDensity.desk),
          home: const Scaffold(body: LetterboxdFriendsPanel())),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Réessayer maintenant'), findsOneWidget);
    expect(find.text('Synchroniser maintenant'), findsNothing);
    expect(find.textContaining('Letterboxd refuse pour l\'instant'),
        findsOneWidget);
    await tester.tap(find.text('Réessayer maintenant'));
    await tester.pumpAndSettle();
    expect(_Refused.forced, isTrue);
  });
}

class _Refused extends LetterboxdFriendsSyncController {
  _Refused(super.ref) {
    state = LetterboxdFriendsSyncState(
        error: 'paused',
        pausedUntil: DateTime.now().add(const Duration(hours: 5)));
  }
  static bool? forced;
  @override
  Future<void> sync({bool force = false}) async => forced = force;
}
