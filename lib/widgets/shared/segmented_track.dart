import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';

/// La piste partagée par la barre de progression du lecteur
/// (`video_progress_bar.dart`) et la barre de volume
/// (`video_volume_slider.dart`) : un fond translucide, la part en mémoire
/// (vidéo seulement) et la part lue, en blanc plein.
///
/// Avec des [breaks] (chapitres, intro, générique), elle se découpe en
/// morceaux arrondis. Chacun est dessiné en rectangle arrondi, jamais rogné
/// par un tracé : Impeller sur OpenGL n'en lisserait pas les bords.
class SegmentedTrack extends StatelessWidget {
  /// Hauteur au repos / au survol-focus — communes aux deux barres
  /// (progression et volume), pour qu'elles restent visuellement
  /// identiques par construction plutôt que par convention répétée.
  static const heightRest = AppSpacing.xxs; // 4
  static const heightHover = 7.0;

  final double height;

  /// Fraction (0-1) du segment principal (lu / volume courant).
  final double primaryFraction;

  /// Fraction (0-1) du segment secondaire (tampon vidéo) — `null` : pas
  /// de second segment (cas de la barre de volume).
  final double? secondaryFraction;

  /// Où la piste se coupe, en fractions (0-1), dans n'importe quel ordre.
  final Iterable<double> breaks;

  const SegmentedTrack({
    required this.height,
    required this.primaryFraction,
    this.secondaryFraction,
    this.breaks = const [],
    super.key,
  });

  /// Les morceaux d'une piste large de [width] : (gauche, droite). Une coupure
  /// trop proche de la précédente ou d'un bout est ignorée.
  static List<(double, double)> piecesOf(
      double width, Iterable<double> breaks) {
    const gap = AppPlayerStyle.trackGap;
    const least = AppPlayerStyle.trackMinPiece;
    final cuts = [for (final at in breaks) at * width]..sort();
    final pieces = <(double, double)>[];
    var from = 0.0;
    for (final cut in cuts) {
      if (cut - gap / 2 - from < least || width - cut - gap / 2 < least) {
        continue;
      }
      pieces.add((from, cut - gap / 2));
      from = cut + gap / 2;
    }
    return pieces..add((from, width));
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.infinite,
      painter: _TrackPainter(
          primaryFraction.clamp(0.0, 1.0),
          secondaryFraction?.clamp(0.0, 1.0) ?? 0,
          breaks.toList(growable: false)));
}

class _TrackPainter extends CustomPainter {
  const _TrackPainter(this.primary, this.secondary, this.breaks);
  final double primary;
  final double secondary;
  final List<double> breaks;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final pieces = [
      for (final (left, right) in SegmentedTrack.piecesOf(size.width, breaks))
        RRect.fromLTRBR(
            left, 0, right, size.height, Radius.circular(size.height / 2))
    ];
    void fill(double until, Color color) {
      final edge = until * size.width;
      if (edge <= 0) return;
      canvas
        ..save()
        ..clipRect(Rect.fromLTWH(0, 0, edge, size.height));
      for (final piece in pieces) {
        if (piece.left >= edge) break;
        canvas.drawRRect(piece, Paint()..color = color);
      }
      canvas.restore();
    }

    fill(1, AppPlayerStyle.trackRest);
    fill(secondary, AppPlayerStyle.trackBuffer);
    fill(primary, AppColors.textPrimary);
  }

  @override
  bool shouldRepaint(_TrackPainter old) =>
      old.primary != primary ||
      old.secondary != secondary ||
      old.breaks.length != breaks.length ||
      [for (var i = 0; i < breaks.length; i++) breaks[i] != old.breaks[i]]
          .contains(true);
}
