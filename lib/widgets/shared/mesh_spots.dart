import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';

/// Une tache du fond maillé : sa couleur au cœur (opacité comprise), son
/// centre et son rayon, en pixels.
typedef MeshSpot = ({Color color, Offset center, double radius});

/// Peint les taches de couleur d'un fond maillé dans [zone] (fiches,
/// bandeau d'accueil) : chacune s'efface du cœur vers son bord en courbe,
/// puis l'ensemble passe sous un masque vertical ([maskStops] et
/// [maskOpacities], relatifs à [zone]) qui les éteint avant la fin de la
/// zone teintée.
void paintMeshSpots(Canvas canvas, Rect zone,
    {required List<MeshSpot> spots,
    required List<double> maskStops,
    required List<double> maskOpacities}) {
  if (spots.every((s) => s.color.a == 0)) return;
  // Les bornes d'un saveLayer ne découpent pas sous Impeller (macOS) : sans
  // ce découpage, le bas des taches débordait de la zone, hors du masque,
  // et faisait une marche de couleur à sa limite.
  canvas.save();
  canvas.clipRect(zone);
  canvas.saveLayer(zone, Paint());
  const n = AppHeroLayout.fadeSteps;
  for (final spot in spots) {
    if (spot.color.a == 0) continue;
    canvas.drawCircle(
        spot.center,
        spot.radius,
        Paint()
          ..shader = RadialGradient(
            stops: [for (var k = 0; k <= n; k++) k / n],
            colors: [
              for (var k = 0; k <= n; k++)
                spot.color.withValues(
                    alpha: spot.color.a *
                        (1 - Curves.easeInOutCubic.transform(k / n))),
            ],
          ).createShader(
              Rect.fromCircle(center: spot.center, radius: spot.radius)));
  }
  canvas.drawRect(
      zone,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: maskStops,
          colors: [
            for (final o in maskOpacities) Colors.white.withValues(alpha: o)
          ],
        ).createShader(zone));
  canvas.restore();
  canvas.restore();
}

/// Deux listes de couleurs d'appoint qui se fondent l'une dans l'autre au
/// changement d'image : une couleur absente d'un côté apparaît ou s'éteint
/// sur place, sans changer de teinte.
class MeshAccentsTween extends Tween<List<Color>> {
  MeshAccentsTween({super.begin, super.end});

  @override
  List<Color> lerp(double t) {
    final a = begin ?? const [];
    final b = end ?? const [];
    final n = a.length > b.length ? a.length : b.length;
    return [
      for (var i = 0; i < n; i++)
        Color.lerp(i < a.length ? a[i] : b[i].withValues(alpha: 0),
            i < b.length ? b[i] : a[i].withValues(alpha: 0), t)!,
    ];
  }
}

bool sameColors(List<Color> a, List<Color> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
