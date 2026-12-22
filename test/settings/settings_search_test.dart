import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/screens/settings/rows/setting_row.dart';
import 'package:kinos/screens/settings/rows/settings_page.dart';
import 'package:kinos/screens/settings/rows/settings_search.dart';
import 'package:kinos/theme/app_theme.dart';

import 'settings_host.dart';

SettingsHit _hit(String label, {String words = ''}) => (
      page: SettingsPage.playback,
      row: SettingRow(label: label, words: words),
    );

void main() {
  test('search ignores accents and case, and ranks labels first', () {
    final settings = [
      _hit('Tampon', words: 'qualité de la mémoire'),
      _hit('Lecture en haute qualité'),
      _hit('Qualité à domicile'),
      _hit('Langue'),
    ];
    List<String> found(String query) =>
        [for (final hit in searchSettings(settings, query)) hit.row.label];
    expect(found('QUALITE'),
        ['Qualité à domicile', 'Lecture en haute qualité', 'Tampon']);
    expect(found('haute domicile'), isEmpty);
    expect(found('haute qualite'), ['Lecture en haute qualité']);
    expect(found('  '), isEmpty);
    expect(found('zzz'), isEmpty);
  });

  testWidgets('every page answers the search from its own rows',
      (tester) async {
    late List<SettingsHit> all;
    await showSettings(tester, Consumer(builder: (context, ref, _) {
      all = allSettings(context, ref);
      return const SizedBox();
    }));
    SettingsPage first(String query) => searchSettings(all, query).first.page;
    expect(first('ajouter un serveur'), SettingsPage.servers);
    expect(first('overseerr'), SettingsPage.servers);
    expect(first('sonarr'), SettingsPage.services);
    expect(first('pseudo'), SettingsPage.profile);
    expect(first('jaquettes'), SettingsPage.appearance);
    expect(first('recommandations'), SettingsPage.home);
    expect(first('vitesse'), SettingsPage.playback);
    expect(first('contour'), SettingsPage.languages);
    expect(first('mise a jour'), SettingsPage.about);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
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
