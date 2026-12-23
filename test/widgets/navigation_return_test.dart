import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/widgets/navigation_scaffold/following_router.dart';
import 'package:kinos/widgets/shared/page_motion.dart';

class _Router extends RootStackRouter {
  @override
  List<AutoRoute> get routes => [
        AutoRoute(
            initial: true,
            path: '/',
            page: PageInfo('HomeRoute',
                builder: (_) => FollowingRouter(
                    builder: (context, child) => Column(children: [
                          Text('sur ${context.router.current.name}'),
                          Expanded(child: child),
                        ]))),
            children: [
              AutoRoute(
                  initial: true,
                  path: 'dashboard',
                  page: PageInfo(DashboardRoute.name,
                      builder: (_) => const SizedBox.expand())),
              CustomRoute(
                  path: 'details',
                  customRouteBuilder: mediaPageRoute,
                  page: PageInfo(DetailsRoute.name,
                      builder: (_) => const SizedBox.expand())),
            ]),
      ];
}

final _moved = GlobalKey();

void main() {
  Future<(_Router, StackRouter)> open(WidgetTester tester,
      {ValueNotifier<bool>? wrap}) async {
    final router = _Router();
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
        routerConfig: router.config(),
        builder: (context, child) => wrap == null
            ? child!
            : ValueListenableBuilder(
                valueListenable: wrap,
                builder: (_, on, __) {
                  final kept = KeyedSubtree(key: _moved, child: child!);
                  return on ? SizedBox.expand(child: kept) : kept;
                })));
    await tester.pumpAndSettle();
    return (router, router.innerRouterOf<StackRouter>('HomeRoute')!);
  }

  Future<void> back(WidgetTester tester, StackRouter inner) async {
    await inner.maybePop();
    await tester.pumpAndSettle();
    expect(inner.current.name, DashboardRoute.name);
    expect(find.text('sur DashboardRoute'), findsOneWidget);
  }

  Route<void> plain() =>
      PageRouteBuilder(pageBuilder: (_, __, ___) => const SizedBox.expand());

  testWidgets('simple', (tester) async {
    final (_, inner) = await open(tester);
    inner.push(DetailsRoute(id: 'a'));
    await tester.pumpAndSettle();
    await back(tester, inner);
  });
  testWidgets('film lancé sur la racine', (tester) async {
    final (router, inner) = await open(tester);
    inner.push(DetailsRoute(id: 'a'));
    await tester.pumpAndSettle();
    router.navigatorKey.currentState!.push(plain());
    await tester.pumpAndSettle();
    router.navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    await back(tester, inner);
  });
  testWidgets('fenêtre dans le routeur intérieur', (tester) async {
    final (_, inner) = await open(tester);
    inner.push(DetailsRoute(id: 'a'));
    await tester.pumpAndSettle();
    inner.navigatorKey.currentState!.push(plain());
    await tester.pumpAndSettle();
    inner.navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    await back(tester, inner);
  });
  testWidgets('retour pendant la transition', (tester) async {
    final (_, inner) = await open(tester);
    inner.push(DetailsRoute(id: 'a'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await back(tester, inner);
  });
  testWidgets('arbre déplacé (GlobalKey)', (tester) async {
    final wrap = ValueNotifier(false);
    final (_, inner) = await open(tester, wrap: wrap);
    wrap.value = true;
    await tester.pumpAndSettle();
    inner.push(DetailsRoute(id: 'a'));
    await tester.pumpAndSettle();
    await back(tester, inner);
  });
  testWidgets('remplacée', (tester) async {
    final (_, inner) = await open(tester);
    inner.push(DetailsRoute(id: 'a'));
    await tester.pumpAndSettle();
    inner.replace(DetailsRoute(id: 'b'));
    await tester.pumpAndSettle();
    await back(tester, inner);
  });
}
