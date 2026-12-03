import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:palette_generator/palette_generator.dart';

import 'app_theme.dart';

/// Extraction de la dominante d'une jaquette pour teinter le bandeau d'accueil.
///
/// Règles du projet :
///   - seul le bandeau se teinte, jamais la zone principale ;
///   - luminance bridée entre 0.06 et 0.22 ;
///   - saturation plafonnée à 0.40 ;
///   - contraste ≥ 4.5:1 entre la teinte et le texte principal, vérifié et
///     non supposé ; sous ce seuil, repli complet ;
///   - contraste ≥ 5.0:1 entre la teinte et le texte secondaire teinté ;
///     sous ce seuil, seul le secondaire retombe sur
///     [AppColors.textSecondary] — la teinte, elle, reste valide.

// ---------------------------------------------------------------------------
// Résultat
// ---------------------------------------------------------------------------

@immutable
class HeroPalette {
  const HeroPalette({
    required this.tint,
    required this.textSecondary,
    required this.isFallback,
    this.light = AppColors.textPrimary,
  });

  /// La même teinte, très claire : le bouton Lire d'une fiche et le
  /// remplissage de ses boutons de verre. Blanc pour le repli neutre.
  final Color light;

  /// Fond du bandeau, déjà bridé.
  final Color tint;

  /// Gris secondaire décalé en teinte. [AppColors.textSecondary] si la
  /// teinte de fond est valide mais qu'aucune variante teintée du
  /// secondaire n'atteint un contraste suffisant avec elle — la teinte de
  /// fond n'a pas à payer l'échec d'un texte secondaire (cf. [_buildFrom]).
  final Color textSecondary;

  /// Vrai si la teinte de fond elle-même est le repli neutre (extraction
  /// échouée, jaquette trop désaturée, ou contraste insuffisant avec le
  /// texte principal). Un repli du seul texte secondaire ne compte pas :
  /// [tint] reste alors la vraie dominante extraite.
  final bool isFallback;

  static const fallback = HeroPalette(
    tint: AppColors.heroFallback,
    textSecondary: AppColors.textSecondary,
    isFallback: true,
  );

  @override
  bool operator ==(Object other) =>
      other is HeroPalette &&
      other.tint == tint &&
      other.textSecondary == textSecondary &&
      other.light == light;

  @override
  int get hashCode => Object.hash(tint, textSecondary, light);
}

// ---------------------------------------------------------------------------
// Contraintes
// ---------------------------------------------------------------------------

abstract final class TintLimits {
  /// Bornes de luminance HSL du fond.
  static const minLightness = 0.06;
  static const maxLightness = 0.22;

  /// Plafond de saturation. Au-delà, on lit une couleur et non une ambiance.
  static const maxSaturation = 0.40;

  /// Plafond de la teinte vive, au choix dans les réglages (fiches).
  static const vividMaxSaturation = 0.70;

  /// Les jaunes qu'une teinte vive pousse vers l'ambre (degrés HSL).
  static const yellowFrom = 40.0;
  static const yellowTo = 70.0;
  static const amberHue = 30.0;

  /// La teinte claire (bouton Lire, verre des boutons) : sa clarté, et sa
  /// saturation selon la teinte bridée ou vive.
  static const lightLightness = 0.80;
  static const lightSaturation = 0.50;
  static const vividLightSaturation = 0.75;

  /// Contraste minimal du texte sombre sur la teinte claire.
  static const minLightContrast = 7.0;

  /// En dessous, la jaquette est trop désaturée : le résultat serait un
  /// gris-brun indéfinissable. Mieux vaut le repli neutre.
  static const minUsableSaturation = 0.05;

  /// Seuil WCAG AA pour du texte normal.
  static const minContrast = 4.5;

  /// Seuil visé pour le texte secondaire *contre la teinte*, plus haut que
  /// [minContrast] : la recherche de [PaletteService._shiftedSecondary]
  /// converge près de sa cible, jamais pile dessus — viser 4.5 revenait à
  /// échouer la vérification presque à chaque fois.
  static const minSecondaryContrast = 5.0;

