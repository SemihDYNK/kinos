import 'package:flutter/widgets.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/providers/shared_provider.dart';

/// Le mode léger, pour un petit PC : par paliers, chacun reprend tout ce que
/// coupe le précédent. Réglage local, propre à la machine.
enum LightMode {
  /// Tous les effets.
  off,

  /// Ce qui coûte cher sans beaucoup se voir : le halo des affiches, les
  /// fonds maillés, l'aperçu de la barre du lecteur décodé par Kinos, la
  /// version longue de l'intro.
  medium,

  /// Tout : en plus, le verre sans flou, l'ancienne intro, et une image du
  /// lecteur mise à l'échelle au plus simple.
  strong;

  /// Ni halo autour des affiches, ni fond maillé.
  bool get calmImages => this != off;

  /// L'aperçu de la barre ne montre que les vignettes du serveur.
  bool get serverPreviewOnly => this != off;

  /// Le verre est un voile sombre, sans flou.
  bool get flatGlass => this == strong;

  /// mpv met l'image à l'échelle au plus simple.
  bool get fastScaling => this == strong;
}

const lightModeKey = 'lightMode';

LightMode lightModeOf(SharedPreferences preferences) =>
    LightMode.values.asNameMap()[preferences.getString(lightModeKey)] ??
    LightMode.off;

final lightModeProvider = StateProvider<LightMode>((ref) {
  try {
    return lightModeOf(ref.watch(sharedPreferencesProvider));
  } on UnimplementedError {
    // Sans préférences (tests, démarrage incomplet) : tous les effets.
    return LightMode.off;
  }
});

void setLightMode(WidgetRef ref, LightMode mode) {
  ref.read(lightModeProvider.notifier).state = mode;
  ref.read(sharedPreferencesProvider).setString(lightModeKey, mode.name);
}

/// Le palier, pour les surfaces et les peintres qui n'ont pas de `ref` :
/// posé sous l'app, il les reconstruit quand il change.
class LightModeScope extends InheritedWidget {
  const LightModeScope({required this.mode, required super.child, super.key});
  final LightMode mode;

  static LightMode of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LightModeScope>()?.mode ??
      LightMode.off;

  @override
  bool updateShouldNotify(LightModeScope old) => old.mode != mode;
}
