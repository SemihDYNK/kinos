import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart' as mpv;
import 'package:media_kit_video/media_kit_video.dart';

import 'package:kinos/screens/shared/startup_mark.dart';
import 'package:kinos/services/background_players.dart';
import 'package:kinos/theme/app_theme.dart';

/// L'intro vidéo à l'essai (`KINOS_STARTUP_INTRO=video`) : la version
/// longue précalculée dans Blender (`tools/blender/intro_concepts.py`,
/// concept v6), jouée par mpv sans son (les sons restent ceux de
/// [StartupSounds], au clap de la vidéo) et teintée à l'affichage de la
/// dominante du film.
///
/// La vidéo est rendue autour d'une teinte de référence
/// ([AppBrand.startupVideoReferenceHue]) : une rotation de teinte l'amène
/// sur la dominante, les écarts d'irisation suivent et les blancs restent
/// blancs.
/// Journal de l'intro vidéo à l'essai, dans le terminal (mise au point).
void startupVideoLog(String message) {
  // ignore: avoid_print
  print('[intro vidéo] ${_clock.elapsedMilliseconds} ms : $message');
}

final _clock = Stopwatch()..start();

class StartupVideo {
  StartupVideo._(this.player, this.controller) {
    player.stream.completed.listen((done) {
      if (done) startupVideoLog('fin du fichier atteinte');
    });
  }

  final mpv.Player player;
  final VideoController controller;

  /// La boucle d'attente puis l'intro, dans un seul fichier : la boucle
  /// ([AppDurations.startupVideoLoop]) revient exactement à son point de
  /// départ, qui est aussi la première image de l'intro. mpv la rejoue
  /// (boucle A-B) tant que la dominante du film n'est pas connue ; levée,
  /// la lecture continue dans l'intro, sans coupure.
  static const _asset = 'asset:///assets/intro/intro.mp4';

  /// Durée de l'intro : celle de l'intro longue.
  static final duration = AppDurations.startupIntro;
  static final _loop = AppDurations.startupVideoLoop;

  /// Le lecteur de ce lancement : un seul, quel que soit le nombre
  /// d'écrans de démarrage qui le demandent (la garde de navigation peut en
  /// ouvrir deux).
  static Future<StartupVideo?>? _shared;

  /// Prépare le lecteur et attend la première image ; `null` si la vidéo
  /// n'est pas prête à temps ([AppDurations.startupVideoPrepare]) :
  /// l'intro calculée en direct la remplace.
  static Future<StartupVideo?> prepare() => _shared ??= _prepare();

  static Future<StartupVideo?> _prepare() async {
    if (kIsWeb) return null;
    mpv.Player? player;
    try {
      mpv.MediaKit.ensureInitialized();
      player = openBackgroundPlayer(const mpv.PlayerConfiguration(
          title: 'Kinos', logLevel: mpv.MPVLogLevel.error));
      final controller = VideoController(player,
          configuration: const VideoControllerConfiguration(
              enableHardwareAcceleration: true));
      final native = player.platform;
      if (native is mpv.NativePlayer) {
        // La dernière image reste à l'écran : le mot posé, pendant
        // l'attente puis sous l'ouverture.
        await native.setProperty('keep-open', 'yes');
        await native.setProperty('loop-file', 'no');
        await native.setProperty('ab-loop-a', '0');
        await native.setProperty('ab-loop-b', '${_loop.inMicroseconds / 1e6}');
      }
      await player.setVolume(0);
      await player.open(mpv.Media(_asset), play: false);
      await controller.waitUntilFirstFrameRendered
          .timeout(AppDurations.startupVideoPrepare);
      startupVideoLog('première image prête');
      return StartupVideo._(player, controller);
    } catch (error) {
      startupVideoLog('indisponible ($error) : intro calculée');
      if (player != null) unawaited(disposeBackgroundPlayer(player));
      return null;
    }
  }

  bool get _open => backgroundPlayerOpen(player);
  bool _intro = false, _playing = false;

  bool _wantsPlay = false;
  Timer? _hold;

  /// Lance la lecture. La première image reste d'abord à l'écran, au plus
  /// [AppDurations.startupVideoHold] : la dominante arrive souvent juste
  /// après, et l'intro part alors directement, sans boucle. Sinon, la
  /// boucle tourne jusqu'à son arrivée.
  void play() {
    if (!_open || _wantsPlay) return;
    _wantsPlay = true;
    startupVideoLog(_intro
        ? 'lecture demandée, couleur déjà là'
        : 'lecture demandée, attente de la couleur sur la première image');
    if (_intro) {
      unawaited(_start());
    } else {
      _hold = Timer(AppDurations.startupVideoHold, () => unawaited(_start()));
    }
  }

  Future<void> _start() async {
    _hold?.cancel();
    if (!_open || _playing) return;
    _playing = true;
    startupVideoLog(_intro ? 'lecture : intro directe' : 'lecture : boucle');
    if (_intro) {
      // La boucle levée d'abord : son point B est le début de l'intro, et
      // y sauter sans la lever renvoyait la lecture au début, sans fin.
      await _liftLoop();
      if (!_open) return;
      await player.seek(_loop);
    }
    if (_open) await player.play();
  }

  Future<void> _liftLoop() async {
    final native = player.platform;
    if (native is mpv.NativePlayer) {
      await native.setProperty('ab-loop-a', 'no');
      await native.setProperty('ab-loop-b', 'no');
    }
  }

