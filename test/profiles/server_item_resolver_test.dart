import 'package:auto_route/auto_route.dart';
import 'package:chopper/chopper.dart' hide Level;
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/overview_model.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_item_resolver.dart';
import 'package:kinos/profiles/servers/server_switcher.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/library_index/library_index_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/stats/history/history_model.dart';
import 'package:kinos/stats/history/history_providers.dart';
import 'package:kinos/stats/history/history_section.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/poster_defaults.dart';

import '../widgets/catalog_navigation_test.dart' show CatalogRouter;
import 'kinos_profile_test.dart' show TestUser, account;

final onA = account('a', 'moi', url: 'https://a.test');
final onB = account('b', 'moi-chez-b', url: 'https://b.test/jellyfin');
final both = KinosProfile.single(onA)
    .copyWith(servers: [ProfileServer.of(onA), ProfileServer.of(onB)]);

ItemBaseModel item(BaseItemKind kind, String id, int tmdb) =>
    ItemBaseModel.fromBaseDto(
            BaseItemDto(id: id, name: 'Titre $id', type: kind), null)
        .copyWith(overview: OverviewModel(providerIds: {'Tmdb': '$tmdb'}));

ViewingEvent film(String id, {String server = '', int? tmdb}) => ViewingEvent(
    identity: tmdb == null ? localIdentity(server, id) : 'tmdb:movie:$tmdb',
    kind: 'movie',
    title: 'Film $id',
    at: DateTime(2026, 5, 4, 21),
    sources: const {ViewingSource.kinos},
    servers: {server},
    jellyfinId: id,
    jellyfinServer: server,
    tmdbId: tmdb);

final episode = ViewingEvent(
    identity: 'jellyfin:ep-a',
    kind: 'episode',
    title: 'Pilote',
    seriesTitle: 'Série',
    season: 2,
    episode: 3,
    at: DateTime(2026, 5, 4, 21),
    sources: const {ViewingSource.kinos},
    jellyfinId: 'ep-a',
    seriesTmdbId: 70);

final libraryB = [
  item(BaseItemKind.movie, 'film-b', 10),
  item(BaseItemKind.series, 'serie-b', 70),
];

class _Accounts implements SharedUtility {
  @override
  Future<List<AccountModel>> getAccounts() async => [onA, onB];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Un Jellyfin qui note ce qu'on lui demande.
class _Server implements JellyService {
  _Server(this.ref);
  @override
  final Ref ref;
  static final asked = <String>[];

  @override
  dynamic noSuchMethod(Invocation call) {
    final open = ref.read(userProvider)?.credentials.serverId;
    if (call.memberName == #usersUserIdItemsItemIdGet) {
      final id = call.namedArguments[#itemId] as String;
      asked.add('$open:$id');
      return Future.value(
          Response(http.Response('', 200), item(BaseItemKind.movie, id, 99)));
    }
    if (call.memberName == #showsSeriesIdEpisodesGet) {
      asked.add('$open:${call.namedArguments[#seriesId]}'
          ':${call.namedArguments[#season]}');
      return Future.value(Response(
          http.Response('', 200),
          const BaseItemDtoQueryResult(items: [
            BaseItemDto(id: 'ep-b2', parentIndexNumber: 2, indexNumber: 2),
            BaseItemDto(id: 'ep-b3', parentIndexNumber: 2, indexNumber: 3),
            BaseItemDto(id: 'autre', parentIndexNumber: 0, indexNumber: 3),
          ])));
    }
    asked.add('$open:${call.memberName}');
    return Future<Response<dynamic>>.value(
        Response(http.Response('', 404), null));
  }
}

class _Api extends JellyApi {
  @override
  JellyService build() => _Server(ref);
}

class _Switcher extends ServerSwitcher {
  @override
  Future<bool> switchTo(ProfileServer server) async {
    ref.read(userProvider.notifier).state = server.matches(onA) ? onA : onB;
    return true;
  }
}

const _tmdb = SeanceFilm(poster: 'https://image.tmdb.org/t/p/w500/x.jpg');

void main() {
  late bool originUp;

  setUpAll(() => initializeDateFormatting('fr'));
  setUp(() {
    _Server.asked.clear();
    originUp = true;
  });

  Future<ProviderContainer> open(AccountModel user,
      {KinosProfile? profile, List<ItemBaseModel>? library}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      sharedUtilityProvider.overrideWithValue(_Accounts()),
      userProvider.overrideWith(() => TestUser(user)),
      jellyApiProvider.overrideWith(_Api.new),
      serverSwitcherProvider.overrideWith(_Switcher.new),
      libraryIndexProvider
          .overrideWith((ref) => Stream.value(library ?? libraryB)),
      imageLoadsProvider.overrideWithValue((_) async => originUp),
      seanceFilmProvider.overrideWith((ref, id) async => _tmdb),
      seanceTintProvider.overrideWith((ref, key) async => AppColors.surface),
      seanceZonesProvider.overrideWith((ref, key) async => const []),
      seanceLooksProvider.overrideWith((ref) async => const {}),
    ]);
    addTearDown(container.dispose);
    container.read(userProvider);
    await container.read(profilesProvider.notifier).save(profile ?? both);
    return container;
  }

