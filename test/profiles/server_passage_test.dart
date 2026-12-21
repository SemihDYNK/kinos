import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/opening_server_view.dart';
import 'package:kinos/profiles/servers/server_passage.dart';
import 'package:kinos/profiles/servers/server_switcher.dart';
import 'package:kinos/providers/dashboard/hero_items_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/poster_defaults.dart';
import 'package:kinos/widgets/navigation_scaffold/components/catalog_navigation_bar.dart';

import 'kinos_profile_test.dart' show TestUser, account;

/// Cf. `servers_screen_test.dart`.
const _shots = String.fromEnvironment('SERVERS_PNG');

final here = account('a', 'moi');
final there = ProfileServer.of(account('b', 'moi-chez-b'));
final elsewhere = ProfileServer.of(account('c', 'moi-chez-c'));

class _Switcher extends ServerSwitcher {
  static final chosen = <String>[];
  static var answer = Completer<bool>();
  @override
  Future<bool> switchTo(ProfileServer server) {
    chosen.add(server.serverId);
    return answer.future;
  }
}

/// Comme dans l'app : la barre du haut entoure les pages de [HomeRoute].
class _Router extends RootStackRouter {
  static Widget old = const SizedBox();
  static Widget home = const SizedBox();
  @override
  List<AutoRoute> get routes => [
        AutoRoute(
            initial: true,
            path: '/',
            page: PageInfo(HomeRoute.name,
                builder: (_) => AutoRouter(
                    builder: (context, child) =>
                        Scaffold(body: CatalogNavigationBar(child: child)))),
            children: [
              AutoRoute(
                  initial: true,
                  path: 'details',
                  page: PageInfo(DetailsRoute.name, builder: (_) => old)),
              AutoRoute(
                  path: 'dashboard',
                  page: PageInfo(DashboardRoute.name, builder: (_) => home)),
            ]),
      ];
}

void main() {
  late WidgetRef widgetRef;
  late BuildContext pageContext;
  late ProviderContainer container;

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => Directory.systemTemp.path);
    if (_shots.isEmpty) return;
    final fonts =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final family in fonts) {
      final loader = FontLoader(family['family'] as String);
      for (final font in family['fonts'] as List) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
  });

  Future<_Router> show(WidgetTester tester, {bool still = false}) async {
    _Switcher.chosen.clear();
    _Switcher.answer = Completer();
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userProvider.overrideWith(() => TestUser(here)),
      serverSwitcherProvider.overrideWith(_Switcher.new),
      heroItemsProvider.overrideWith((ref) async => const []),
    ]);
    addTearDown(container.dispose);
    final coast = FileImage(File('test/widgets/fixtures/home/coast.png'));
    // Chargée avant l'horloge du test, qui la bloquerait.
    await tester.runAsync(() {
      final loaded = Completer<void>();
      coast
          .resolve(ImageConfiguration.empty)
          .addListener(ImageStreamListener((_, __) {
        if (!loaded.isCompleted) loaded.complete();
      }));
      return loaded.future;
    });
    Widget page(String title, {bool flip = false}) =>
        Consumer(builder: (context, ref, _) {
          if (!flip) {
            widgetRef = ref;
            pageContext = context;
          }
          return Stack(fit: StackFit.expand, children: [
            Transform.flip(
                flipX: flip, child: Image(image: coast, fit: BoxFit.cover)),
            Align(
                alignment: Alignment.centerLeft,
                child: Text(title, style: AppTypography.heroEditorial)),
          ]);
        });
    _Router.old = page('Ancien');
    _Router.home = page('Nouveau', flip: true);
    final router = _Router();
    addTearDown(router.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
            theme: buildAppTheme(),
            locale: const Locale('fr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router.config(),
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: still),
                child: AdaptiveLayout(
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
                    child: child!)))));
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> run(WidgetTester tester, int milliseconds) async {
    for (var t = 0; t < milliseconds; t += 20) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> shot(WidgetTester tester, String name) async {
    if (_shots.isEmpty) return;
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile(File('$_shots/$name.png').absolute.uri));
  }

  testWidgets('the server only changes once the glass is shut', (tester) async {
    await show(tester);
    final opened = openServer(pageContext, widgetRef, there);
    await run(tester, 320);
    await shot(tester, 'lames-1');
    expect(_Switcher.chosen, isEmpty);
    expect(find.text('Ancien'), findsOneWidget);
    await run(tester, 1000);
    // Fermées : l'accueil a pris la place, le nom du serveur est écrit.
    expect(_Switcher.chosen, ['b']);
    expect(find.text('Ancien'), findsNothing);
    expect(find.text('SERVEUR B'), findsOneWidget);
    await shot(tester, 'lames-2');

    // Un serveur lent : on le dit, et le verre reste fermé.
    double slow() => tester
        .widget<AnimatedOpacity>(find.ancestor(
            of: find.text('Ouverture du serveur…'),
            matching: find.byType(AnimatedOpacity)))
        .opacity;
    expect(slow(), 0);
    await run(tester, 2000);
    expect(slow(), 1);
    expect(find.text('SERVEUR B'), findsOneWidget);

    // Il répond, mais l'accueil se lit encore.
    final home = Completer<void>();
    container.read(serverPassageProvider).home = home.future;
    _Switcher.answer.complete(true);
    expect(await opened, isTrue);
    await run(tester, 1500);
    expect(find.text('SERVEUR B'), findsOneWidget);
    home.complete();
    await run(tester, 860);
    await shot(tester, 'lames-3');
    expect(find.text('SERVEUR B'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('SERVEUR B'), findsNothing);
    expect(find.text('Nouveau'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Le cache d'images se range dix secondes après la photo du profil.
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('a home that fails still lets the glass open', (tester) async {
    await show(tester);
    openServer(pageContext, widgetRef, there).ignore();
    await run(tester, 800);
    container.read(serverPassageProvider).home =
        Future<void>.error(StateError('hors ligne'))..ignore();
    _Switcher.answer.complete(true);
    await run(tester, 3000);
    expect(find.text('SERVEUR B'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a home that never answers does not keep the glass shut',
      (tester) async {
    await show(tester);
    openServer(pageContext, widgetRef, there).ignore();
    await run(tester, 800);
    container.read(serverPassageProvider).home = Completer<void>().future;
    _Switcher.answer.complete(true);
    await run(tester, 4000);
    expect(find.text('SERVEUR B'), findsOneWidget);
    await run(tester, 6500);
    expect(find.text('SERVEUR B'), findsNothing);
  });

  testWidgets('another choice during the wait takes over', (tester) async {
    await show(tester);
    final passage = container.read(serverPassageProvider);
    openServer(pageContext, widgetRef, there).ignore();
    await run(tester, 1200);
    passage.close(elsewhere.label).ignore();
    await run(tester, 900);
    expect(find.text('SERVEUR B'), findsNothing);
    expect(find.text('SERVEUR C'), findsOneWidget);
    _Switcher.answer.complete(true);
    await run(tester, 3000);
    expect(find.text('SERVEUR C'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion: the name, without the blades moving',
      (tester) async {
    await show(tester, still: true);
    openServer(pageContext, widgetRef, there).ignore();
    await run(tester, 80);
    expect(_Switcher.chosen, ['b']);
    expect(find.text('SERVEUR B'), findsOneWidget);
    _Switcher.answer.complete(true);
    await run(tester, 200);
    expect(find.text('SERVEUR B'), findsNothing);
    await tester.pump(const Duration(seconds: 2));
  });
}
