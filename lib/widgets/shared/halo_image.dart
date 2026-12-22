import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'package:kinos/theme/app_theme.dart';

/// La lumière d'une affiche, floutée d'avance dans une petite image : ses
/// couleurs, chacune du côté où elle s'y trouve. L'image contient déjà le vide
/// où la lumière s'éteint ([AppHalo.reach]) : étirée derrière la tuile, elle
/// ne peut pas avoir de bord.
///
/// null si l'affiche ne se charge pas. L'image rendue est une copie : à
/// libérer par qui la demande.
///
/// [spread] : la part de la portée normale que garde cette lumière.
Future<ui.Image?> haloImageOf(ImageProvider poster, Size tile,
    {double spread = 1}) async {
  if (tile.isEmpty) return null;
  // Deux tuiles presque de la même taille partagent la même lumière.
  final width = (tile.width / 16).round() * 16.0;
  if (width == 0) return null;
  final size = Size(width, width * tile.height / tile.width);
  final key = (poster, width, size.height.round(), spread);
  final pending = _cache.remove(key) ?? _bake(poster, size, spread);
  _cache[key] = pending;
  while (_cache.length > AppHalo.cached) {
    final oldest = _cache.remove(_cache.keys.first)!;
    unawaited(oldest.then((image) => image?.dispose()));
  }
  final image = await pending;
  if (image == null) {
    // Un échec de réseau n'est pas retenu.
    if (identical(_cache[key], pending)) _cache.remove(key);
    return null;
  }
  return image.clone();
}

// Le plus ancien d'abord.
final _cache =
    LinkedHashMap<(ImageProvider, double, int, double), Future<ui.Image?>>();

Future<ui.Image?> _bake(ImageProvider poster, Size tile, double spread) async {
  final full = await _load(poster);
  if (full == null) return null;
  final source = await _reduced(full);
  try {
    final dominant = await _dominantOf(source);
    final scale = AppHalo.bakeWidth / tile.width;
    final reach = AppHalo.reach * spread;
    final canvasSize = Size(
        (tile.width + 2 * reach) * scale, (tile.height + 2 * reach) * scale);
    final lamp = Rect.fromLTWH(reach * scale, reach * scale, tile.width * scale,
            tile.height * scale)
        .inflate(AppHalo.outset * spread * scale);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(canvasSize.width.ceil() / canvasSize.width,
          canvasSize.height.ceil() / canvasSize.height)
      ..saveLayer(
          Offset.zero & canvasSize,
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
                sigmaX: AppHalo.sigma * spread * scale,
                sigmaY: AppHalo.sigma * spread * scale,
                tileMode: TileMode.decal))
      ..drawImageRect(
          source,
          applyBoxFit(
                  BoxFit.cover,
                  Size(source.width.toDouble(), source.height.toDouble()),
                  lamp.size)
              .source
              .centeredIn(source),
          lamp,
          Paint()
            ..filterQuality = FilterQuality.medium
            ..colorFilter = ui.ColorFilter.matrix(_vivid));
    if (dominant != null) {
      canvas.drawRect(lamp,
          Paint()..color = dominant.withValues(alpha: AppHalo.dominantShare));
    }
    canvas.restore();
    final picture = recorder.endRecording();
    final image = await picture.toImage(
        canvasSize.width.ceil(), canvasSize.height.ceil());
    picture.dispose();
    return image;
  } finally {
    source.dispose();
  }
}

extension on Size {
  Rect centeredIn(ui.Image image) => Rect.fromCenter(
      center: Offset(image.width / 2, image.height / 2),
      width: width,
      height: height);
}

/// L'affiche en petit : assez pour ses couleurs, et vite relue.
Future<ui.Image> _reduced(ui.Image full) async {
  final width = AppHalo.bakeWidth.toInt();
  final height = math.max(1, (width * full.height / full.width).round());
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawImageRect(
      full,
      Offset.zero & Size(full.width.toDouble(), full.height.toDouble()),
      Offset.zero & Size(width.toDouble(), height.toDouble()),
      Paint()..filterQuality = FilterQuality.medium);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
    full.dispose();
  }
}

/// L'affiche telle que la tuile l'affiche, donc déjà en mémoire. Jamais par un
/// `ResizeImage` : ce serait une autre image pour Flutter, relue sur le disque
/// au moment du survol.
Future<ui.Image?> _load(ImageProvider poster) {
  final done = Completer<ui.Image?>();
  final stream = poster.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener((info, _) {
    if (!done.isCompleted) done.complete(info.image.clone());
    info.dispose();
    stream.removeListener(listener);
  }, onError: (_, __) {
    if (!done.isCompleted) done.complete(null);
    stream.removeListener(listener);
  });
  stream.addListener(listener);
  return done.future;
}

/// La couleur qui domine l'affiche, les plus vives pesant le plus ; un peu
/// éclaircie quand l'affiche est presque noire, sinon elle n'éclairerait rien.
/// null pour une affiche en noir et blanc.
Future<Color?> _dominantOf(ui.Image image) async {
  final data = await image.toByteData();
  if (data == null) return null;
  final pixels = Uint8List.sublistView(data);
  var r = 0.0, g = 0.0, b = 0.0, total = 0.0;
  for (var i = 0; i + 3 < pixels.length; i += 4) {
    final high = math.max(pixels[i], math.max(pixels[i + 1], pixels[i + 2]));
    final low = math.min(pixels[i], math.min(pixels[i + 1], pixels[i + 2]));
    final weight = (high - low).toDouble();
    r += pixels[i] * weight;
    g += pixels[i + 1] * weight;
    b += pixels[i + 2] * weight;
    total += weight;
  }
  if (total < pixels.length / 4 * AppHalo.minChroma) return null;
  final hsl = HSLColor.fromColor(Color.fromARGB(
      255, (r / total).round(), (g / total).round(), (b / total).round()));
  return hsl
      .withLightness(math.max(hsl.lightness, AppHalo.minLightness))
      .toColor();
}

/// Saturation et gain de la lumière.
final _vivid = () {
  const s = AppHalo.saturation, k = AppHalo.gain;
  const r = .2126 * (1 - s), g = .7152 * (1 - s), b = .0722 * (1 - s);
  return <double>[
    k * (r + s), k * g, k * b, 0, 0, //
    k * r, k * (g + s), k * b, 0, 0, //
    k * r, k * g, k * (b + s), 0, 0, //
    0, 0, 0, 1, 0,
  ];
}();
