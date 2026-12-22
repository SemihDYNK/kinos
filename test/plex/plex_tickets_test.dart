import 'package:auto_route/auto_route.dart';
import 'package:chopper/chopper.dart' hide Level;
import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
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
import 'package:kinos/stats/history/history_ticket.dart';
import 'package:kinos/stats/seen_elsewhere.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/poster_defaults.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account;
import '../widgets/catalog_navigation_test.dart' show CatalogRouter;
import 'plex_support.dart';

final _jellyfin = account('a', 'moi', url: 'https://a.test');
final _plex = plexAccount();
const _server = 'plex-abc';

final _both = KinosProfile.single(_jellyfin)
    .copyWith(servers: [ProfileServer.of(_jellyfin), ProfileServer.of(_plex)]);

ItemBaseModel _film(String id, int tmdb) => ItemBaseModel.fromBaseDto(
        BaseItemDto(id: id, name: 'Titre $id', type: BaseItemKind.movie), null)
    .copyWith(overview: OverviewModel(providerIds: {'Tmdb': '$tmdb'}));

/// Une séance lue dans l'historique de Plex ; sans [id], le titre a été
/// retiré du serveur.
ViewingEvent _seen(String? id,
        {int? tmdb,
        String server = _server,
        ViewingSource source = ViewingSource.jellyfin}) =>
    ViewingEvent(
        identity: tmdb == null ? 'plex:Rivage|2001' : 'tmdb:movie:$tmdb',
        kind: 'movie',
        title: 'Rivage',
        at: DateTime(2026, 5, 4, 21),
        sources: {source},
        servers: {server},
        jellyfinId: id,
        jellyfinServer: server,
        tmdbId: tmdb,
        year: 2001);

class _Accounts implements SharedUtility {
  @override
  Future<List<AccountModel>> getAccounts() async => [_jellyfin, _plex];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Un serveur qui note ce qu'on lui demande.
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
      return Future.value(Response(http.Response('', 200), _film(id, 99)));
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
    ref.read(userProvider.notifier).state =
        server.matches(_plex) ? _plex : _jellyfin;
    return true;
  }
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

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  setUp(_Server.asked.clear);

  Future<ProviderContainer> open(AccountModel user) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      sharedUtilityProvider.overrideWithValue(_Accounts()),
      userProvider.overrideWith(() => TestUser(user)),
      jellyApiProvider.overrideWith(_Api.new),
      serverSwitcherProvider.overrideWith(_Switcher.new),
      libraryIndexProvider
          .overrideWith((ref) => Stream.value([_film('ici', 10)])),
      imageLoadsProvider.overrideWithValue((_) async => true),
      seanceFilmProvider.overrideWith((ref, id) async => null),
      seanceTintProvider.overrideWith((ref, key) async => AppColors.surface),
      seanceZonesProvider.overrideWith((ref, key) async => const []),
      seanceLooksProvider.overrideWith((ref) async => const {}),
    ]);
    addTearDown(container.dispose);
    container.read(userProvider);
    await container.read(profilesProvider.notifier).save(_both);
    return container;
  }

  Future<void> show(WidgetTester tester, ProviderContainer container,
      _Router router, Widget page) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(router.dispose);
    _Router.page = Center(child: page);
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
  }

  Seance seance(ViewingEvent event) =>
      Seance(event: event, venue: SeanceVenue.home, number: 1);
  Widget tile(ViewingEvent event, {VoidCallback? onOpen}) => SeanceTile(
      seance: seance(event),
      serial: null,
      items: const {},
      chosen: const {},
      onOpen: onOpen ?? () {});

  testWidgets('le verso dit « Plex » ; Jellyfin et Kinos ne changent pas',
      (tester) async {
    for (final (event, reader) in [
      (_seen('10', tmdb: 1), 'Plex'),
      (_seen(null), 'Plex'),
      (_seen('x', tmdb: 1, server: ''), 'Jellyfin'),
      (_seen('10', tmdb: 1, source: ViewingSource.kinos), 'Kinos'),
    ]) {
      final container = await open(_jellyfin);
      await show(
          tester,
          container,
          _Router(),
          Consumer(
              builder: (context, ref, _) => SeanceTicket(
                  seance: watchResolvedSeance(ref, seance(event),
                      items: const {}, chosen: const {}),
                  tint: AppColors.surface,
                  layout: TicketLayout.verso,
                  size: const Size(300, 450))));
      for (final name in ['Plex', 'Jellyfin', 'Kinos']) {
        expect(find.text(name), name == reader ? findsOneWidget : findsNothing);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('le serveur d’origine du profil peut être un Plex', () {
    final resolver =
        ServerItemResolver(serverKey: '', profile: KinosProfile.single(_plex));
    expect(resolver.seenOnPlex(_seen('10', server: '')), isTrue);
    expect(resolver.seenOnPlex(_seen('10', server: 'b')), isFalse);
  });

  test('vu sur Plex, ouvert sur Jellyfin : « Déjà vu », l’état intact', () {
    final here = _film('ici', 10), other = _film('autre', 11);
    final seen = SeenElsewhere.of([_seen('777', tmdb: 10)], [here, other], '');
    expect(seen.marks(here), isTrue);
    expect(seen.marks(other), isFalse);
    expect(here.userData.played, isFalse);
    // Et l'inverse : vu sur Jellyfin, ouvert sur Plex.
    expect(
        SeenElsewhere.of([_seen('x', tmdb: 10, server: '')], [here], _server)
            .marks(here),
        isTrue);
  });

  testWidgets('« Ouvrir sur » passe à Plex et ouvre le bon titre',
      (tester) async {
    final container = await open(_jellyfin);
    final router = _Router();
    await show(tester, container, router, tile(_seen('777', tmdb: 11)));
    await tester.tap(find.byType(SeanceTile),
        buttons: kSecondaryButton, warnIfMissed: false);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Ouvrir sur'));
    await tester.pumpAndSettle();
    expect(container.read(userProvider)!.credentials.serverId, _server);
    expect(_Server.asked.last, '$_server:777');
    expect(router.topRoute.argsAs<DetailsRouteArgs>().id, '777');
  });

  testWidgets('un titre retiré : un ticket sans affiche, et rien à ouvrir',
      (tester) async {
    final container = await open(_plex);
    var opened = 0;
    await show(tester, container, _Router(),
        tile(_seen(null), onOpen: () => opened++));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(SeanceTile), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(opened, 1);
    await tester.tap(find.byType(SeanceTile),
        buttons: kSecondaryButton, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Vu à la maison'), findsOneWidget);
    expect(find.text('Ouvrir la fiche'), findsNothing);
    expect(find.textContaining('Ouvrir sur'), findsNothing);
    expect(tester.takeException(), isNull);
    // Rien n'est demandé au serveur pour un titre qu'il n'a plus.
    expect(_Server.asked, isEmpty);
  });
}
