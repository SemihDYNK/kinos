import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

img.Image _png(String path) => img.decodePng(File(path).readAsBytesSync())!;

/// Tailles des images d'un `.ico` (0 dans l'en-tête veut dire 256).
List<int> _icoSizes(String path) {
  final b = File(path).readAsBytesSync();
  final count = b[4] | b[5] << 8;
  return [
    for (var i = 0; i < count; i++) b[6 + i * 16] == 0 ? 256 : b[6 + i * 16],
  ];
}

void main() {
  const appiconset = 'macos/Runner/Assets.xcassets/AppIcon.appiconset';

  test('les tailles des icônes macOS correspondent à leur nom', () {
    for (final size in [16, 32, 64, 128, 256, 512, 1024]) {
      final image = _png('$appiconset/app_icon_$size.png');
      expect([image.width, image.height], [size, size], reason: '$size');
    }
  });

  test('les icônes de icons/production ont la bonne taille', () {
    const expected = {
      'kinos_icon.png': 512,
      'kinos_icon_512.png': 512,
      'kinos_icon_desktop.png': 512,
      'kinos_macos_icon.png': 1024,
      'kinos_store_icon.png': 1024,
    };
    expected.forEach((name, size) {
      final image = _png('icons/production/$name');
      expect([image.width, image.height], [size, size], reason: name);
    });
  });

  test("l'icône 16 px est plate : le K est neutre, sans bleu de verre", () {
    final image = _png('$appiconset/app_icon_16.png');
    for (final p in image) {
      if (p.a == 0) continue;
      expect((p.b - p.r).abs() <= 1, isTrue,
          reason: 'pixel ${p.x},${p.y} = ${p.r},${p.g},${p.b}');
    }
  });

  test("l'icône 1024 px est en verre : dégradé et ton légèrement bleuté", () {
    final image = _png('$appiconset/app_icon_1024.png');
    // Le fût du K : x ≈ 300, du haut (y ≈ 300) au bas (y ≈ 740).
    final top = image.getPixel(300, 300);
    final bottom = image.getPixel(300, 740);
    expect(top.luminance - bottom.luminance, greaterThan(30),
        reason: 'le corps de verre descend de #F7F7F9 vers #B9B9C2');
    expect(bottom.b - bottom.r, greaterThanOrEqualTo(4),
        reason: 'le verre est légèrement bleuté, le K plat est neutre');
  });

  test("l'ico Windows et l'ico de l'installeur ont toutes leurs tailles", () {
    expect(_icoSizes('windows/runner/resources/app_icon.ico'),
        unorderedEquals([16, 24, 32, 48, 64, 96, 128, 256]));
    expect(_icoSizes('icons/production/kinos_icon.ico'),
        unorderedEquals([16, 32, 48, 64, 256]));
  });
}
