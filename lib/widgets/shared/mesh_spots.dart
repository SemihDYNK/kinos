import 'package:flutter/material.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';

/// Une tache du fond maillé : sa couleur au cœur (opacité comprise), son
/// centre et son rayon en pixels, et son aplatissement (1 : ronde, moins :
/// ovale couché).
typedef MeshSpot = ({Color color, Offset center, double radius, double squash});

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
    canvas.save();
    canvas.translate(spot.center.dx, spot.center.dy);
    canvas.scale(1, spot.squash);
    canvas.drawCircle(
        Offset.zero,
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
              Rect.fromCircle(center: Offset.zero, radius: spot.radius)));
    canvas.restore();
  }
  // Le masque dépasse la zone, coupé par le découpage : son bord fractionnaire
  // laisserait sinon la dernière rangée des taches intacte, en une ligne.
  canvas.drawRect(
      zone.inflate(AppHeroLayout.seamGuard),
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

/// Deux maillages d'accueil qui se fondent l'un dans l'autre au changement
/// de diapo : chaque zone glisse vers sa nouvelle couleur et sa nouvelle
/// place.
class MeshZonesTween extends Tween<List<MeshZone>> {
  MeshZonesTween({super.begin, super.end});

  @override
  List<MeshZone> lerp(double t) {
    final a = begin ?? const [];
    final b = end ?? const [];
    final n = a.length > b.length ? a.length : b.length;
    MeshZone off(MeshZone z) => MeshZone(const Color(0x00000000), z.x, z.y, 0);
    return [
      for (var i = 0; i < n; i++)
        MeshZone.lerp(i < a.length ? a[i] : off(b[i]),
            i < b.length ? b[i] : off(a[i]), t),
    ];
  }
}