  /// Taille de la vignette analysée. Ne jamais analyser l'image pleine.
  static const thumbSize = Size(100, 150);

  /// Peu de couleurs suffit pour une dominante, et c'est bien plus rapide.
  static const maxColorCount = 12;

  /// Le fond maillé d'une fiche : au plus tant de couleurs d'appoint en
  /// plus de la teinte, chacune bridée comme elle.
  static const meshAccents = 3;

  /// Écart de teinte minimal (degrés HSL) entre deux couleurs du maillage :
  /// en dessous, elles se confondent et la tache ne se lit pas.
  static const meshMinHueGap = 24.0;

  /// Une couleur d'appoint pèse au moins cette part des pixels de l'image :
  /// un détail minuscule de l'affiche ne colore pas toute la page.
  static const meshMinShare = .02;

  /// Le maillage de l'accueil : l'image découpée en tant de colonnes, lues
  /// sur sa part basse (celle qui touche le fond teinté).
  static const meshColumns = 5;
  static const meshSampleFrom = .45;
  static const meshSample = Size(80, 45);

  /// Familles de teintes distinguées dans une colonne.
  static const meshHueBins = 12;

  /// L'écart au centre de sa colonne ou de la bande lue est accentué
  /// d'autant, pour que la disposition de l'image se lise.
  static const meshSpread = 1.6;

  /// Force minimale d'une zone qui a une couleur, la plus marquée valant 1.
  static const meshMinStrength = .3;
}

/// La couleur d'une colonne de l'image : [x] en part de la largeur, [y] en
/// part de la bande lue (haut 0, bas 1), [strength] sa présence relative.
/// Une colonne grise a une couleur transparente.
@immutable
class MeshZone {
  const MeshZone(this.color, this.x, this.y, this.strength);

  final Color color;
  final double x;
  final double y;
  final double strength;

  static MeshZone lerp(MeshZone a, MeshZone b, double t) {
    // Une zone sans couleur emprunte celle d'en face, éteinte : jamais de
    // passage par le noir.
    final from = a.color.a == 0 ? b.color.withValues(alpha: 0) : a.color;
    final to = b.color.a == 0 ? a.color.withValues(alpha: 0) : b.color;
    return MeshZone(Color.lerp(from, to, t)!, ui.lerpDouble(a.x, b.x, t)!,
        ui.lerpDouble(a.y, b.y, t)!, ui.lerpDouble(a.strength, b.strength, t)!);
  }

  /// Position et force dans un entier, pour le cache.
  int get packed =>
      ((x * 255).round() << 16) |
      ((y * 255).round() << 8) |
      (strength * 255).round();

  static MeshZone unpack(int argb, int packed) => MeshZone(
      Color(argb),
      ((packed >> 16) & 255) / 255,
      ((packed >> 8) & 255) / 255,
      (packed & 255) / 255);

  @override
  bool operator ==(Object other) =>
      other is MeshZone &&
      other.color == color &&
      other.x == x &&
      other.y == y &&
      other.strength == strength;

  @override
  int get hashCode => Object.hash(color, x, y, strength);
}