  /// Lève la boucle : l'intro part tout de suite si la lecture attend
  /// encore sur la première image, sinon à la fin du tour en cours.
  void startIntro([String reason = '']) {
    if (_intro || !_open) return;
    _intro = true;
    startupVideoLog('intro demandée ($reason), position '
        '${player.state.position.inMilliseconds} ms');
    if (_wantsPlay && !_playing) {
      unawaited(_start());
    } else {
      unawaited(_liftLoop());
    }
  }

  /// Avancement de l'intro, de 0 à 1 (0 pendant la boucle). mpv s'arrête
  /// au début de la dernière image : elle compte comme la fin.
  double get progress {
    if (player.state.completed) return 1;
    final into = player.state.position - _loop;
    if (into.isNegative) return 0;
    return (into.inMicroseconds / (duration - _frame).inMicroseconds)
        .clamp(0.0, 1.0);
  }

  // Une image à 60 images/s, arrondie au-dessus.
  static const _frame = Duration(milliseconds: 17);

  /// Passe à la dernière image (l'intro passée d'une touche), même depuis
  /// la première image ou la boucle : la boucle levée, puis un seul saut,
  /// attendu, vers la fin (deux sauts lancés ensemble, vers l'intro puis
  /// vers la fin, laissaient parfois la vidéo sur la boucle).
  Future<void> skipToEnd() async {
    if (!_open) return;
    startupVideoLog('intro passée');
    _hold?.cancel();
    _intro = true;
    _wantsPlay = true;
    _playing = true;
    await _liftLoop();
    if (!_open) return;
    await player.seek(_loop + duration - _frame);
    if (_open) await player.play();
  }

  bool _released = false;

  /// Libère le lecteur, une seule fois, quand plus rien ne l'affiche :
  /// sous Linux, détruire la texture d'une vidéo encore à l'écran fait
  /// tomber Kinos. On attend une image (le calque de l'ouverture retiré),
  /// puis [AppDurations.startupVideoRelease].
  void release() {
    if (_released) return;
    _released = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(Future<void>.delayed(
          AppDurations.startupVideoRelease, () => dispose()));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> dispose() {
    _hold?.cancel();
    return disposeBackgroundPlayer(player);
  }

  /// Côté du signe (cf. [StartupMark]) qui recouvre exactement le mot de
  /// la dernière image, la vidéo couvrant [screen] : la passation au mot
  /// dessiné par Flutter (l'ouverture) ne bouge pas.
  static double markSizeFor(Size screen) {
    final width =
        math.max(screen.width, screen.height * AppBrand.startupVideoAspect);
    return width * AppBrand.startupVideoWordWidth * 256 / introWordWidth;
  }

  /// La rotation de teinte vers [tint] (désaturée en gris tant que
  /// [amount] vaut 0 : la dominante n'est pas encore connue).
  static List<double> tintMatrix(Color? tint, double amount) {
    final hsl = tint == null ? null : HSLColor.fromColor(tint);
    final angle = hsl == null
        ? 0.0
        : (hsl.hue - AppBrand.startupVideoReferenceHue) * math.pi / 180;
    // La vidéo est rendue peu saturée : la dominante est renforcée (comme
    // les couleurs de l'intro calculée, cf. StartupAurora.colorsFor), une
    // dominante terne gardant une vidéo nettement colorée.
    final saturation = (hsl == null
            ? 0.0
            : (hsl.saturation * AppBrand.startupVideoSaturationGain).clamp(
                AppBrand.startupVideoSaturationMin,
                AppBrand.startupVideoSaturationMax)) *
        amount;
    final c = math.cos(angle), s = math.sin(angle);
    // Rotation de teinte à luminance constante (coefficients Rec. 709).
    final hue = [
      .213 + .787 * c - .213 * s, .715 - .715 * c - .715 * s,
      .072 - .072 * c + .928 * s, //
      .213 - .213 * c + .143 * s, .715 + .285 * c + .140 * s,
      .072 - .072 * c - .283 * s, //
      .213 - .213 * c - .787 * s, .715 - .715 * c + .715 * s,
      .072 + .928 * c + .072 * s,
    ];
    final t = saturation;
    final sat = [
      .213 + .787 * t, .715 - .715 * t, .072 - .072 * t, //
      .213 - .213 * t, .715 + .285 * t, .072 - .072 * t, //
      .213 - .213 * t, .715 - .715 * t, .072 + .928 * t,
    ];
    double at(List<double> m, int r, int k) => m[r * 3 + k];
    final rgb = [
      for (var r = 0; r < 3; r++)
        for (var k = 0; k < 3; k++)
          at(sat, r, 0) * at(hue, 0, k) +
              at(sat, r, 1) * at(hue, 1, k) +
              at(sat, r, 2) * at(hue, 2, k),
    ];
    return [
      rgb[0], rgb[1], rgb[2], 0, 0, //
      rgb[3], rgb[4], rgb[5], 0, 0, //
      rgb[6], rgb[7], rgb[8], 0, 0, //
      0, 0, 0, 1, 0,
    ];
  }
}

/// La vidéo de l'intro, plein cadre, teintée de la dominante ; en gris
/// neutre tant qu'elle n'est pas connue, puis la couleur en fondu (comme
/// l'aurore de l'intro calculée).
class StartupVideoView extends StatelessWidget {
  const StartupVideoView({required this.video, this.tint, super.key});

  final StartupVideo video;
  final Color? tint;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: tint == null ? 0 : 1),
        duration: AppMotion.startupTintFade,
        curve: AppMotion.easeOut,
        builder: (context, amount, child) => ColorFiltered(
          colorFilter:
              ColorFilter.matrix(StartupVideo.tintMatrix(tint, amount)),
          child: child,
        ),
        child: Video(
          controller: video.controller,
          controls: NoVideoControls,
          fit: BoxFit.cover,
          fill: AppColors.background,
        ),
      );
}
