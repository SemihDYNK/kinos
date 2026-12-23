import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/services/startup_session.dart';

void main() {
  final boot = DateTime(2026, 11, 17, 8);
  final now = DateTime(2026, 11, 17, 20);

  Future<SharedPreferences> prefs([DateTime? lastLaunch]) async {
    // La longueur seule : le style aurore garde la version longue calculée.
    SharedPreferences.setMockInitialValues({
      if (lastLaunch != null)
        startupLastLaunchKey: lastLaunch.millisecondsSinceEpoch,
      startupIntroStyleKey: StartupIntroStyle.aurora.name,
    });
    return SharedPreferences.getInstance();
  }

  StartupIntro resolve(SharedPreferences p,
          {DateTime? bootTime, Map<String, String> env = const {}}) =>
      resolveStartupIntro(p,
          now: now, bootTime: bootTime ?? boot, environment: env);

  test('tout premier lancement : version longue', () async {
    expect(resolve(await prefs()), StartupIntro.long);
  });

  test('premier lancement depuis le démarrage de la machine : version longue',
      () async {
    expect(resolve(await prefs(boot.subtract(const Duration(hours: 3)))),
        StartupIntro.long);
  });

  test('déjà lancé depuis le démarrage : version courte', () async {
    expect(resolve(await prefs(boot.add(const Duration(hours: 2)))),
        StartupIntro.short);
  });

  test('chaque lancement est noté : le suivant est court', () async {
    final p = await prefs(boot.subtract(const Duration(days: 1)));
    expect(resolve(p), StartupIntro.long);
    expect(p.getInt(startupLastLaunchKey), now.millisecondsSinceEpoch);
    expect(resolve(p), StartupIntro.short);
  });

  test('KINOS_STARTUP_INTRO force la version, et note quand même le lancement',
      () async {
    final p = await prefs(boot.add(const Duration(hours: 2)));
    expect(resolve(p, env: const {'KINOS_STARTUP_INTRO': 'long'}),
        StartupIntro.long);
    expect(resolve(await prefs(), env: const {'KINOS_STARTUP_INTRO': 'short'}),
        StartupIntro.short);
    expect(resolve(await prefs(), env: const {'KINOS_STARTUP_INTRO': 'video'}),
        StartupIntro.video,
        reason: 'l\'intro vidéo à l\'essai, absente des réglages');
    expect(p.getInt(startupLastLaunchKey), now.millisecondsSinceEpoch);
  });

  test('le réglage force l\'animation, et le lancement est quand même noté',
      () async {
    Future<StartupIntro> withMode(StartupIntroMode mode,
        {DateTime? lastLaunch}) async {
      SharedPreferences.setMockInitialValues({
        startupIntroModeKey: mode.name,
        startupIntroStyleKey: StartupIntroStyle.aurora.name,
        if (lastLaunch != null)
          startupLastLaunchKey: lastLaunch.millisecondsSinceEpoch,
      });
      final p = await SharedPreferences.getInstance();
      final intro = resolve(p);
      expect(p.getInt(startupLastLaunchKey), now.millisecondsSinceEpoch);
      return intro;
    }

    final sameSession = boot.add(const Duration(hours: 2));
    expect(await withMode(StartupIntroMode.full, lastLaunch: sameSession),
        StartupIntro.long);
    expect(await withMode(StartupIntroMode.quick), StartupIntro.short,
        reason: 'même au tout premier lancement');
    expect(await withMode(StartupIntroMode.legacy), StartupIntro.legacy);
    expect(await withMode(StartupIntroMode.auto, lastLaunch: sameSession),
        StartupIntro.short);
  });

  test('KINOS_STARTUP_INTRO=legacy force l\'ancienne animation', () async {
    expect(resolve(await prefs(), env: const {'KINOS_STARTUP_INTRO': 'legacy'}),
        StartupIntro.legacy);
  });

  test('l\'heure de démarrage de cette machine se lit', () {
    final boot = systemBootTime();
    expect(boot, isNotNull);
    expect(boot!.isBefore(DateTime.now()), isTrue);
  });

  test('style galaxie : la vidéo remplace la version longue seulement',
      () async {
    final p = await prefs();
    await p.setString(startupIntroStyleKey, StartupIntroStyle.galaxy.name);
    expect(resolve(p), StartupIntro.video);
    // Déjà lancé depuis le démarrage : la version courte reste calculée.
    expect(resolve(p), StartupIntro.short);
  });

  test('style « 1.0 » : Complète, Rapide et Automatique ont leur version',
      () async {
    final p = await prefs();
    await p.setString(startupIntroStyleKey, StartupIntroStyle.films.name);
    // Automatique : complète depuis le démarrage de la machine, puis rapide.
    expect(resolve(p), StartupIntro.films);
    expect(resolve(p), StartupIntro.filmsShort);
    for (final (mode, intro) in [
      (StartupIntroMode.full, StartupIntro.films),
      (StartupIntroMode.quick, StartupIntro.filmsShort),
      (StartupIntroMode.legacy, StartupIntro.legacy),
    ]) {
      await p.setString(startupIntroModeKey, mode.name);
      expect(resolve(p), intro);
      expect(resolve(p), intro);
    }
    expect(resolve(p, env: const {'KINOS_STARTUP_INTRO': 'films'}),
        StartupIntro.filmsShort);
    expect(resolve(p, env: const {'KINOS_STARTUP_INTRO': 'films-long'}),
        StartupIntro.films);
  });

  test('les films du prochain démarrage : ceux des versions qui peuvent venir',
      () {
    List<bool> ahead(StartupIntroStyle style, StartupIntroMode mode) =>
        filmsAhead(style, mode, environment: const {});
    const films = StartupIntroStyle.films;
    expect(ahead(films, StartupIntroMode.auto), [true, false]);
    expect(ahead(films, StartupIntroMode.quick), [true]);
    expect(ahead(films, StartupIntroMode.full), [false]);
    expect(ahead(films, StartupIntroMode.legacy), isEmpty);
    expect(ahead(StartupIntroStyle.galaxy, StartupIntroMode.full), isEmpty);
  });

  test('qui avait choisi la galerie prend « 1.0 »', () async {
    final p = await prefs();
    await p.setString(startupIntroStyleKey, 'gallery');
    expect(startupIntroStyle(p), StartupIntroStyle.films);
    expect(resolve(p), StartupIntro.films);
  });

  test('style aurore : la version longue calculée', () async {
    final p = await prefs();
    await p.setString(startupIntroStyleKey, StartupIntroStyle.aurora.name);
    expect(resolve(p), StartupIntro.long);
    expect(startupIntroStyle(p), StartupIntroStyle.aurora);
  });

  test('sans réglage : la galaxie sous Linux et macOS, « 1.0 » ailleurs',
      () async {
    SharedPreferences.setMockInitialValues({});
    final p = await SharedPreferences.getInstance();
    try {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(startupIntroStyle(p), StartupIntroStyle.galaxy);
      expect(resolve(p), StartupIntro.video);
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      expect(startupIntroStyle(p), StartupIntroStyle.galaxy);
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      expect(startupIntroStyle(p), StartupIntroStyle.films);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