/// Les couleurs d'une image là où elles se trouvent : pour chaque colonne de
/// [rgba] ([width] × [height]), la famille de teintes la plus présente dans
/// la part basse, bridée comme la teinte, avec son barycentre. Vide si
/// l'image n'a aucune couleur.
List<MeshZone> meshZones(Uint8List rgba, int width, int height,
    {bool vivid = false}) {
  const columns = TintLimits.meshColumns;
  const bins = TintLimits.meshHueBins;
  final top = (height * TintLimits.meshSampleFrom).floor();
  double spread(double v) =>
      (.5 + (v - .5) * TintLimits.meshSpread).clamp(0.0, 1.0);

  final found = <(Color?, double, double, double)>[];
  for (var c = 0; c < columns; c++) {
    final x0 = width * c ~/ columns;
    final x1 = width * (c + 1) ~/ columns;
    // Par famille : poids, rouge, vert, bleu, x, y.
    final sums = List.generate(bins, (_) => List.filled(6, 0.0));
    for (var y = top; y < height; y++) {
      for (var x = x0; x < x1; x++) {
        final i = (y * width + x) * 4;
        final color = Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]);
        final hsl = HSLColor.fromColor(color);
        // Les pixels colorés et ni noirs ni blancs comptent le plus.
        final weight = hsl.saturation * (1 - (2 * hsl.lightness - 1).abs());
        final sum = sums[(hsl.hue / 360 * bins).floor() % bins];
        sum[0] += weight;
        sum[1] += color.r * weight;
        sum[2] += color.g * weight;
        sum[3] += color.b * weight;
        sum[4] += (x - x0 + .5) / (x1 - x0) * weight;
        sum[5] += (y - top + .5) / (height - top) * weight;
      }
    }
    final best = sums.reduce((a, b) => b[0] > a[0] ? b : a);
    final share = best[0] / math.max(1, (x1 - x0) * (height - top));
    Color? color;
    var cx = .5, cy = .5;
    if (share >= TintLimits.meshMinShare) {
      color = clampTint(
          Color.from(
              alpha: 1,
              red: best[1] / best[0],
              green: best[2] / best[0],
              blue: best[3] / best[0]),
          vivid: vivid);
      cx = best[4] / best[0];
      cy = best[5] / best[0];
    }
    found.add((
      color,
      (c + spread(cx)) / columns,
      spread(cy),
      color == null ? 0 : share
    ));
  }
  final strongest = found.fold(0.0, (m, z) => math.max(m, z.$4));
  if (strongest == 0) return const [];
  return [
    for (final (color, x, y, share) in found)
      MeshZone(
          color ?? const Color(0x00000000),
          x,
          y,
          color == null
              ? 0
              : math.max(share / strongest, TintLimits.meshMinStrength)),
  ];
}

/// Les couleurs d'appoint du maillage, tirées des nuances d'une image
/// (couleur, nombre de pixels) : les plus présentes d'abord, bridées
/// comme la teinte, assez éloignées d'elle et entre elles. Vide si
/// l'image n'a qu'une couleur.
List<Color> meshAccents(List<(Color, int)> swatches, Color tint,
    {bool vivid = false}) {
  final total = swatches.fold(0, (sum, s) => sum + s.$2);
  if (total == 0) return const [];
  final sorted = [...swatches]..sort((a, b) => b.$2.compareTo(a.$2));
  double gap(Color a, Color b) {
    final d = (HSLColor.fromColor(a).hue - HSLColor.fromColor(b).hue).abs();
    return math.min(d, 360 - d);
  }

  final picked = <Color>[];
  for (final (raw, population) in sorted) {
    if (picked.length == TintLimits.meshAccents) break;
    if (population / total < TintLimits.meshMinShare) continue;
    final clamped = clampTint(raw, vivid: vivid);
    if (clamped == null) continue;
    if ([tint, ...picked]
        .any((c) => gap(c, clamped) < TintLimits.meshMinHueGap)) {
      continue;
    }
    picked.add(clamped);
  }
  return picked;
}

/// Une couleur ramenée dans les bornes d'un fond (clarté, saturation,
/// contraste avec le texte principal) ; null si elle ne peut pas l'être.
Color? clampTint(Color raw, {bool vivid = false}) {
  final hsl = HSLColor.fromColor(raw);
  if (hsl.saturation < TintLimits.minUsableSaturation) return null;
  final hue = vivid ? PaletteService._amber(hsl.hue) : hsl.hue;
  final tint = hsl
      .withHue(hue)
      .withSaturation(hsl.saturation.clamp(0.0,
          vivid ? TintLimits.vividMaxSaturation : TintLimits.maxSaturation))
      .withLightness(
        hsl.lightness.clamp(TintLimits.minLightness, TintLimits.maxLightness),
      )
      .toColor();
  if (contrastRatio(AppColors.textPrimary, tint) < TintLimits.minContrast) {
    return null;
  }
  return tint;
}

// ---------------------------------------------------------------------------
// Cache — interface à brancher sur la table Drift `palette_cache`
// ---------------------------------------------------------------------------

