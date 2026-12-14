import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/screens/settings/search/settings_search_field.dart';
import 'package:kinos/screens/settings/search/settings_search_index.dart';
import 'package:kinos/screens/settings/search/settings_search_spot.dart';
import 'package:kinos/screens/settings/settings_list_tile.dart';
import 'package:kinos/screens/settings/settings_scaffold.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/poster_defaults.dart';

SettingsSearchEntry _entry(String label, {String words = ''}) =>
    SettingsSearchEntry(
        label: label,
        page: 'Lecteur',
        route: const PageRouteInfo('Test'),
        words: words);

void main() {
  test('search ignores accents and case, and ranks labels first', () {
    final entries = [
      _entry('Tampon', words: 'qualité de la mémoire'),
      _entry('Lecture en haute qualité'),
      _entry('Qualité à domicile'),
      _entry('Langue'),
    ];
    expect(searchSettings(entries, 'QUALITE').map((e) => e.label), [
      'Qualité à domicile',
      'Lecture en haute qualité',
      'Tampon',
    ]);
    expect(searchSettings(entries, 'haute lecture').single.label,
        'Lecture en haute qualité');
    expect(searchSettings(entries, '  '), isEmpty);
    expect(searchSettings(entries, 'zzz'), isEmpty);
  });

  test('the text of a label is found inside a row', () {
    expect(
        settingsLabelText(const Row(
            children: [SizedBox(), Flexible(child: Text('Adresse locale'))])),
        'Adresse locale');
  });

  testWidgets('a found setting far down comes into view with the focus',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
            theme: buildAppTheme(),
            home: AdaptiveLayout(
                data: const AdaptiveLayoutModel(
                    viewSize: ViewSize.desktop,
                    layoutMode: LayoutMode.dual,
                    inputDevice: InputDevice.pointer,
                    platform: TargetPlatform.linux,
                    isDesktop: true,
                    posterDefaults: PosterDefaults(size: 180, ratio: 2 / 3),
                    controller: {},
                    sideBarWidth: 0,
                    topBarHeight: 0,
                    statusBarHeight: 0),
                child: SettingsScaffold(label: 'Lecteur', items: [
                  for (var i = 0; i < 80; i++)
                    SettingsListTile(label: Text('Réglage $i'), onTap: () {}),
                ])))));
    await tester.pumpAndSettle();
    expect(find.text('Réglage 70'), findsNothing);

    container.read(settingsSearchTargetProvider.notifier).state =
        const SettingsSearchTarget(page: 'Lecteur', label: 'Réglage 70');
    await tester.pump();
    await tester.pump();
    // Le défilement se joue image par image.
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final tile = find.text('Réglage 70');
    expect(tile.hitTestable(), findsOneWidget);
    var focused = false;
    FocusManager.instance.primaryFocus!.context!
        .visitAncestorElements((element) {
      final widget = element.widget;
      if (widget is SettingsListTile) {
        focused = (widget.label as Text).data == 'Réglage 70';
        return false;
      }
      return true;
    });
    expect(focused, isTrue);

    await tester.pump(AppDurations.settingsSpot);
    await tester.pumpAndSettle();
    expect(container.read(settingsSearchTargetProvider), isNull);
    expect(tile.hitTestable(), findsOneWidget);
  });

  testWidgets('arrows leave the field, Enter opens, Escape clears',
      (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final below = FocusNode();
    addTearDown(below.dispose);
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
            body: Column(children: [
          SettingsSearchField(
              controller: controller,
              onChanged: (_) {},
              onSubmitted: () => opened++),
          TextButton(
              focusNode: below, onPressed: () {}, child: const Text('Suite')),
        ]))));
    await tester.enterText(find.byType(TextField), 'son');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    expect(opened, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(controller.text, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(below.hasFocus, isTrue);
  });
}
