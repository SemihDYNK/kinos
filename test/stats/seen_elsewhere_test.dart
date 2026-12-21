import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/letterboxd/letterboxd_providers.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/overview_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/library_index/library_index_provider.dart';
import 'package:kinos/recommendations/providers/recommendation_providers.dart';
import 'package:kinos/screens/shared/media/components/poster_overlays.dart';
import 'package:kinos/stats/seen_elsewhere.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/stats/viewing_recorder.dart';
import 'package:kinos/theme/app_theme.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account;

final onA = account('a', 'moi');
final onB = account('b', 'moi-chez-b');
final both = KinosProfile.single(onA)
    .copyWith(servers: [ProfileServer.of(onA), ProfileServer.of(onB)]);

ItemBaseModel title(BaseItemKind kind, String id, int tmdb,
    {bool played = false, String genre = 'Drame'}) {
  final item = ItemBaseModel.fromBaseDto(
      BaseItemDto(id: id, name: 'Titre $id', type: kind), null);
  return item.copyWith(
      overview: OverviewModel(
          providerIds: {'Tmdb': '$tmdb'}, genres: [genre], yearAired: 2020),
      userData: item.userData.copyWith(played: played));
}

ViewingEvent seen(int tmdb,
        {String server = '',
        bool completed = true,
        ViewingSource source = ViewingSource.kinos}) =>
    ViewingEvent(
        identity: 'tmdb:movie:$tmdb',
        kind: 'movie',
        title: 'Film $tmdb',
        at: DateTime(2026, 5, 4, 21),
        completed: completed,
        sources: {source},
        servers: source == ViewingSource.letterboxd ? null : {server},
        jellyfinId: 'chez-$server-$tmdb',
        jellyfinServer: server,
        tmdbId: tmdb);

final episodeOnA = ViewingEvent(
    identity: 'jellyfin:ep',
    kind: 'episode',
    title: 'Pilote',
    seriesTitle: 'Série',
    season: 1,
    episode: 2,
    at: DateTime(2026, 5, 4, 21),
    sources: const {ViewingSource.jellyfin},
    jellyfinId: 'ep',
    seriesTmdbId: 70);

final film = title(BaseItemKind.movie, 'film-b', 10);
final series = title(BaseItemKind.series, 'serie-b', 70);
final other = title(BaseItemKind.movie, 'autre-b', 12);

ItemBaseModel episode(int number) => ItemBaseModel.fromBaseDto(
    BaseItemDto(
        id: 'ep-b$number',
        name: 'Épisode',
        type: BaseItemKind.episode,
        seriesId: 'serie-b',
        parentIndexNumber: 1,
        indexNumber: number),
    null);

void main() {
  test('films and episodes, by the identifiers of the open server', () {
    final result =
        SeenElsewhere.of([seen(10), episodeOnA], [film, series, other], 'b');
    expect(result.marks(film), isTrue);
    expect(result.marks(other), isFalse);
    expect(result.marks(episode(2)), isTrue);
    expect(result.marks(episode(3)), isFalse);
    // Un épisode retire la série des découvertes, sans la dire vue.
    expect(result.knows('serie-b'), isTrue);
    expect(result.marks(series), isFalse);
  });

  test('a new séance here changes nothing', () {
    SeenElsewhere of(List<ViewingEvent> events) =>
        SeenElsewhere.of(events, [film, series, other], 'b');
    expect(of([seen(10), episodeOnA]),
        of([seen(10), episodeOnA, seen(12, server: 'b')]));
    expect(of([seen(10)]), isNot(of([seen(12)])));
  });

  test('what does not count', () {
    SeenElsewhere of(ViewingEvent event) =>
        SeenElsewhere.of([event], [film], 'b');
    // Vu ici, puis marqué non vu : la marque habituelle décide seule.
    expect(of(seen(10, server: 'b')).films, isEmpty);
    expect(of(seen(10, completed: false)).films, isEmpty);
    expect(of(seen(10, source: ViewingSource.letterboxd)).films, isEmpty);
    // Vu aussi ici : la marque habituelle seulement.
    final played = title(BaseItemKind.movie, 'film-b', 10, played: true);
    expect(SeenElsewhere.of([seen(10)], [played], 'b').marks(played), isFalse);
  });

  Future<ProviderContainer> open(AccountModel user,
      {required KinosProfile profile}) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    late AppDatabase db;
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userProvider.overrideWith(() => TestUser(user)),
      appDatabaseProvider.overrideWith(
          (ref) => db = AppDatabase(ref, NativeDatabase.memory())),
      libraryIndexProvider
          .overrideWith((ref) => Stream.value([film, series, other])),
      letterboxdSnapshotProvider
          .overrideWithValue(const AsyncData(LetterboxdSnapshot())),
      playedItemsProvider.overrideWith((ref) async => []),
      resumableItemsProvider.overrideWith((ref) async => []),
      unwatchedLibraryProvider
          .overrideWith((ref) async => [film, series, other]),
    ]);
    container
      ..read(appDatabaseProvider)
      ..read(userProvider);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    await container.read(profilesProvider.notifier).save(profile);
    await container
        .read(viewingLogStoreProvider)!
        .addAll([seen(10), episodeOnA]);
    return container;
  }

  test('seen on A: out of the candidates, still in the tastes', () async {
    final container = await open(onB, profile: both);
    final library = [film, series, other];
    final result = await container
        .read(FutureProvider((ref) => readSeenElsewhere(ref, library)).future);
    expect(result.films.keys, ['film-b']);
    expect(result.asPlayed(library).single.userData.played, isTrue);
    // Le titre du serveur n'est pas modifié.
    expect(film.userData.played, isFalse);

    container.listen(recommendationResultProvider, (_, __) {});
    final recommended =
        await container.read(recommendationResultProvider.future);
    expect(recommended.candidates.map((c) => c.item.id), ['autre-b'],
        reason: 'le goût pour le drame vient du film vu chez A');
  });

  test('one server: nothing changes', () async {
    final container = await open(onA, profile: KinosProfile.single(onA));
    final result = await container
        .read(FutureProvider((ref) => readSeenElsewhere(ref, [film])).future);
    expect(result.films, isEmpty);
    container.listen(seenElsewhereProvider, (_, __) {});
    await pumpEventQueue();
    expect(container.read(seenElsewhereProvider).films, isEmpty);
  });

  testWidgets('the badge, and the usual mark once seen here', (tester) async {
    Future<void> show(ItemBaseModel item) => tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [
          seenElsewhereProvider.overrideWithValue(
              SeenElsewhere(films: {'film-b': DateTime(2026)}))
        ],
        child: MaterialApp(
            theme: buildAppTheme(),
            locale: const Locale('fr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: UnplayedWatchedOverlay(poster: item))));
    await show(film);
    await tester.pumpAndSettle();
    expect(find.text('Déjà vu'), findsOneWidget);
    await show(other);
    await tester.pumpAndSettle();
    expect(find.text('Déjà vu'), findsNothing);
    await show(title(BaseItemKind.movie, 'film-b', 10, played: true));
    await tester.pumpAndSettle();
    expect(find.text('Déjà vu'), findsNothing);
  });
}
