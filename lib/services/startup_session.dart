import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/theme/light_mode.dart';

import 'package:kinos/services/startup_uptime/windows_uptime_stub.dart'
    if (dart.library.ffi) 'package:kinos/services/startup_uptime/windows_uptime_io.dart';

/// Animation de démarrage à jouer.
enum StartupIntro {
  /// Premier lancement depuis le démarrage de la machine : la version
  /// longue (gros plan, pièces venues des bords, clap).
  long,

  /// Kinos a déjà été ouvert depuis : la même intro, sans le mot.
  short,

  /// L'ancienne animation : l'assemblage court et l'ouverture en iris, sans
  /// projecteur ni sons.
  legacy,

  /// À l'essai, caché (`KINOS_STARTUP_INTRO=video`) : la version longue
  /// précalculée dans Blender (`tools/blender/intro_concepts.py`), jouée
  /// en vidéo et teintée de la dominante du film.
  video,

  /// Le style « 1.0 », complet : les films du profil. Il se joue pendant que
  /// l'accueil se prépare.
  films,

  /// Le même en rapide : la moitié du temps, des films au hasard.
  filmsShort,
}

/// Réglage « Animation de démarrage ».
enum StartupIntroMode {
  /// Complète au premier lancement depuis le démarrage de la machine, puis
  /// rapide (par défaut).
  auto,

  /// Toujours complète (avec « KINOS »).
  full,

  /// Toujours rapide (sans « KINOS »).
  quick,

  /// L'ancienne animation.
  legacy,
}

const startupIntroModeKey = 'startupIntroMode';

StartupIntroMode startupIntroMode(SharedPreferences preferences) =>
    StartupIntroMode.values
        .asNameMap()[preferences.getString(startupIntroModeKey)] ??
    StartupIntroMode.auto;

/// L'intro que le mode léger laisse jouer : la rapide au palier moyen,
/// l'ancienne animation (sans projecteur ni sons) au palier fort.
StartupIntroMode lightIntroMode(StartupIntroMode mode, LightMode light) =>
    switch (light) {
      LightMode.off => mode,
      LightMode.medium =>
        mode == StartupIntroMode.legacy ? mode : StartupIntroMode.quick,
      LightMode.strong => StartupIntroMode.legacy,
    };

/// Le réglage, pour l'écran des réglages.
final startupIntroModeProvider = StateProvider<StartupIntroMode>(
    (ref) => startupIntroMode(ref.watch(sharedPreferencesProvider)));

void setStartupIntroMode(WidgetRef ref, StartupIntroMode mode) {
  ref.read(startupIntroModeProvider.notifier).state = mode;
  ref.read(sharedPreferencesProvider).setString(startupIntroModeKey, mode.name);
}

/// Réglage « Style de l'intro » : le décor de l'animation complète.
enum StartupIntroStyle {
  /// L'aurore : l'intro de la v0.18.2, le K qui se construit dans la
  /// lumière, de grandes taches floues dans la teinte du film au clap.
  aurora,

  /// « 1.0 » : les films du profil, une ligne de lumière chacun, calculés en
  /// direct (`lib/update_intro/`). A pris la place de la galerie de verre.
  films,

  /// La galaxie (par défaut sous Linux et macOS, cf.
  /// [defaultStartupIntroStyle]) :
  /// l'intro précalculée dans Blender, jouée en vidéo (cf. [StartupIntro.video]). Les lancements rapides gardent la
  /// galerie.
  galaxy,
}

const startupIntroStyleKey = 'startupIntroStyle';

StartupIntroStyle startupIntroStyle(SharedPreferences preferences) {
  final name = preferences.getString(startupIntroStyleKey);
  // La galerie n'est plus au choix : qui l'avait prend sa remplaçante.
  if (name == 'gallery') return StartupIntroStyle.films;
  return StartupIntroStyle.values.asNameMap()[name] ??
      defaultStartupIntroStyle();
}

/// Le style par défaut : la galaxie sous Linux et macOS, où l'intro vidéo
/// est éprouvée ; ailleurs « 1.0 », sans vidéo (Windows n'est pas encore testé). La
/// machine virtuelle macOS de la CI, sans lecture vidéo accélérée, se lance
/// avec `KINOS_STARTUP_INTRO=long`. La galaxie reste au choix partout.
StartupIntroStyle defaultStartupIntroStyle() => !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.linux ||
            defaultTargetPlatform == TargetPlatform.macOS)
    ? StartupIntroStyle.galaxy
    : StartupIntroStyle.films;

/// Le réglage, pour l'écran des réglages.
final startupIntroStyleProvider = StateProvider<StartupIntroStyle>(
    (ref) => startupIntroStyle(ref.watch(sharedPreferencesProvider)));

void setStartupIntroStyle(WidgetRef ref, StartupIntroStyle style) {
  ref.read(startupIntroStyleProvider.notifier).state = style;
  ref
      .read(sharedPreferencesProvider)
      .setString(startupIntroStyleKey, style.name);
}

/// Dernier lancement de Kinos, en millisecondes depuis l'époque Unix.
const startupLastLaunchKey = 'startupLastLaunch';

