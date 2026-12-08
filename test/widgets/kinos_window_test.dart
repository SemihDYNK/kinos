import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

void main() {
  testWidgets('fenêtre : titre, raccourcis, ligne cochée au clavier',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var checked = 0;
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: Center(
          child: KinosWindow(
            kind: 'Ajouter à une collection',
            title: 'Un titre vraiment très long qui doit tenir sur deux lignes '
                'sans jamais déborder de la fenêtre',
            hints: const [KeyHint('Échap', 'fermer')],
            actions: [
              FilledButton(onPressed: () {}, child: const Text('Fermer'))
            ],
            child: KinosCheckRow(
              autofocus: true,
              label: 'Bord de mer',
              detail: '12 titres',
              value: false,
              onTap: () => checked++,
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(checked, 1);
    expect(find.text('Échap'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
