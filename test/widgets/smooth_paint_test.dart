import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/widgets/shared/smooth_paint.dart';

void main() {
  testWidgets('garde la taille de l’enfant et suit son animation',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Center(
            child: SizedBox.square(
                dimension: 48,
                child: SmoothPaint(child: CircularProgressIndicator())))));
    expect(tester.getSize(find.byType(SmoothPaint)), const Size.square(48));
    final smooth = tester.renderObject(find.byType(SmoothPaint));
    expect(smooth.debugNeedsPaint, isFalse);
    // L'enfant n'a pas de calque à lui : chaque image redessine le tout.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(smooth, paints..drawImageRect());
  });
}
