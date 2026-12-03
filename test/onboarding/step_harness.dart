import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/poster_defaults.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/support/page_shell.dart';

/// Une fenêtre de bureau.
const desktopLayout = AdaptiveLayoutModel(
    viewSize: ViewSize.desktop,
    layoutMode: LayoutMode.single,
    inputDevice: InputDevice.pointer,
    platform: TargetPlatform.linux,
    isDesktop: true,
    posterDefaults: PosterDefaults(size: 180, ratio: 2 / 3),
    controller: {},
    sideBarWidth: 0,
    topBarHeight: 0,
    statusBarHeight: 0);

/// Monte une étape du tutoriel seule, dans une fenêtre de bureau.
Future<ProviderContainer> mountStep(WidgetTester tester, Widget step,
    {List<Override> overrides = const []}) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider
        .overrideWithValue(await SharedPreferences.getInstance()),
    ...overrides,
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: pageShell(
        Scaffold(body: SingleChildScrollView(child: step)), RecordingRouter()),
  ));
  await tester.pumpAndSettle();
  return container;
}

/// Amène [finder] à l'écran puis le touche.
Future<void> tapOn(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
