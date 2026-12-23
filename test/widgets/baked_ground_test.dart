import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/screens/dashboard/home_hero_section.dart';
import 'package:kinos/screens/shared/media_detail_scaffold.dart';
import 'package:kinos/theme/palette_service.dart';
import 'package:kinos/widgets/shared/baked_ground.dart';

const _tint = Color(0xFF12402A);
const _zones = [
  MeshZone(Color(0xFFB04A2A), .15, .2, 1),
  MeshZone(Color(0xFF2A6AB0), .55, .7, .6),
  MeshZone(Color(0xFF7A3AB0), .85, .4, .8),
];

class _Counting extends CustomPainter {
  _Counting(this.color);
  final Color color;
  static int paints = 0;
  @override
  void paint(Canvas canvas, Size size) {
    paints++;
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Counting old) => old.color != color;
}

void main() {
  Future<List<int>> pixels(WidgetTester tester, Widget ground) async {
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: ground));
    final box =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return (await tester.runAsync(() async {
      final image = await box.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return data!.buffer.asUint8List();
    }))!;
  }

  for (final (name, painter) in [
    ('home', HomeMeshPainter(tint: _tint, zones: _zones) as CustomPainter),
    (
      'detail page',
      DetailMeshPainter(
          tint: _tint,
          deep: const Color(0xFF0C1A14),
          zones: _zones,
          hold: 420,
          t: 1)
    ),
  ]) {
    testWidgets('$name: the baked ground looks like the direct one',
        (tester) async {
      tester.view.physicalSize = const Size(1500, 1103);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final direct = await pixels(
          tester, CustomPaint(painter: painter, size: Size.infinite));
      final baked = await pixels(tester, BakedGround(painter: painter));
      var worst = 0, total = 0;
      for (var i = 0; i < direct.length; i++) {
        final gap = (direct[i] - baked[i]).abs();
        worst = math.max(worst, gap);
        total += gap;
      }
      // Le grain anti-bandes du moteur diffère d'un rendu à l'autre.
      expect(worst, lessThanOrEqualTo(6));
      expect(total / direct.length, lessThan(.5));
    });
  }

  testWidgets('painted once, again only when its content changes',
      (tester) async {
    _Counting.paints = 0;
    Widget at(double top, Color color) => Directionality(
        textDirection: TextDirection.ltr,
        child: Padding(
            padding: EdgeInsets.only(left: top),
            child: SizedBox(
                child: Align(
                    child: SizedBox(
                        width: 200,
                        height: 200,
                        child: BakedGround(painter: _Counting(color)))))));
    await tester.pumpWidget(at(0, Colors.red));
    await tester.pumpWidget(at(20, Colors.red));
    await tester.pumpWidget(at(40, Colors.red));
    expect(_Counting.paints, 1);
    await tester.pumpWidget(at(40, Colors.blue));
    expect(_Counting.paints, 2);
    expect(tester.takeException(), isNull);
  });
}
