import 'package:flutter/material.dart';

import 'package:kinos/screens/shared/kinos_mark_geometry.dart';
import 'package:kinos/screens/shared/wordmark_letters.dart';
import 'package:kinos/theme/app_theme.dart';

/// La lumière du clap de l'intro, en retenue, derrière le logo de la barre :
/// un halo serré, et les rayons que ses lames laissent partir du centre. Elle
/// ne bouge pas : elle ne se redessine que si [color] change.
class MarkLight extends CustomPainter {
  const MarkLight({required this.color, required this.word});

  /// La couleur du film ; son opacité règle toute la lumière.
  final Color color;

  /// Le mot entier (barre dépliée), sinon le K seul.
  final bool word;

  static final _word = [KinosMarkGeometry.signature, ...wordmarkLetters]
      .fold(Path(), (all, letter) => all..addPath(letter, Offset.zero));

  @override
  void paint(Canvas canvas, Size size) {
    if (color.a == 0 || size.isEmpty) return;
    final unit = size.height / KinosMarkGeometry.extent;
    final logo = (word ? _word : KinosMarkGeometry.signature)
        .transform(Matrix4.diagonal3Values(unit, unit, 1).storage);
    final centre = logo.getBounds().center;
    final half = logo.getBounds().size / 2;
    canvas.drawPath(
        logo,
        Paint()
          ..color = color.withValues(alpha: color.a * AppBrand.lightHalo)
          ..maskFilter =
              const MaskFilter.blur(BlurStyle.normal, AppBrand.lightHaloBlur));
    // Le logo, de plus en plus grand et de plus en plus faible : ses vides
    // restent sombres, ses pleins font les rayons.
    for (var i = 1; i <= AppBrand.lightSteps; i++) {
      final at = i / AppBrand.lightSteps;
      final reach = AppBrand.lightReach * at;
      canvas.save();
      canvas.translate(centre.dx, centre.dy);
      canvas.scale(1 + reach / half.width, 1 + reach / half.height);
      canvas.translate(-centre.dx, -centre.dy);
      canvas.drawPath(
          logo,
          Paint()
            ..blendMode = BlendMode.plus
            ..color = color.withValues(
                alpha: color.a * AppBrand.lightRay * (1 - at) * (1 - at))
            ..maskFilter =
                const MaskFilter.blur(BlurStyle.normal, AppBrand.lightRayBlur));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(MarkLight old) => old.color != color || old.word != word;
}