  Future<ServerItemResolver> resolver(ProviderContainer container) async {
    container.listen(serverItemResolverProvider, (_, __) {});
    await pumpEventQueue();
    return container.read(serverItemResolverProvider);
  }

  test('a film is found by TMDB id, else nowhere', () async {
    final r = await resolver(await open(onB));
    expect(r.knownId(film('film-a', tmdb: 10)), 'film-b');
    // Absent d'ici, ou sans identifiant commun : jamais celui de A.
    expect(r.knownId(film('film-a', tmdb: 11)), isNull);
    expect(r.knownId(film('film-b')), isNull);
    expect(await r.localId(film('film-a', tmdb: 11)), isNull);
    // Une séance de B garde le sien.
    expect(r.knownId(film('film-b', server: 'b', tmdb: 10)), 'film-b');
    expect(_Server.asked, isEmpty);
  });

  test('an episode is found by series, season and number', () async {
    final r = await resolver(await open(onB));
    expect(r.knownId(episode), isNull);
    expect(await r.localId(episode), 'ep-b3');
    expect(_Server.asked, ['b:serie-b:2']);
    final absent = await resolver(await open(onB, library: const []));
    expect(await absent.localId(episode), isNull);
  });

  test('the origin of a title, and its picture without a token', () async {
    final r = await resolver(await open(onA));
    final seen = film('film-b', server: 'b', tmdb: 11);
    expect(r.originOf(seen)!.server.serverId, 'b');
    expect(r.originImageUrl(seen),
        startsWith('https://b.test/jellyfin/Items/film-b/Images/Primary?'));
    expect(r.originImageUrl(seen, backdrop: true),
        contains('/Items/film-b/Images/Backdrop/0?'));
    expect(r.originImageUrl(seen), isNot(contains('jeton')));
    expect(r.originOf(film('film-a', tmdb: 10)), isNull);
    // Un serveur retiré du profil n'est plus une destination.
    expect(r.originOf(film('x', server: 'parti', tmdb: 11)), isNull);
  });

  test('one server: nothing is looked up', () async {
    final container = await open(onA, profile: KinosProfile.single(onA));
    final r = await resolver(container);
    expect(r.knownId(film('film-a', tmdb: 10)), 'film-a');
    expect(container.exists(libraryIndexProvider), isFalse);
  });

