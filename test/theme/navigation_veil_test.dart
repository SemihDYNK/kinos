import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';

Uint8List _image(int Function(double x, double y) gray) {
  final data = Uint8List(80 * 45 * 4);
  for (var y = 0; y < 45; y++) {
    for (var x = 0; x < 80; x++) {
      data.fillRange((y * 80 + x) * 4, (y * 80 + x) * 4 + 4,
          gray((x + .5) / 80, (y + .5) / 45));
    }
  }
  return data;
}

double _top(double? light) => veilStrength(light,
    ground: AppNavigation.topInkGround,
    atInk: AppNavigation.topVeilAtInk,
    max: AppNavigation.topVeil);

void main() {
  test('la clarté se lit sous les onglets et sous la barre latérale', () {
    final light = edgeLight(
        _image((x, y) => x < .06 ? 200 : (y < .2 ? 100 : 255)), 80, 45);
    expect(light.top, closeTo(100 / 255, .01));
    expect(light.side, closeTo(200 / 255, .01));
  });

  test('un voile n’assombrit que ce qu’il faut', () {
    expect(_top(.3), 0, reason: 'image sombre : aucune ombre');
    expect(_top(.6), inExclusiveRange(0, .4));
    expect(_top(null), AppNavigation.topVeil, reason: 'image inconnue');
    // Sur du blanc, le fond du texte redescend au gris voulu.
    final seen = 1 - AppHeroLayout.imageUniformScrimOpacity;
    final left = _top(1) * AppNavigation.topVeilAtInk;
    expect(seen * (1 - left) + AppColors.background.r * left,
        closeTo(AppNavigation.topInkGround, .02));
  });
}
