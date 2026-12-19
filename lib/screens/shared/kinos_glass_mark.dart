import 'package:flutter/material.dart';
import 'package:kinos/screens/shared/kinos_icon.dart';
import 'package:kinos/screens/shared/kinos_mark_geometry.dart';
import 'package:kinos/screens/shared/wordmark_letters.dart';
import 'package:kinos/theme/app_theme.dart';

/// Le K de verre clair : trois pièces (le fût et les deux lames), chacune
/// avec son liseré et son reflet, les lames un cran devant le fût. Pour les
/// grands usages (connexion, À propos, accueil de l'onboarding). Sous
/// [AppBrand.glassMarkMinSize] la matière se brouille : le K plat.
class KinosGlassMark extends StatelessWidget {
  const KinosGlassMark({this.size = 64, super.key});
  final double size;

  @override
  Widget build(BuildContext context) {
    if (size < AppBrand.glassMarkMinSize) return KinosIcon(size: size);
    return Semantics(
      label: 'Kinos',
      image: true,
      child: ExcludeSemantics(
        child: CustomPaint(
          size: Size.square(size),
          painter: const _GlassMarkPainter(word: false),
        ),
      ),
    );
  }
}

/// Le K de verre suivi des lettres INOS, pleines : le K prend la matière,
/// le mot reste plat. Même ratio que [KinosWordmark].
class KinosGlassWordmark extends StatelessWidget {
  const KinosGlassWordmark({this.width = AppBrand.wordmarkWidth, super.key});
  final double width;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Kinos',
        image: true,
        child: ExcludeSemantics(
          child: CustomPaint(
            size: Size(width, width / AppBrand.wordmarkAspectRatio),
            painter: const _GlassMarkPainter(word: true),
          ),
        ),
      );
}

class _GlassMarkPainter extends CustomPainter {
  const _GlassMarkPainter({required this.word});
  final bool word;

  // Centre et rayon du reflet de chaque pièce : fût, lame haute, lame basse.
  static const _spots = [
    (Offset(34, 34), 62.0),
    (Offset(196, 34), 34.0),
    (Offset(150, 150), 30.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.scale(size.height / KinosMarkGeometry.extent);
    // Le signe seul est centré dans son carré ; avec le mot, il part de 0.
    if (!word) {
      final bounds = KinosMarkGeometry.signature.getBounds();
      canvas.translate(
          (KinosMarkGeometry.extent - bounds.width) / 2 - bounds.left, 0);
    }
    final body = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [AppBrand.glassBodyTop, AppBrand.glassBodyBottom],
      ).createShader(const Rect.fromLTRB(0, 23, 256, 233));
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = AppBrand.glassRimWidth
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppBrand.glassRimTop,
          AppBrand.glassRimMid,
          AppBrand.glassRimBottom,
        ],
        stops: [0, .55, 1],
      ).createShader(const Rect.fromLTRB(0, 23, 256, 233));

    for (var i = 0; i < KinosMarkGeometry.parts.length; i++) {
      final piece = KinosMarkGeometry.parts[i];
      if (i > 0) {
        canvas.drawPath(
          piece.shift(AppBrand.glassSeamOffset),
          Paint()
            ..color = AppBrand.glassSeam
            ..maskFilter =
                const MaskFilter.blur(BlurStyle.normal, AppBrand.glassSeamBlur),
        );
      }
      canvas.save();
      canvas.clipPath(piece);
      canvas.drawPath(piece, body);
      canvas.drawPath(piece, rim);
      final (center, radius) = _spots[i];
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(colors: [
            AppBrand.glassSpot,
            AppBrand.glassSpot.withValues(alpha: .3),
            AppBrand.glassSpot.withValues(alpha: 0),
          ], stops: const [
            0,
            .3,
            1
          ]).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
      canvas.restore();
    }

    // Lueur en croissant qui monte du bas à droite, dans le K seulement.
    canvas.save();
    canvas.clipPath(KinosMarkGeometry.signature);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(176, 250), width: 240, height: 84),
      Paint()
        ..color = AppBrand.glassGlow
        ..maskFilter =
            const MaskFilter.blur(BlurStyle.normal, AppBrand.glassGlowBlur),
    );
    canvas.restore();

    if (word) {
      final fill = Paint()..color = AppColors.textPrimary;
      for (final letter in wordmarkLetters) {
        canvas.drawPath(letter, fill);
      }
    }
  }

  @override
  bool shouldRepaint(_GlassMarkPainter old) => old.word != word;
}
