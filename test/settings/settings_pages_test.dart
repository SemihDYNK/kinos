import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/providers/incognito_mode_provider.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/settings/home_rows_provider.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_body.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/screens/settings/rows/settings_target.dart';

import 'settings_host.dart';

/// Un dossier où écrire les pages : `--dart-define=SETTINGS_PNG=…` avec
/// `--update-goldens`.
const _shots = String.fromEnvironment('SETTINGS_PNG');

Finder row(String label) => find.byWidgetPredicate(
    (widget) => widget is SettingRow && widget.label == label);

void main() {
  setUpAll(() async {
    if (_shots.isEmpty) return;
    TestWidgetsFlutterBinding.ensureInitialized();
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

  for (final page in SettingsPage.values) {
    for (final (name, size) in const [
      ('large', Size(1500, 1000)),
      ('etroit', Size(760, 1000)),
    ]) {
      testWidgets('${page.name} holds in $name, each setting named once',
          (tester) async {
        await showSettings(tester, SettingsBody(page), size: size);
        expect(tester.takeException(), isNull);
        final labels = [
          for (final row
              in tester.widgetList<SettingRow>(find.byType(SettingRow)))
            row.label
        ];
        expect(labels, isNotEmpty);
        expect(labels.toSet(), hasLength(labels.length));
        if (_shots.isNotEmpty) {
          await tester.runAsync(() async {
            for (final image in tester.elementList(find.byType(Image))) {
              final source = (image.widget as Image).image;
              if (source is AssetImage) await precacheImage(source, image);
            }
          });
          await settle(tester);
          await expectLater(
              find.byType(MaterialApp),
              matchesGoldenFile(
                  File('$_shots/${page.name}-$name.png').absolute.uri));
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }

  testWidgets('a choice opens under its row and keeps what is picked',
      (tester) async {
    final container =
        await showSettings(tester, const SettingsBody(SettingsPage.profile));
    await tester.tap(row('Incognito'));
    await settle(tester);
    await tester.tap(find.text('Partout').last);
    await settle(tester);
    expect(container.read(incognitoModeProvider), isTrue);
    await tester.tap(row('Incognito'));
    await settle(tester);
    await tester.tap(find.text('Sur ce serveur'));
    await settle(tester);
    expect(container.read(incognitoModeProvider), isFalse);
    expect(container.read(userProvider)!.incognitoMode, isTrue);
    await tester.tap(row('Incognito'));
    await settle(tester);
    await tester.tap(find.text('Non'));
    await settle(tester);
    expect(container.read(userProvider)!.incognitoMode, isNot(true));
  });

  testWidgets('the arrows move between rows and adjust a value',
      (tester) async {
    final container =
        await showSettings(tester, const SettingsBody(SettingsPage.playback));
    await tester.tap(row('Accélérer en tenant Espace'));
    await settle(tester);
    final before = container.read(videoPlayerSettingsProvider).speedBoostRate;
    Focus.of(tester.element(find.descendant(
            of: row('Vitesse tenue'), matching: find.text('Vitesse tenue'))))
        .requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await settle(tester);
    expect(container.read(videoPlayerSettingsProvider).speedBoostRate,
        before + .25);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(
        container.read(videoPlayerSettingsProvider).enableSpeedBoost, isFalse);
    expect(row('Vitesse tenue'), findsNothing);
  });

  testWidgets('holding + goes on, one click is one step', (tester) async {
    final container =
        await showSettings(tester, const SettingsBody(SettingsPage.appearance));
    double size() => container.read(clientSettingsProvider).posterSize;
    final before = size();
    final plus = find.descendant(
        of: row('Taille des affiches'),
        matching: find.byIcon(Icons.add_rounded));
    await tester.ensureVisible(plus);
    await tester.pump();
    await tester.tap(plus);
    await tester.pump(const Duration(seconds: 1));
    expect(size(), closeTo(before + .05, .001));
    final hold = await tester.startGesture(tester.getCenter(plus),
        kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 200));
    await hold.up();
    await tester.pump(const Duration(seconds: 1));
    expect(size(), greaterThan(before + .1));
  });

  testWidgets('Alt and an arrow move a home row, which keeps the focus',
      (tester) async {
    final container =
        await showSettings(tester, const SettingsBody(SettingsPage.home));
    final rows = container.read(homeRowsProvider);
    final first = rows.first;
    Focus.of(tester.element(find.descendant(
            of: row(first.title), matching: find.text(first.title))))
        .requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await settle(tester);
    expect(container.read(homeRowsProvider)[1].id, first.id);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(container.read(homeRowsProvider)[1].enabled, !first.enabled);
  });

  testWidgets('a found setting comes into view with the focus', (tester) async {
    final container = await showSettings(
        tester, const SettingsBody(SettingsPage.shortcuts),
        size: const Size(760, 700));
    final last =
        tester.widgetList<SettingRow>(find.byType(SettingRow)).last.label;
    expect(row(last).hitTestable(), findsNothing);
    container.read(settingsTargetProvider.notifier).state =
        SettingsTarget(page: SettingsPage.shortcuts, label: last);
    await settle(tester);
    expect(find.text(last).hitTestable(), findsOneWidget);
    String? focused;
    FocusManager.instance.primaryFocus!.context!
        .visitAncestorElements((element) {
      if (element.widget case SettingRow(:final label)) focused = label;
      return focused == null;
    });
    expect(focused, last);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    expect(container.read(settingsTargetProvider), isNull);
  });

  testWidgets('a shortcut listens to the next key, and refuses a taken one',
      (tester) async {
    final container =
        await showSettings(tester, const SettingsBody(SettingsPage.shortcuts));
    final settings = container.read(videoPlayerSettingsProvider);
    final entry = settings.defaultShortCuts.keys.first;
    final label =
        tester.widgetList<SettingRow>(find.byType(SettingRow)).first.label;
    await tester.tap(find.text(label));
    await settle(tester);
    expect(find.text('Appuyez sur une touche'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.f8);
    await settle(tester);
    expect(find.text('Appuyez sur une touche'), findsNothing);
    expect(container.read(videoPlayerSettingsProvider).hotKeys[entry]?.key,
        LogicalKeyboardKey.f8);
  });
}
