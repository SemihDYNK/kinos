import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/stats/history/item_seances.dart';
import 'package:kinos/theme/app_theme.dart';

/// La pile d'une fiche s'étale au survol, d'un seul mouvement : passer
/// d'un ticket à l'autre (intervalles compris) ne la referme jamais.
void main() {
  testWidgets('la pile reste étalée en passant d\'un ticket à l\'autre',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.all(40),
            child: SeancePile(
              count: 3,
              builder: (i) => ColoredBox(
                  key: ValueKey('ticket-$i'), color: const Color(0xFF884422)),
            ),
          ),
        ),
      ),
    ));
    Rect rectOf(int i) => tester.getRect(find.byKey(ValueKey('ticket-$i')));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(rectOf(0).center);
    await tester.pumpAndSettle();
    final spread = rectOf(2).left;
    expect(spread, greaterThan(rectOf(0).right),
        reason: 'étalée, les tickets sont côte à côte');

    // De gauche à droite, pas à pas, par les intervalles : la pile ne
    // bouge plus.
    const width = AppHistoryLayout.ticketWidth * AppHistoryLayout.ficheScale;
    final y = rectOf(0).center.dy;
    for (var x = rectOf(0).left + 4;
        x < rectOf(2).right - 4;
        x += width / 12) {
      await mouse.moveTo(Offset(x, y));
      await tester.pump(const Duration(milliseconds: 16));
      expect(rectOf(2).left, closeTo(spread, .5), reason: 'à x = $x');
    }

    // Hors de la pile : elle se referme.
    await mouse.moveTo(const Offset(1500, 850));
    await tester.pumpAndSettle();
    expect(rectOf(2).left, lessThan(spread));
  });
}