abstract interface class PaletteCacheStore {
  Future<int?> read(String itemId);
  Future<void> write(String itemId, int argb);
}

/// Repli mémoire, utile en test ou tant que la table n'est pas branchée.
class InMemoryPaletteCache implements PaletteCacheStore {
  final _map = <String, int>{};

  @override
  Future<int?> read(String itemId) async => _map[itemId];

  @override
  Future<void> write(String itemId, int argb) async => _map[itemId] = argb;
}

// ---------------------------------------------------------------------------
// Service
// ---------------------------------------------------------------------------

class PaletteService {
  PaletteService(this._cache);

  final PaletteCacheStore _cache;

  /// Anti-doublon : plusieurs widgets peuvent demander le même item en même
  /// temps pendant le défilement.
  final _inFlight = <String, Future<HeroPalette>>{};

  /// Les couleurs d'appoint déjà demandées, le temps de la session.
  final _accents = <String, Future<List<Color>>>{};

  /// La clé du cache où vit le nombre de couleurs d'appoint de [itemId] ;
  /// chacune vit ensuite sous `clé:rang`.
  static String meshKey(String itemId, {bool vivid = false}) =>
      'mesh:${vivid ? 'vivid:' : ''}$itemId';

  /// Les couleurs d'appoint du fond maillé d'une fiche (cf. [meshAccents]),
  /// autour de [tint], la teinte déjà retenue. Gardées en cache comme elle ;
  /// vide en cas d'échec.
  Future<List<Color>> accentsFor({
    required String itemId,
    required ImageProvider image,
    required Color tint,
    bool vivid = false,
  }) {
    final key = meshKey(itemId, vivid: vivid);
    return _accents.putIfAbsent(key, () async {
      try {
        if (await _cache.read(key) case final count?) {
          return [
            for (var i = 0; i < count; i++)
              if (await _cache.read('$key:$i') case final argb?) Color(argb),
          ];
        }
        final generator = await _generate(image);
        final accents = meshAccents([
          for (final c in generator.paletteColors) (c.color, c.population)
        ], tint, vivid: vivid);
        for (var i = 0; i < accents.length; i++) {
          await _cache.write('$key:$i', accents[i].toARGB32());
        }
        await _cache.write(key, accents.length);
        return accents;
      } catch (_) {
        _accents.remove(key);
        return const [];
      }
    });
  }

  /// Les zones de couleur déjà demandées, le temps de la session.
  final _zones = <String, Future<List<MeshZone>>>{};

  /// La clé du cache des zones de [itemId] : leur nombre, puis `clé:rang`
  /// (couleur) et `clé:rang:p` (position et force).
  static String zonesKey(String itemId, {bool vivid = false}) =>
      'zones:${vivid ? 'vivid:' : ''}$itemId';

  /// Les couleurs de [image] là où elles se trouvent (cf. [meshZones]),
  /// pour le maillage de l'accueil. Gardées en cache ; vide en cas d'échec.
  Future<List<MeshZone>> zonesFor({
    required String itemId,
    required ImageProvider image,
    bool vivid = false,
  }) {
    final key = zonesKey(itemId, vivid: vivid);
    return _zones.putIfAbsent(key, () async {
      try {
        if (await _cache.read(key) case final count?) {
          final zones = <MeshZone>[];
          for (var i = 0; i < count; i++) {
            final argb = await _cache.read('$key:$i');
            final packed = await _cache.read('$key:$i:p');
            if (argb != null && packed != null) {
              zones.add(MeshZone.unpack(argb, packed));
            }
          }
          return zones;
        }
        final decoded = await _decode(ResizeImage(image,
            width: TintLimits.meshSample.width.toInt(),
            height: TintLimits.meshSample.height.toInt(),
            policy: ResizeImagePolicy.fit));
        final bytes = await decoded.image.toByteData();
        final zones = bytes == null
            ? const <MeshZone>[]
            : meshZones(bytes.buffer.asUint8List(), decoded.image.width,
                decoded.image.height,
                vivid: vivid);
        decoded.dispose();
        for (var i = 0; i < zones.length; i++) {
          await _cache.write('$key:$i', zones[i].color.toARGB32());
          await _cache.write('$key:$i:p', zones[i].packed);
        }
        await _cache.write(key, zones.length);
        return zones;
      } catch (_) {
        _zones.remove(key);
        return const [];
      }
    });
  }

