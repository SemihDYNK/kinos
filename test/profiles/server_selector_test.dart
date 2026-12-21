import 'dart:convert';
import 'dart:io';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/arr/providers/arr_providers.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_switcher.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/widgets/navigation_scaffold/components/side_navigation_bar.dart';

import '../widgets/catalog_navigation_test.dart' show CatalogRouter;
import '../widgets/seerr_discovery_section_test.dart' show shell;
import '../widgets/side_navigation_style_test.dart' show FakeArrStore;
import 'kinos_profile_test.dart' show TestUser, account;

/// Cf. `servers_screen_test.dart`.
const _shots = String.fromEnvironment('SERVERS_PNG');

final a = account('a', 'moi');
final b = account('b', 'moi-chez-b');

class _Switcher extends ServerSwitcher {
  static final chosen = <String>[];
  @override
  Future<bool> switchTo(ProfileServer server) async {
    chosen.add(server.serverId);
    return true;
  }
}

void main() {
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

  Future<RootStackRouter> show(WidgetTester tester,
      {required bool several}) async {
    _Switcher.chosen.clear();
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = CatalogRouter();
    addTearDown(router.dispose);
    await router.navigate(LibrarySearchRoute());
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      userProvider.overrideWith(() => TestUser(a)),
      arrCredentialsStoreProvider
          .overrideWithValue(const FakeArrStore(configured: false)),
      sideBarForceCollapsedProvider.overrideWith((ref) => false),
      serverSwitcherProvider.overrideWith(_Switcher.new),
    ]);
    addTearDown(container.dispose);
    if (several) {
      await container.read(profilesProvider.notifier).save(
          KinosProfile.single(a)
              .copyWith(servers: [ProfileServer.of(a), ProfileServer.of(b)]));
    }
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: StackRouterScope(
            controller: router,
            stateHash: 0,
            child: shell(const SliverToBoxAdapter(
                child: SizedBox(
                    height: 800,
                    child: SideNavigationRail(child: SizedBox.expand())))))));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('one server: no selector', (tester) async {
    await show(tester, several: false);
    expect(find.byIcon(AppIcons.servers), findsNothing);
  });

  testWidgets('arrows and Enter switch server, then open the home',
      (tester) async {
    final router = await show(tester, several: true);
    // Atteint au clavier, comme le reste de la barre.
    final row = find.byIcon(AppIcons.servers);
    expect(row, findsOneWidget);
    Focus.of(tester.element(row)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Serveur a'), findsOneWidget);
    expect(find.text('Serveur b'), findsOneWidget);
    if (_shots.isNotEmpty) {
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile(File('$_shots/selecteur.png').absolute.uri));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_Switcher.chosen, ['b']);
    expect(router.current.name, DashboardRoute.name);
  });
}