/// Choisit l'animation de démarrage et note ce lancement.
///
/// Le réglage [StartupIntroMode] décide ; en automatique, la version longue
/// se joue au premier lancement depuis le démarrage de
/// la machine (le dernier lancement noté est plus ancien que le démarrage),
/// et au tout premier lancement. Si l'heure de démarrage est inconnue, la
/// version courte : mieux vaut la rater que la rejouer à chaque fois.
///
/// `KINOS_STARTUP_INTRO=long`, `short` ou `legacy` force l'une ou l'autre
/// (mise au point), avant le réglage ; `video`, l'intro vidéo ; `films` et
/// `films-long`, la rapide et la complète du style « 1.0 ». Le style galaxie
/// ([StartupIntroStyle]) remplace la version longue par la vidéo ; « 1.0 » a
/// les deux longueurs.
/// Le lancement est noté dans tous les cas : revenu en automatique, le
/// choix repart d'une base juste.
StartupIntro resolveStartupIntro(
  SharedPreferences preferences, {
  DateTime? now,
  DateTime? bootTime,
  Map<String, String>? environment,
}) {
  final forced = (environment ?? _environment())['KINOS_STARTUP_INTRO'];
  final last = preferences.getInt(startupLastLaunchKey);
  final current = now ?? DateTime.now();
  // Sans attendre : la décision ne dépend que de la valeur précédente.
  preferences.setInt(startupLastLaunchKey, current.millisecondsSinceEpoch);
  if (forced == 'long') return StartupIntro.long;
  if (forced == 'short') return StartupIntro.short;
  if (forced == 'legacy') return StartupIntro.legacy;
  if (forced == 'video') return StartupIntro.video;
  if (forced == 'films') return StartupIntro.filmsShort;
  if (forced == 'films-long') return StartupIntro.films;
  final length = switch (lightIntroMode(
      startupIntroMode(preferences), lightModeOf(preferences))) {
    StartupIntroMode.full => StartupIntro.long,
    StartupIntroMode.quick => StartupIntro.short,
    StartupIntroMode.legacy => StartupIntro.legacy,
    StartupIntroMode.auto => _automatic(last, bootTime),
  };
  final style = startupIntroStyle(preferences);
  if (length == StartupIntro.short && style == StartupIntroStyle.films) {
    return StartupIntro.filmsShort;
  }
  // Les autres styles n'existent qu'en version complète ; leurs lancements
  // rapides gardent la galerie.
  if (length != StartupIntro.long) return length;
  return switch (style) {
    StartupIntroStyle.galaxy => StartupIntro.video,
    StartupIntroStyle.films => StartupIntro.films,
    StartupIntroStyle.aurora => length,
  };
}

/// Les versions de « 1.0 » que les prochains lancements peuvent jouer, la plus
/// probable d'abord. Vrai : la rapide.
List<bool> filmsAhead(StartupIntroStyle style, StartupIntroMode mode,
        {Map<String, String>? environment}) =>
    switch ((environment ?? _environment())['KINOS_STARTUP_INTRO']) {
      'films' => const [true],
      'films-long' => const [false],
      _ when style != StartupIntroStyle.films => const [],
      _ => switch (mode) {
          StartupIntroMode.auto => const [true, false],
          StartupIntroMode.quick => const [true],
          StartupIntroMode.full => const [false],
          StartupIntroMode.legacy => const [],
        },
    };

StartupIntro _automatic(int? last, DateTime? bootTime) {
  if (last == null) return StartupIntro.long;
  final boot = bootTime ?? systemBootTime();
  if (boot == null) return StartupIntro.short;
  return last < boot.millisecondsSinceEpoch
      ? StartupIntro.long
      : StartupIntro.short;
}

Map<String, String> _environment() => kIsWeb ? const {} : Platform.environment;

/// Heure de démarrage de la machine, ou `null` si elle est inconnue.
DateTime? systemBootTime() {
  if (kIsWeb) return null;
  try {
    final uptime = switch (defaultTargetPlatform) {
      TargetPlatform.linux || TargetPlatform.android => _linuxUptime(),
      TargetPlatform.macOS => null,
      TargetPlatform.windows => windowsUptime(),
      _ => null,
    };
    if (uptime != null) return DateTime.now().subtract(uptime);
    if (defaultTargetPlatform == TargetPlatform.macOS) return _macBootTime();
  } catch (_) {
    // Heure de démarrage illisible : la version courte.
  }
  return null;
}

/// `/proc/uptime` : secondes depuis le démarrage, puis temps d'inactivité.
Duration? _linuxUptime() {
  final seconds =
      double.tryParse(File('/proc/uptime').readAsStringSync().split(' ').first);
  return seconds == null
      ? null
      : Duration(microseconds: (seconds * 1e6).round());
}

/// `sysctl -n kern.boottime` : `{ sec = 1731822222, usec = 123 } …`.
DateTime? _macBootTime() {
  final result = Process.runSync('sysctl', ['-n', 'kern.boottime']);
  final seconds =
      RegExp(r'sec = (\d+)').firstMatch(result.stdout.toString())?.group(1);
  return seconds == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(int.parse(seconds) * 1000);
}