  Future<ImageInfo> _decode(ImageProvider image) {
    final done = Completer<ImageInfo>();
    final stream = image.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      if (!done.isCompleted) done.complete(info);
      stream.removeListener(listener);
    }, onError: (error, stack) {
      if (!done.isCompleted) done.completeError(error, stack);
      stream.removeListener(listener);
    });
    stream.addListener(listener);
    return done.future;
  }

  /// Renvoie la palette du bandeau pour [itemId].
  ///
  /// [seedColor] permet de passer la couleur moyenne du blurhash renvoyé par
  /// Jellyfin : elle sert d'affichage immédiat avant que la jaquette soit
  /// téléchargée. Elle passe par le même bridage.
  ///
  /// [vivid] : la teinte vive des fiches (réglage) — la couleur la plus
  /// vibrante de l'image plutôt que la plus sourde, moins bridée en
  /// saturation. Elle a son propre cache.
  Future<HeroPalette> forItem({
    required String itemId,
    required ImageProvider image,
    bool vivid = false,
  }) {
    final key = vivid ? 'vivid:$itemId' : itemId;
    return _inFlight.putIfAbsent(key, () async {
      try {
        final cached = await _cache.read(key);
        if (cached != null) return _buildFrom(Color(cached), vivid: vivid);

        final extracted = await _extract(image, vivid: vivid);
        if (extracted == null) return HeroPalette.fallback;

        await _cache.write(key, extracted.toARGB32());
        return _buildFrom(extracted, vivid: vivid);
      } catch (_) {
        return HeroPalette.fallback;
      } finally {
        _inFlight.remove(key);
      }
    });
  }

  /// Version synchrone à partir d'une couleur déjà connue (blurhash).
  HeroPalette fromSeed(Color seed, {bool vivid = false}) =>
      _buildFrom(seed, vivid: vivid);

  // -------------------------------------------------------------------------

  Future<Color?> _extract(ImageProvider image, {bool vivid = false}) async {
    final generator = await _generate(image);

    // Vive : la couleur signature de l'image, saturée, comme une pochette ;
    // sa version sombre d'abord, qui reste riche une fois sous les bornes
    // de clarté (l'éclatante, assombrie, devient terne).
    if (vivid) {
      return generator.darkVibrantColor?.color ??
          generator.vibrantColor?.color ??
          generator.dominantColor?.color;
    }
    // DarkMuted d'abord : c'est la seule cible pensée pour un fond sombre.
    // Les autres sont trop lumineuses et sortent des bornes après bridage.
    return generator.darkMutedColor?.color ??
        generator.darkVibrantColor?.color ??
        generator.dominantColor?.color;
  }

  Future<PaletteGenerator> _generate(ImageProvider image) =>
      PaletteGenerator.fromImageProvider(
        // ImageConfiguration.size is only a hint; enforce the decode dimensions.
        ResizeImage(image,
            width: TintLimits.thumbSize.width.toInt(),
            height: TintLimits.thumbSize.height.toInt(),
            policy: ResizeImagePolicy.fit),
        maximumColorCount: TintLimits.maxColorCount,
      );

  HeroPalette _buildFrom(Color raw, {bool vivid = false}) {
    final hsl = HSLColor.fromColor(raw);

    // Jaquette trop désaturée : le repli neutre est plus beau qu'un gris sale.
    if (hsl.saturation < TintLimits.minUsableSaturation) {
      return HeroPalette.fallback;
    }

    // Un jaune assombri devient olive : la teinte vive le pousse vers
    // l'ambre, qui reste chaud et profond sous les bornes de clarté.
    final hue = vivid ? _amber(hsl.hue) : hsl.hue;
    final tint = hsl
        .withHue(hue)
        .withSaturation(hsl.saturation.clamp(0.0,
            vivid ? TintLimits.vividMaxSaturation : TintLimits.maxSaturation))
        .withLightness(
          hsl.lightness.clamp(TintLimits.minLightness, TintLimits.maxLightness),
        )
        .toColor();

    // Vérification, pas supposition.
    if (contrastRatio(AppColors.textPrimary, tint) < TintLimits.minContrast) {
      return HeroPalette.fallback;
    }

    // La teinte de fond est valide à ce stade — elle est retenue même si le
    // texte secondaire teinté n'atteint pas son propre seuil : les deux
    // décisions sont indépendantes, l'échec de l'un ne doit pas jeter
    // l'autre, qui était pourtant bon.
    final secondary = _shiftedSecondary(hue, tint);
    final effectiveSecondary =
        contrastRatio(secondary, tint) >= TintLimits.minSecondaryContrast
            ? secondary
            : AppColors.textSecondary;

    return HeroPalette(
      tint: tint,
      textSecondary: effectiveSecondary,
      isFallback: false,
      light: _light(hsl.withHue(hue), vivid: vivid),
    );
  }

  /// Ramène les jaunes (40–70°) vers l'ambre (30°), progressivement.
  static double _amber(double hue) {
    if (hue < TintLimits.yellowFrom || hue > TintLimits.yellowTo) return hue;
    final t = (hue - TintLimits.yellowFrom) /
        (TintLimits.yellowTo - TintLimits.yellowFrom);
    return TintLimits.amberHue +
        (hue - TintLimits.amberHue) * (1 - math.sin(t * math.pi) * .7);
  }

  /// La teinte très claire : jamais plus saturée que l'image, assez claire
  /// pour du texte sombre (vérifié ; sinon un cran plus claire).
  Color _light(HSLColor hsl, {required bool vivid}) {
    final saturation = math.min(hsl.saturation,
        vivid ? TintLimits.vividLightSaturation : TintLimits.lightSaturation);
    var lightness = TintLimits.lightLightness;
    var light = HSLColor.fromAHSL(1, hsl.hue, saturation, lightness).toColor();
    while (contrastRatio(AppColors.background, light) <
            TintLimits.minLightContrast &&
        lightness < .96) {
      lightness += .02;
      light = HSLColor.fromAHSL(1, hsl.hue, saturation, lightness).toColor();
    }
    return light;
  }

  /// Cherche la clarté la plus basse (donc la plus proche de la teinte, la
  /// moins "délavée") d'une variante teintée du gris secondaire qui atteint
  /// [TintLimits.minSecondaryContrast] contre [tint]. Le contraste croît
  /// avec la clarté à teinte/saturation fixes : recherche dichotomique.
  Color _shiftedSecondary(double hue, Color tint) {
    HSLColor candidateAt(double lightness) =>
        HSLColor.fromAHSL(1.0, hue, 0.12, lightness);

    // Même blanc pur n'atteint pas le seuil (teinte de fond anormalement
    // claire) : c'est le mieux qu'on puisse faire, on ne cherche pas plus.
    final brightest = candidateAt(1.0).toColor();
    if (contrastRatio(brightest, tint) < TintLimits.minSecondaryContrast) {
      return brightest;
    }

    var low = 0.0; // contraste connu insuffisant
    var high = 1.0; // contraste connu suffisant
    for (var i = 0; i < 16; i++) {
      final mid = (low + high) / 2;
      final contrast = contrastRatio(candidateAt(mid).toColor(), tint);
      if (contrast >= TintLimits.minSecondaryContrast) {
        high = mid;
      } else {
        low = mid;
      }
    }

    return candidateAt(high).toColor();
  }
}

// ---------------------------------------------------------------------------
// Contraste — WCAG 2.1
// ---------------------------------------------------------------------------

double relativeLuminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : _pow((v + 0.055) / 1.055, 2.4);

  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double contrastRatio(Color a, Color b) {
  final la = relativeLuminance(a);
  final lb = relativeLuminance(b);
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

double _pow(double x, double exp) => math.pow(x, exp).toDouble();
