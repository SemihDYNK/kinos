import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/screens/shared/kinos_mark_geometry.dart';

void main() {
  test('les lames restent à 3 unités du fût', () {
    expect(KinosMarkGeometry.stem.getBounds(),
        const Rect.fromLTRB(20, 26, 80, 230));
    expect(KinosMarkGeometry.upperBlade.getBounds().top, 23);
    expect(KinosMarkGeometry.lowerBlade.getBounds().bottom, 233);
    expect(KinosMarkGeometry.signature.getBounds(),
        const Rect.fromLTRB(20, 23, 239, 233));
  });

  test('aucun SVG de icons/ ne garde les anciennes lames', () {
    final svgs = Directory('icons')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.svg'));
    expect(svgs, isNotEmpty);
    for (final f in svgs) {
      final svg = f.readAsStringSync();
      expect(svg, isNot(contains('124 15 198 15')), reason: f.path);
      expect(svg, isNot(contains('124 241 198 241')), reason: f.path);
    }
  });

  test('les deux intros tracent le même K', () {
    for (final p in [
      'lib/screens/shared/startup_mark.dart',
      'lib/screens/shared/classic/startup_mark.dart',
    ]) {
      final src = File(p).readAsStringSync();
      expect(src, contains('KinosMarkGeometry'), reason: p);
      expect(src, isNot(contains('cubicTo(118, 80')), reason: p);
    }
  });
}
