import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/glass_filter.dart';

Widget _bare({double amount = 1}) => BackdropFilter(
    filter: glassFilter(amount: amount), child: const SizedBox.expand());

Widget _lit() => Stack(fit: StackFit.expand, children: [
      _bare(),
      ClipRect(
          child: BackdropFilter(
              filter: litFilter(),
              child: const ColoredBox(color: AppGlass.litVeil))),
    ]);

/// La couleur au centre d'un verre posé sur un fond uni.
Future<Color> _under(
    WidgetTester tester, Color background, Widget glass) async {
  final key = GlobalKey();
  await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
          key: key,
          child: ColoredBox(
              color: background,
              child: Center(
                  child: SizedBox(
                      width: 200,
                      height: 100,
                      child: ClipRect(child: glass)))))));
  return (await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final at = ((image.height ~/ 2) * image.width + image.width ~/ 2) * 4;
    final color = Color.fromARGB(
        255, data.getUint8(at), data.getUint8(at + 1), data.getUint8(at + 2));
    image.dispose();
    return color;
  }))!;
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

double _hueGap(Color a, Color b) {
  final gap =
      (HSVColor.fromColor(a).hue - HSVColor.fromColor(b).hue).abs() % 360;
  return math.min(gap, 360 - gap);
}

void main() {
  test('le flou passe après la couleur : sinon le verre se couvre de pavés',
      () {
    for (final filter in [glassFilter(), litFilter()]) {
      expect('$filter'.lastIndexOf('blur('),
          greaterThan('$filter'.lastIndexOf('ColorFilter')));
    }
  });

  testWidgets('sur tout fond clair, un texte blanc garde 4,5:1',
      (tester) async {
    for (final film in const [
      Colors.white,
      Color(0xFFBEBEBE),
      Color(0xFF8C8C8C),
      Color(0xFFFFB347),
      Color(0xFFFFE14D),
      Color(0xFF7FD0FF),
      Color(0xFFFF5A3C),
      Color(0xFF5AFF9A),
      Color(0xFFFF9AD0),
    ]) {
      for (final glass in [_bare(), _lit()]) {
        final color = await _under(tester, film, glass);
        expect(_contrast(Colors.white, color), greaterThanOrEqualTo(4.5),
            reason: '$film -> $color');
      }
    }
  });

  testWidgets('un fond de film garde sa teinte et sa clarté', (tester) async {
    for (final film in const [
      Color(0xFF442F1E),
      Color(0xFF1C3350),
      // Un ciel orange, qu'un plafond par canal virait à l'olive.
      Color(0xFFE0903C),
    ]) {
      final bar = await _under(tester, film, _bare());
      final lit = await _under(tester, film, _lit());
      expect(_hueGap(bar, film), lessThan(8));
      expect(_hueGap(lit, film), lessThan(8));
      if (film.computeLuminance() > .1) continue;
      expect((bar.computeLuminance() - film.computeLuminance()).abs(),
          lessThan(.02));
      expect(lit.computeLuminance(), greaterThan(bar.computeLuminance()));
    }
  });

  testWidgets('à zéro, le verre ne change rien', (tester) async {
    expect(await _under(tester, Colors.white, _bare(amount: 0)), Colors.white);
  });
}
