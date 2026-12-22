import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/screens/seerr/widgets/seerr_config_selector.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';
import 'package:kinos/widgets/shared/item_actions.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

Future<void> _open(WidgetTester tester, WidgetBuilder window,
    {Size size = const Size(1280, 800), bool dismissible = true}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: buildAppTheme(),
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showKinosWindow<void>(context,
              dismissible: dismissible, builder: window),
          child: const Text('ouvrir'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('ouvrir'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('titre long et petit écran : le pied reste visible',
      (tester) async {
    var checked = 0;
    await _open(
      tester,
      size: const Size(900, 420),
      (context) => KinosWindow(
        kind: 'Ajouter à une collection',
        title: 'Un titre vraiment très long qui doit tenir sur deux lignes '
                'sans jamais déborder de la fenêtre ' *
            3,
        scrolls: true,
        actions: [
          FilledButton(onPressed: () {}, child: const Text('Enregistrer'))
        ],
        child: Column(children: [
          for (var i = 0; i < 20; i++)
            KinosCheckRow(
              autofocus: i == 0,
              label: 'Ligne $i',
              value: false,
              onTap: () => checked++,
            ),
        ]),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(checked, 1);
    expect(tester.getRect(find.text('Enregistrer')).bottom, lessThan(420));
    expect(tester.takeException(), isNull);
  });

  testWidgets('une fenêtre ouverte sur une autre en devient une page',
      (tester) async {
    String? answer;
    bool? confirmed;
    await _open(
      tester,
      (context) => KinosWindow(
        title: 'Première',
        actions: [
          FilledButton(
              onPressed: () async => answer = await showKinosWindow<String>(
                  context,
                  builder: (context) => KinosWindow(
                      title: 'Seconde',
                      child: TextButton(
                          onPressed: () => Navigator.of(context).pop('oui'),
                          child: const Text('répondre')))),
              child: const Text('suite')),
          FilledButton(
              onPressed: () async => confirmed = await confirmInPanel(context,
                  title: 'Sûr ?', accept: 'Marquer'),
              child: const Text('demander')),
        ],
        child: const SizedBox(),
      ),
    );
    await tester.tap(find.text('suite'));
    await tester.pumpAndSettle();
    expect(find.text('Première'), findsNothing);
    expect(find.byType(GlassPanel), findsOneWidget);

    // Échap revient à la première, sans la fermer.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Première'), findsOneWidget);

    await tester.tap(find.text('suite'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('répondre'));
    await tester.pumpAndSettle();
    expect(answer, 'oui');
    expect(find.text('Première'), findsOneWidget);

    // Accepter une confirmation ne ferme pas la fenêtre qui l'a demandée.
    await tester.tap(find.text('demander'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marquer'));
    await tester.pumpAndSettle();
    expect(confirmed, isTrue);
    expect(find.text('Première'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(GlassPanel), findsNothing);
  });

  testWidgets('Échap et le clic à côté respectent une fenêtre retenue',
      (tester) async {
    await _open(
        tester,
        dismissible: false,
        (context) => const KinosWindow(title: 'Retenue', child: SizedBox()));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('Retenue'), findsOneWidget);
  });

  testWidgets('réglage : Échap ferme sa liste, puis la fenêtre',
      (tester) async {
    var quality = 'HD';
    final tags = <String>{};
    await _open(
      tester,
      (context) => StatefulBuilder(
        builder: (context, setState) => KinosWindow(
          title: 'Demande',
          scrolls: true,
          child: Column(children: [
            SeerrOptionRow(
              label: 'Qualité',
              value: quality,
              itemBuilder: (_) => [
                for (final name in ['HD', '4K'])
                  ItemActionButton(
                      label: Text('choix $name'),
                      selected: name == quality,
                      action: () => setState(() => quality = name)),
              ],
            ),
            SeerrOptionRow(
              label: 'Étiquettes',
              value: tags.join(),
              multiple: true,
              itemBuilder: (_) => [
                for (final name in ['a', 'b'])
                  ItemActionButton(
                      label: Text('tag $name'),
                      selected: tags.contains(name),
                      action: () => setState(() => tags.add(name))),
              ],
            ),
          ]),
        ),
      ),
    );
    final size = tester.getSize(find.byType(KinosWindow));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('choix 4K'), findsOneWidget);
    expect(tester.getSize(find.byType(KinosWindow)), size);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('choix 4K'), findsNothing);
    expect(find.text('Demande'), findsOneWidget);

    // Le focus est revenu à la ligne : Entrée rouvre, la flèche choisit.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('choix 4K'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(quality, '4K');
    expect(find.text('choix 4K'), findsNothing);

    // Plusieurs étiquettes : la liste reste ouverte.
    await tester.tap(find.text('Étiquettes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('tag a'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('tag b'));
    await tester.pumpAndSettle();
    expect(tags, {'a', 'b'});
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Demande'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
