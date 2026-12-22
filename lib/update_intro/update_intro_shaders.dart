import 'dart:ui' as ui;

import 'package:logging/logging.dart';

/// Le verre et la lumière de l'intro. Sans eux (échec, carte trop lente), le
/// dessin plus simple prend la suite.
abstract final class UpdateIntroShaders {
  static ui.FragmentProgram? light, word;
  static Future<void>? _loading;

  /// Les charge une fois. N'échoue jamais.
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    try {
      final loaded = await Future.wait([
        ui.FragmentProgram.fromAsset('shaders/intro_light.frag'),
        ui.FragmentProgram.fromAsset('shaders/intro_word.frag'),
      ]);
      light = loaded[0];
      word = loaded[1];
    } catch (error) {
      Logger('UpdateIntro').warning('Lumière de l\'intro indisponible', error);
    }
  }
}
