import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/motion_input.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'dart:ui' as ui;
import 'dart:io';
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/arr/models/arr_credentials.dart';
import 'package:kinos/arr/models/arr_service.dart';
import 'package:kinos/arr/providers/arr_providers.dart';
import 'package:kinos/arr/services/arr_credentials_store.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kinos/providers/dashboard/catalog_navigation_provider.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:kinos/providers/views_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'catalog_navigation_test.dart' show Views, CatalogRouter;
import 'package:kinos/screens/shared/kinos_icon.dart';
import 'package:kinos/screens/shared/user_icon.dart';
import 'package:kinos/widgets/shared/scroll_pinned_back_button.dart';
import 'package:kinos/widgets/shared/scroll_glass.dart';
import 'package:kinos/widgets/navigation_scaffold/components/side_navigation_bar.dart';
import 'seerr_discovery_section_test.dart'
    show shell, TestUser, PendingDetailsRouter;

/// Coffre Arr sans plugin : Radarr configuré, ou rien.
class FakeArrStore implements ArrCredentialsStore {
  const FakeArrStore({this.configured = true});
  final bool configured;
  @override
  Future<ArrCredentials?> read(ArrService service) async =>
      configured && service == ArrService.radarr
          ? const ArrCredentials(baseUrl: 'https://radarr', apiKey: 'key')
          : null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => Directory.systemTemp.path);
  });
  testWidgets('scrolled, the back arrow stands below the K and still answers',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = CatalogRouter();
    addTearDown(router.dispose);
    await router.navigate(const DashboardRoute());
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    var backs = 0;
    await tester.pumpWidget(ProviderScope(
        overrides: [
          sharedUtilityProvider.overrideWith(
              (ref) => SharedUtility(ref: ref, sharedPreferences: preferences)),
          userProvider.overrideWith(TestUser.new),
        ],
        child: StackRouterScope(
            controller: router,
            stateHash: 0,
            child: shell(SliverToBoxAdapter(
                child: SizedBox(
                    height: 800,
                    child: SideNavigationRail(
                        child: ScrollPinnedBackButton(
                            restLeft: 200,
                            onBack: () => backs++,
                            child: const SingleChildScrollView(
                                key: ValueKey('page'),
                                child: SizedBox(
                                    height: 3000,
                                    width: double.infinity))))))))));
    await tester.pumpAndSettle();
    await tester.drag(
        find.byKey(const ValueKey('page')), const Offset(0, -500));
    await tester.pumpAndSettle();
    final arrow = tester.getRect(find.byIcon(Icons.arrow_back));
    final mark = tester.getRect(find.byType(KinosIcon));
    expect(arrow.top, greaterThan(mark.bottom));
    expect(arrow.center.dx, closeTo(mark.center.dx, 4));
    await tester.tap(find.byIcon(Icons.arrow_back));
    expect(backs, 1);
  });

  testWidgets(
      'home returns to all home and the logo expands the rail',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = CatalogRouter();
    addTearDown(router.dispose);
    await router.navigate(LibrarySearchRoute());
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
        overrides: [
          sharedUtilityProvider.overrideWith(
              (ref) => SharedUtility(ref: ref, sharedPreferences: preferences)),
          userProvider.overrideWith(TestUser.new),
          sideBarForceCollapsedProvider.overrideWith((ref) => false)
        ],
        child: StackRouterScope(
            controller: router,
            stateHash: 0,
            child: shell(const SliverToBoxAdapter(
                child: SizedBox(
                    height: 750,
                    child: SideNavigationRail(child: _ContentAnchor())))))));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
        tester.element(find.byType(SideNavigationRail)));
    container.read(catalogScopeProvider.notifier).state =
        (kind: BaseItemKind.movie, libraryId: null);
    final initiallyExpanded =
        container.read(clientSettingsProvider).expandSideBar;
    await tester.tap(find.byIcon(AppIcons.home));
    await tester.pumpAndSettle();
    expect(router.current.name, DashboardRoute.name);
    expect(container.read(catalogScopeProvider), allCatalog);
    expect(container.read(clientSettingsProvider).expandSideBar,
        initiallyExpanded);
    // Plus de chevron parmi les pages : le K règle la largeur.
    expect(find.byIcon(Icons.chevron_right), findsNothing);
    Future<void> toggle(String hint) async {
      expect(find.byTooltip(hint), findsOneWidget);
      await tester.tap(find.byTooltip(hint));
      await tester.pump();
    }

    final collapsedBounds = tester.getRect(find.byKey(railGlassKey));
    final settings = container.read(clientSettingsProvider.notifier);
    settings.toggleSideBar();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final openingBounds = tester.getRect(find.byKey(railGlassKey));
    expect(openingBounds.width, greaterThan(collapsedBounds.width));
    expect(openingBounds.width, lessThan(240));
    expect(
        tester.getTopLeft(find.byKey(const ValueKey('rail-content-anchor'))).dx,
        closeTo(openingBounds.width + AppNavigation.inset * 2, .01));
    final labelOpacity =
        find.ancestor(of: find.text('Accueil'), matching: find.byType(Opacity));
    expect(labelOpacity, findsOneWidget);
    expect(tester.widget<Opacity>(labelOpacity).opacity, lessThan(1));
    settings.toggleSideBar();
    await tester.pump();
    expect(tester.getRect(find.byKey(railGlassKey)).width,
        closeTo(openingBounds.width, .01));
    await tester.pump(const Duration(milliseconds: 40));
    await tester.pumpAndSettle();
    await toggle('Déplier la barre · Q');
    await tester.pumpAndSettle();
    expect(container.read(clientSettingsProvider).expandSideBar, isTrue);
    expect(find.byType(KinosWordmark), findsOneWidget);
    await toggle('Replier la barre · Q');
    await tester.pumpAndSettle();
    expect(container.read(clientSettingsProvider).expandSideBar, isFalse);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  for (final keyboard in [false, true]) {
    testWidgets(
        'rail expansion is immediate for ${keyboard ? 'keyboard' : 'reduced motion'}',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final router = PendingDetailsRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
          overrides: [
            sharedUtilityProvider.overrideWith((ref) =>
                SharedUtility(ref: ref, sharedPreferences: preferences)),
            userProvider.overrideWith(TestUser.new),
            sideBarForceCollapsedProvider.overrideWith((ref) => false),
          ],
          child: StackRouterScope(
            controller: router,
            stateHash: 0,
            child: shell(SliverToBoxAdapter(
                child: SizedBox(
              height: 750,
              child: Builder(
                  builder: (context) => MediaQuery(
                        data: MediaQuery.of(context)
                            .copyWith(disableAnimations: !keyboard),
                        child: const MotionInputBoundary(
                            child:
                                SideNavigationRail(child: SizedBox.expand())),
                      )),
            ))),
          )));
      await tester.pumpAndSettle();
      if (keyboard) await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      final container = ProviderScope.containerOf(
          tester.element(find.byType(SideNavigationRail)));
      container.read(clientSettingsProvider.notifier).toggleSideBar();
      await tester.pump();
      await tester.pump();
      expect(tester.getSize(find.byKey(railGlassKey)).width,
          AppNavigation.expandedWidth);
      final labelOpacity = find.ancestor(
          of: find.text('Accueil'), matching: find.byType(Opacity));
      expect(tester.widget<Opacity>(labelOpacity).opacity, 1);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  testWidgets('server libraries are directly reachable in the rail by keyboard',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = CatalogRouter();
    addTearDown(router.dispose);
    await router.navigate(const DashboardRoute());
    await tester.pumpWidget(ProviderScope(
        overrides: [
          userProvider.overrideWith(TestUser.new),
          viewsProvider.overrideWith(Views.new),
          sideBarForceCollapsedProvider.overrideWith((ref) => false)
        ],
        child: StackRouterScope(
            controller: router,
            stateHash: 0,
            child: shell(const SliverToBoxAdapter(
                child: SizedBox(
                    height: 750,
                    child: SideNavigationRail(child: SizedBox.expand())))))));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(router.current.name, LibrarySearchRoute.name);
    expect((router.current.args as LibrarySearchRouteArgs).parentId,
        ['animation']);
    // La nappe active reste plus large que haute, jamais un ovale debout.
    for (final pill in find.byType(NavGlow).evaluate()) {
      final size = (pill.renderObject! as RenderBox).size;
      expect(size.width, greaterThanOrEqualTo(size.height));
    }
    // Et chaque icône est au centre de sa pastille.
    for (final pill in find.byType(NavGlow).evaluate()) {
      final box = pill.renderObject! as RenderBox;
      final center = box.localToGlobal(box.size.center(Offset.zero));
      Element? stack;
      pill.visitAncestorElements((e) {
        if (e.widget is Stack) {
          stack = e;
          return false;
        }
        return true;
      });
      RenderBox? iconBox;
      void visit(Element e) {
        if (iconBox != null) return;
        if (e.widget is Icon) {
          iconBox = e.renderObject as RenderBox?;
          return;
        }
        e.visitChildren(visit);
      }

      stack!.visitChildren(visit);
      final iconCenter =
          iconBox!.localToGlobal(iconBox!.size.center(Offset.zero));
      expect((iconCenter.dy - center.dy).abs(), lessThan(1));
      expect((iconCenter.dx - center.dx).abs(), lessThan(1.5));
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  for (final configured in [false, true]) {
    testWidgets(
        'the Arr button is ${configured ? 'shown' : 'hidden'} when Arr is '
        '${configured ? '' : 'not '}configured', (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = PendingDetailsRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
          overrides: [
            userProvider.overrideWith(TestUser.new),
            sideBarForceCollapsedProvider.overrideWith((ref) => false),
            arrCredentialsStoreProvider
                .overrideWithValue(FakeArrStore(configured: configured)),
          ],
          child: StackRouterScope(
              controller: router,
              stateHash: 0,
              child: shell(const SliverToBoxAdapter(
                  child: SizedBox(
                      height: 750,
                      child: SideNavigationRail(child: SizedBox.expand())))))));
      await tester.pumpAndSettle();
      expect(find.byIcon(AppIcons.downloads),
          configured ? findsOneWidget : findsNothing);
      expect(find.byIcon(AppIcons.settings), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('short rail keeps Arr and footer reachable by arrow keys',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = PendingDetailsRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
        overrides: [
          userProvider.overrideWith(TestUser.new),
          sideBarForceCollapsedProvider.overrideWith((ref) => false),
          arrCredentialsStoreProvider.overrideWithValue(const FakeArrStore()),
        ],
        child: StackRouterScope(
            controller: router,
            stateHash: 0,
            child: shell(
                const SliverToBoxAdapter(
                    child: SizedBox(
                        height: 400,
                        child: SideNavigationRail(child: SizedBox.expand()))),
                textScale: 1.5))));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
    }
    final arr = tester.getRect(find.byIcon(AppIcons.downloads));
    final viewport = tester.getRect(find.byType(SingleChildScrollView));
    expect(viewport.contains(arr.topLeft), isTrue);
    expect(viewport.contains(arr.bottomRight), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    final settings = find.ancestor(
        of: find.byIcon(AppIcons.settings), matching: find.byType(Focus));
    expect(
        settings.evaluate().any((element) =>
            (element.widget as Focus).focusNode?.hasFocus ?? false),
        isTrue);
    final capsule = tester.getRect(find.byKey(railGlassKey));
    expect(capsule.contains(tester.getRect(find.byIcon(AppIcons.settings)).bottomRight),
        isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('collapsed rail has no background, expanded rail is glass',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = PendingDetailsRouter();
    addTearDown(router.dispose);
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final key = GlobalKey();
    const content = SliverToBoxAdapter(
        child: SizedBox(
            height: 750,
            child: SideNavigationRail(
                child: CustomPaint(
                    painter: _Stripes(), child: SizedBox.expand()))));
    await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: ProviderScope(
            overrides: [
              sharedUtilityProvider.overrideWith((ref) =>
                  SharedUtility(ref: ref, sharedPreferences: preferences)),
              userProvider.overrideWith(TestUser.new),
              sideBarForceCollapsedProvider.overrideWith((ref) => false)
            ],
            child: StackRouterScope(
                controller: router, stateHash: 0, child: shell(content)))));
    await tester.pumpAndSettle();
    Future<int> spread() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final bytes = await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        return data!;
      });
      final y = tester.getRect(find.byKey(railGlassKey)).top.round() + 14;
      final samples = [
        for (var x = 30; x < 46; x++) bytes!.getUint8((y * 1400 + x) * 4)
      ];
      return samples.reduce((a, b) => a > b ? a : b) -
          samples.reduce((a, b) => a < b ? a : b);
    }

    expect(await spread(), greaterThan(80),
        reason: 'repliée : les rayures restent nettes, aucun verre');
    ProviderScope.containerOf(tester.element(find.byType(SideNavigationRail)))
        .read(clientSettingsProvider.notifier)
        .toggleSideBar();
    await tester.pumpAndSettle();
    expect(await spread(), lessThan(8),
        reason: 'dépliée : le verre diffuse les rayures');
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  testWidgets('settings is the single bottom action in floating navigation',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final router = PendingDetailsRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
        overrides: [
          userProvider.overrideWith(TestUser.new),
          sideBarForceCollapsedProvider.overrideWith((ref) => false),
          arrCredentialsStoreProvider.overrideWithValue(const FakeArrStore()),
        ],
        child: StackRouterScope(
            controller: router,
            stateHash: 0,
            child: shell(const SliverToBoxAdapter(
                child: SizedBox(
                    height: 750,
                    child: SideNavigationRail(child: SizedBox.expand())))))));
    await tester.pumpAndSettle();
    // Le profil a sa bulle, en haut à droite.
    expect(find.byType(UserIcon), findsNothing);
    final settings = tester.getRect(find.byIcon(AppIcons.settings));
    final capsule = tester.getRect(find.byKey(railGlassKey));
    expect(capsule.center.dy,
        closeTo(tester.getRect(find.byType(SideNavigationRail)).center.dy, .5),
        reason: 'The pages must be centered on the window');
    expect(capsule.bottom, lessThan(720),
        reason:
            'The capsule must stop after its content rather than fill the viewport');
    expect(capsule.bottom - settings.bottom, lessThan(32));
    // Le K est seul dans le coin, hors de la barre ; aucun trait.
    expect(find.byType(Divider), findsNothing);
    expect(tester.getRect(find.byType(KinosIcon)).bottom,
        lessThan(capsule.top));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Téléchargements', findRichText: true), findsOneWidget,
        reason: 'Collapsed navigation must show its label at keyboard focus');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

class _Stripes extends CustomPainter {
  const _Stripes();
  @override
  void paint(Canvas canvas, Size size) {
    for (var x = 0.0; x < size.width; x += 4) {
      canvas.drawRect(
          Rect.fromLTWH(x, 0, 4, size.height),
          Paint()
            ..color = (x / 4).round().isEven ? Colors.white : Colors.black);
    }
  }

  @override
  bool shouldRepaint(_Stripes oldDelegate) => false;
}

class _ContentAnchor extends StatelessWidget {
  const _ContentAnchor();
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsetsDirectional.only(
            start: AdaptiveLayout.of(context).sideBarWidth),
        child: const Align(
            alignment: AlignmentDirectional.topStart,
            child: SizedBox(
                key: ValueKey('rail-content-anchor'), width: 20, height: 20)),
      );
}
