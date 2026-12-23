import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/scroll_glass.dart';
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
    expect(light.text, closeTo(1, .01));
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

  test('dans le coin, les deux voiles n’en font qu’un', () {
    const height = 1000.0;
    for (final (top, side) in [(.84, .45), (.45, .45), (.2, .45), (.6, .1)]) {
      double total(double y) {
        final above = top *
            (1 -
                AppMotion.veil
                    .transform((y / AppNavigation.topVeilExtent).clamp(0, 1)));
        final left = side * sideVeilShare(y, height, top: top, side: side);
        return 1 - (1 - above) * (1 - left);
      }

      final strongest = top > side ? top : side;
      for (var y = 0.0; y < height * AppNavigation.sideVeilFade.first; y += 5) {
        expect(total(y), lessThanOrEqualTo(strongest + .01), reason: '$y');
        // Et la gauche reste lisible jusqu'en bas des icônes.
        expect(total(y), greaterThan(side - .06), reason: '$y');
      }
    }
  });

  test('la lueur de l’onglet ouvert laisse son texte à 4,5:1', () {
    const glow = Color(0xFFF2F2F2);
    double share(double? light) => glowShare(light, glow,
        ground: AppNavigation.topInkGround,
        ceiling: AppNavigation.topGlowCeiling);
    expect(share(.1), 1, reason: 'image sombre : la lueur entière');
    for (var light = 0.0; light <= 1; light += .05) {
      final seen = light * (1 - AppHeroLayout.imageUniformScrimOpacity);
      final ground =
          seen > AppNavigation.topInkGround ? AppNavigation.topInkGround : seen;
      final level =
          ground + (glow.r - ground) * AppNavigation.glow * share(light);
      final under = Color.from(alpha: 1, red: level, green: level, blue: level);
      expect(1.05 / (under.computeLuminance() + .05), greaterThan(4.5),
          reason: '$light');
    }
  });
}
