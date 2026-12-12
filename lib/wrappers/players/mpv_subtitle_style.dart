import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'package:kinos/models/settings/subtitle_settings_model.dart';

/// Les réglages de sous-titres traduits en propriétés mpv : sur ordinateur,
/// c'est mpv (libass) qui les dessine dans l'image, pas Flutter.
///
/// mpv compte en pixels d'une fenêtre haute de 720. Les réglages par défaut
/// de Kinos (taille 60, contour 4) donnent la taille et le contour par
/// défaut de mpv (38 et 1,65).
///
/// Les sous-titres ASS gardent leur propre style, et les images (PGS) ne
/// peuvent pas en changer : seule une position très haute (`sub-pos`) les
/// déplace.
Map<String, String> mpvSubtitleProperties(SubtitleSettingsModel settings) {
  final boxed = settings.backGroundColor.a > 0;
  final height = settings.verticalOffset.clamp(0.0, 1.0) * _referenceHeight;
  final margin = math.min(height, _maxMargin);
  return {
    'sub-font-size': (settings.fontSize * _fontScale).toStringAsFixed(1),
    'sub-bold':
        settings.fontWeight.value >= FontWeight.bold.value ? 'yes' : 'no',
    'sub-color': _mpvColor(settings.color),
    // Noms historiques, encore acceptés : les mpv embarqués sous Windows et
    // macOS ne connaissent pas tous `sub-outline-*`.
    'sub-border-color': _mpvColor(settings.outlineColor),
    'sub-border-size': (settings.outlineSize * _outlineScale).toStringAsFixed(2),
    'sub-border-style': boxed ? 'background-box' : 'outline-and-shadow',
    // Une seule couleur pour le fond et l'ombre, selon le style ci-dessus.
    'sub-back-color': _mpvColor(boxed
        ? settings.backGroundColor
        : const Color(0xFF000000)
            .withValues(alpha: settings.shadow.clamp(0.0, 1.0))),
    'sub-shadow-offset':
        boxed ? '0' : (settings.shadow * _shadowScale).toStringAsFixed(2),
    'sub-margin-y': margin.round().toString(),
    // Au-delà de ce que la marge permet, c'est la position qui prend le
    // relais ; sinon elle reste à 100, pour ne pas déplacer les ASS.
    'sub-pos':
        (100 - (height - margin) / _referenceHeight * 100).toStringAsFixed(1),
  };
}

const _referenceHeight = 720.0;
const _maxMargin = 300.0;
const _fontScale = 38 / 60;
const _outlineScale = 1.65 / 4;
const _shadowScale = 2.0;

/// `#AARRGGBB`, le format des couleurs de mpv.
String _mpvColor(Color color) =>
    '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';
