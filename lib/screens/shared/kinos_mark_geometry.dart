import 'dart:ui';

/// Le K de la marque, une seule définition pour les intros et le K de verre.
/// Repère de 256 unités (celui de `icons/kinos_signature_final.svg`), y vers
/// le bas. Les plats des lames dépassent le fût de 3 unités (23 et 233 pour
/// 26 et 230) : le dépassement optique d'une lettre, pas davantage.
abstract final class KinosMarkGeometry {
  static const double extent = 256;

  static final Path stem = Path()
    ..addRect(const Rect.fromLTRB(20, 26, 80, 230));

  static final Path upperBlade = Path()
    ..moveTo(80, 123)
    ..cubicTo(118, 80, 124, 23, 198, 23)
    ..lineTo(239, 23)
    ..lineTo(168, 95)
    ..cubicTo(145, 123, 113, 123, 80, 123)
    ..close();

  static final Path lowerBlade = Path()
    ..moveTo(80, 133)
    ..cubicTo(118, 176, 124, 233, 198, 233)
    ..lineTo(239, 233)
    ..lineTo(168, 161)
    ..cubicTo(145, 133, 113, 133, 80, 133)
    ..close();

  /// Fût, lame haute, lame basse, dans cet ordre.
  static final List<Path> parts = [stem, upperBlade, lowerBlade];

  static final Path signature = Path()
    ..addPath(stem, Offset.zero)
    ..addPath(upperBlade, Offset.zero)
    ..addPath(lowerBlade, Offset.zero);
}