  test('the library of the server just left is never used', () async {
    final container = await open(onA);
    final own = [item(BaseItemKind.movie, 'film-a', 10)];
    final moving = ProviderContainer(parent: container, overrides: [
      libraryIndexProvider.overrideWith((ref) async* {
        if (ref.watch(userProvider)!.credentials.serverId == 'a') {
          yield own;
        } else {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          yield libraryB;
        }
      }),
      openLibraryProvider.overrideWith(OpenLibrary.new),
    ]);
    addTearDown(moving.dispose);
    moving.listen(openLibraryProvider, (_, __) {});
    await pumpEventQueue();
    expect(moving.read(openLibraryProvider), own);
    (container.read(userProvider.notifier) as TestUser).become(onB);
    expect(moving.read(openLibraryProvider), isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(moving.read(openLibraryProvider), libraryB);
  });

  test('a Letterboxd film that only A has is not in the library of B',
      () async {
    final r = await resolver(await open(onB));
    LetterboxdWork work(int tmdb, {String server = ''}) => LetterboxdWork(
        title: 'Film',
        year: 2020,
        jellyfinId: 'film-a',
        jellyfinServer: server,
        tmdbId: tmdb,
        traits: const []);
    expect(r.localWorkId(work(11)), isNull);
    expect(r.localWorkId(work(10)), 'film-b');
    expect(r.localWorkId(work(11, server: 'b')), 'film-a');
  });

  Future<(SeanceVisual, ProviderContainer)> ticket(
      WidgetTester tester, AccountModel user, ViewingEvent event) async {
    final container = await open(user);
    late SeanceVisual visual;
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: Consumer(builder: (context, ref, _) {
          visual = watchSeanceVisual(
              ref, Seance(event: event, venue: SeanceVenue.home, number: 1),
              items: const {}, chosen: const {});
          return const SizedBox();
        })));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    return (visual, container);
  }

  testWidgets('poster order: open server, origin, TMDB', (tester) async {
    // Ici aussi : celui d'ici, sans rien demander à A.
    var (visual, _) = await ticket(tester, onB, film('film-a', tmdb: 10));
    expect(visual.item!.id, 'film-b');
    expect(visual.origin, isNull);
    // Seulement chez A : son affiche, puis celle de TMDB.
    (visual, _) = await ticket(tester, onB, film('film-a', tmdb: 11));
    expect(visual.item, isNull);
    expect(visual.origin!.server.serverId, 'a');
    expect(visual.posterKeys, [
      startsWith('https://a.test/Items/film-a/Images/Primary'),
      _tmdb.poster
    ]);
    expect(visual.posterKey, visual.posterKeys.first);
    // A éteint : TMDB.
    originUp = false;
    (visual, _) = await ticket(tester, onB, film('film-a', tmdb: 11));
    expect(visual.posterKeys, [_tmdb.poster]);
    // Jamais l'identifiant de A demandé à B.
    expect(_Server.asked.where((a) => a.contains('film-a')), isEmpty);
  });

  testWidgets('Open on A switches, then opens the title', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = await open(onB);
    final router = _Router();
    addTearDown(router.dispose);
    final event = film('film-a', tmdb: 11);
    _Router.page = Consumer(
        builder: (context, ref, _) => Center(
            child: SeanceTile(
                seance:
                    Seance(event: event, venue: SeanceVenue.home, number: 1),
                serial: null,
                items: const {},
                chosen: const {},
                onOpen: () {})));
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
            theme: buildAppTheme(),
            locale: const Locale('fr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router.config(),
            builder: (context, child) => AdaptiveLayout(
                data: const AdaptiveLayoutModel(
                    viewSize: ViewSize.desktop,
                    layoutMode: LayoutMode.single,
                    inputDevice: InputDevice.pointer,
                    platform: TargetPlatform.linux,
                    isDesktop: true,
                    posterDefaults: PosterDefaults(size: 180, ratio: 2 / 3),
                    controller: {},
                    sideBarWidth: 0,
                    topBarHeight: 0,
                    statusBarHeight: 0),
                child: child!))));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SeanceTile),
        buttons: kSecondaryButton, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir la fiche'), findsNothing);
    await tester.tap(find.text('Ouvrir sur Serveur a'));
    await tester.pumpAndSettle();
    expect(container.read(userProvider)!.credentials.serverId, 'a');
    expect(_Server.asked.last, 'a:film-a');
    expect(router.topRoute.name, DetailsRoute.name);
    expect(router.topRoute.argsAs<DetailsRouteArgs>().id, 'film-a');
    // La page du serveur quitté n'est plus derrière : l'accueil l'a remplacée.
    expect(router.innerRouterOf(HomeRoute.name)!.stack.map((p) => p.name),
        [DashboardRoute.name, DetailsRoute.name]);
  });
}

/// Comme dans l'app : l'accueil et les fiches sont les pages de [HomeRoute].
class _Router extends CatalogRouter {
  static Widget page = const SizedBox();
  @override
  List<AutoRoute> get routes => [
        AutoRoute(
            initial: true,
            path: '/',
            page: PageInfo(HomeRoute.name, builder: (_) => const AutoRouter()),
            children: [
              AutoRoute(
                  path: 'details',
                  page: PageInfo(DetailsRoute.name,
                      builder: (_) => const SizedBox.shrink())),
              AutoRoute(
                  initial: true,
                  path: 'collection',
                  page: PageInfo(LibrarySearchRoute.name,
                      builder: (_) => Scaffold(body: page))),
              AutoRoute(
                  path: 'dashboard',
                  page: PageInfo(DashboardRoute.name,
                      builder: (_) => const SizedBox.shrink())),
            ]),
      ];
}
