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

  test('how many times, in words', () {
    expect(seenTimes(2), 'Vu deux fois');
    expect(seenTimes(12), 'Vu 12 fois');
  });

  testWidgets('the text beside the pile leaves before the tickets spread',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SeancePile(
            count: 3,
            aside: const Text('au cinéma'),
            builder: (i) => ColoredBox(
                key: ValueKey('ticket-$i'), color: const Color(0xFF884422)),
          ),
        ),
      ),
    ));
    Rect rectOf(int i) => tester.getRect(find.byKey(ValueKey('ticket-$i')));
    double shown() => tester
        .widget<Opacity>(find
            .ancestor(
                of: find.text('au cinéma'), matching: find.byType(Opacity))
            .first)
        .opacity;
    final closed = rectOf(2).left;
    expect(shown(), 1);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(1500, 850));
    // Lire le texte n'ouvre rien.
    await mouse.moveTo(tester.getCenter(find.text('au cinéma')));
    await tester.pumpAndSettle();
    expect(rectOf(2).left, closed);
    // Le survol d'un ticket : jamais le texte et les tickets étalés ensemble.
    await mouse.moveTo(rectOf(0).center);
    await tester.pump();
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (shown() > .3) expect(rectOf(2).left, lessThan(closed + 60));
    }
    expect(shown(), 0);
    expect(rectOf(2).left, greaterThan(rectOf(0).right));
    await mouse.moveTo(const Offset(1500, 850));
    await tester.pumpAndSettle();
    expect(shown(), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('seven tickets never run into the count, nor out of the window',
      (tester) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SeancePile(
            count: 7,
            builder: (i) => ColoredBox(
                key: ValueKey('ticket-$i'), color: const Color(0xFF884422)),
          ),
        ),
      ),
    ));
    Rect rectOf(int i) => tester.getRect(find.byKey(ValueKey('ticket-$i')));
    final count = tester.getRect(find.text('×7'));
    for (var i = 0; i < 7; i++) {
      // Le rectangle compte le coin penché.
      expect(rectOf(i).right, lessThan(count.left));
    }
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(890, 690));
    await mouse.moveTo(rectOf(0).center);
    await tester.pumpAndSettle();
    expect(rectOf(6).right, lessThanOrEqualTo(900));
    for (var i = 1; i < 7; i++) {
      expect(rectOf(i).left, greaterThan(rectOf(i - 1).left + 40));
    }
    expect(tester.takeException(), isNull);
  });
}
