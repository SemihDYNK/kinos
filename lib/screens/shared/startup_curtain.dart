import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:kinos/screens/shared/startup_aurora.dart';
import 'package:kinos/screens/shared/startup_frame_log.dart';
import 'package:kinos/screens/shared/startup_mark.dart';
import 'package:kinos/screens/shared/startup_video.dart';
import 'package:kinos/theme/app_theme.dart';

/// Début de l'attente de l'accueil, partagé par l'écran de démarrage et le
/// rideau qui lui succède : le trait d'attente continue sans à-coup de l'un
/// à l'autre.
DateTime? _waitingSince;

/// The assembled signature remains in place until the destination paints.
class StartupCurtain extends StatefulWidget {
  const StartupCurtain(
      {this.onRevealed,
      this.onLogoReady,
      this.onOpening,
      this.ready = true,
      this.intro = false,
      this.word = true,
      this.tint,
      this.onClap,
      this.video,
      super.key});

  /// L'intro vidéo à l'essai, prête (cf. [StartupVideo]) : elle remplace
  /// l'intro calculée (galerie, K et mot), pilote son horloge (le clap
  /// sonne à l'image), reste sur le mot posé pendant l'attente, puis passe
  /// sous l'ouverture.
  final StartupVideo? video;

  /// Le clap de l'intro (pour son son), au moment où l'animation le
  /// franchit.
  final VoidCallback? onClap;

  /// Intro avec « KINOS » après le clap (premier lancement de la session) ;
  /// sans lui, elle s'arrête au K assemblé et l'ouverture part du K centré.
  final bool word;

  /// Dominante du premier film du bandeau (intro longue) : le fond passe
  /// du noir à un dégradé de cette couleur au clap. `null` tant qu'elle
  /// n'est pas prête : un repli neutre, puis la vraie couleur en fondu.
  final Color? tint;

  /// Avance maximale de l'animation par image affichée (cf.
  /// [AppDurations.startupFrameCap]) ; `null` dans les tests, où le temps
  /// avance par grands sauts.
  @visibleForTesting
  static Duration? frameCap = AppDurations.startupFrameCap;

  /// Attente maximale du calme avant l'ouverture (cf.
  /// [AppDurations.startupSettleMax]) ; zéro dans les tests.
  @visibleForTesting
  static Duration settleMax = AppDurations.startupSettleMax;

  /// Version longue de l'assemblage (premier lancement de la session). À
  /// l'ouverture, le rideau part du mot posé et plonge dans le creux du K
  /// à sa place dans le mot.
  final bool intro;

  final VoidCallback? onRevealed;
  final VoidCallback? onLogoReady;

  /// Le rideau commence à s'ouvrir (l'accueil a peint sa première image).
  final VoidCallback? onOpening;
  final bool ready;

  @override
  State<StartupCurtain> createState() => _StartupCurtainState();
}

class _StartupCurtainState extends State<StartupCurtain>
    with TickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.onRevealed != null
        ? (widget.intro
            ? AppDurations.startupIntroReveal
            : AppDurations.startupReveal)
        : widget.intro
            ? (widget.word
                ? AppDurations.startupIntro
                : AppDurations.startupIntroShort)
            : AppDurations.startupLogo,
  );

  bool _started = false;
  bool _assembled = false;
  Timer? _readinessTimeout;

  /// Horloge de l'animation : elle n'avance que d'au plus
  /// [StartupCurtain.frameCap] par image affichée. L'accueil bloque le
  /// rendu une centaine de millisecondes en se construisant ; une horloge
  /// libre aurait continué pendant ce gel, et l'ouverture aurait sauté son
  /// début (le faisceau surgissait d'un coup). Elle ralentit un instant au
  /// lieu de sauter.
  Ticker? _clock;
  Completer<bool>? _run;

  Future<bool> _play() {
    final run = _run = Completer<bool>();
    final duration = _controller.duration!.inMicroseconds;
    // La vidéo donne le temps : le clap sonne à son image.
    final video = _exiting ? null : widget.video;
    video?.play();
    // À l'ouverture, la lame de la vidéo donne le temps.
    final blade = _exiting && widget.intro ? widget.video : null;
    blade?.openBlade();
    Duration? last;
    _clock?.dispose();
    _clock = createTicker((elapsed) {
      var step = last == null ? Duration.zero : elapsed - last!;
      last = elapsed;
      final cap = StartupCurtain.frameCap;
      if (cap != null && step > cap) step = cap;
      final previous = _controller.value;
      // Une vidéo bloquée ne retient pas l'intro au-delà de sa durée.
      final stalled = video != null &&
          elapsed.inMicroseconds >
              duration +
                  (AppDurations.startupVideoGrace +
                          AppDurations.startupVideoHold +
                          AppDurations.startupVideoTintWait +
                          AppDurations.startupVideoLoop)
                      .inMicroseconds;
      // La lame attend au plus un tour de la boucle de fin.
      final bladeStalled = blade != null &&
          elapsed >
              StartupVideo.bladeDuration +
                  AppDurations.startupVideoTail +
                  AppDurations.startupVideoGrace;
      final next = video != null
          ? (stalled ? 1.0 : math.max(previous, video.progress))
          : blade != null
              ? (bladeStalled ? 1.0 : math.max(previous, blade.bladeProgress))
              : previous + step.inMicroseconds / duration;
      if (blade != null && next >= 1) {
        startupVideoLog('lame passée après ${elapsed.inMilliseconds} ms'
            '${bladeStalled ? ' (vidéo bloquée)' : ''}');
      }
      if (video != null && next >= 1) {
        startupVideoLog('intro finie après ${elapsed.inMilliseconds} ms '
            '(${stalled ? 'vidéo bloquée' : 'vidéo à sa fin'}, position '
            '${video.player.state.position.inMilliseconds} ms)');
      }
      _soundAt(previous, next, duration);
      _markPhase(next);
      // L'accueil se construit avant la fin de l'intro, pendant que mpv la
      // joue encore (fluide même quand Flutter est occupé) : à la fin, il
      // ne fait plus sauter d'images au zoom de l'attente.
      if (video != null &&
          !_handedEarly &&
          next < 1 &&
          next >= _handoff(duration)) {
        _handedEarly = true;
        startupVideoLog('accueil lancé avant la fin de l\'intro');
        widget.onLogoReady?.call();
      }
      if (next >= 1) {
        _finish(true);
      } else {
        _controller.value = next;
      }
    })
      ..start();
    return run.future;
  }

  bool _handedEarly = false;

  /// Avancement de l'intro vidéo où l'accueil part :
  /// [AppDurations.startupVideoHandoffLead] avant la fin, jamais avant le
  /// clap (il sonne depuis ce rideau-ci).
  double _handoff(int duration) {
    final clap = widget.word
        ? AppMotion.startupIntroAssemblyEnd * AppMotion.startupIntroClap
        : AppMotion.startupIntroClap;
    return math.max(clap + AppMotion.startupVideoHandoffAfterClap,
        1 - AppDurations.startupVideoHandoffLead.inMicroseconds / duration);
  }

  /// Le son du clap (l'ouverture est silencieuse), au moment où
  /// l'animation le franchit, avec
  /// [AppDurations.startupSoundLead] d'avance pour la latence audio. Passée
  /// avant le clap, l'intro n'en joue pas.
  void _soundAt(double previous, double next, int duration) {
    if (!widget.intro) return;
    if (_exiting) return;
    final onClap = widget.onClap;
    if (onClap == null) return;
    final clap = (widget.word
            ? AppMotion.startupIntroAssemblyEnd * AppMotion.startupIntroClap
            : AppMotion.startupIntroClap) -
        AppDurations.startupSoundLead.inMicroseconds / duration;
    if (previous < clap && next >= clap) onClap();
  }

  /// Phase de l'intro pour le relevé des images lentes.
  void _markPhase(double value) {
    if (_exiting) {
      StartupFrameLog.phase(value < AppMotion.startupIntroBeamOpen.begin
          ? StartupPhase.beam
          : StartupPhase.reveal);
      return;
    }
    final clap = widget.word
        ? AppMotion.startupIntroAssemblyEnd * AppMotion.startupIntroClap
        : AppMotion.startupIntroClap;
    StartupFrameLog.phase(widget.intro && value >= clap
        ? StartupPhase.aurora
        : StartupPhase.assembly);
  }

  void _finish(bool completed) {
    _clock?.stop();
    if (completed) _controller.value = 1;
    final run = _run;
    _run = null;
    if (run != null && !run.isCompleted) run.complete(completed);
  }

  bool get _exiting => widget.onRevealed != null;

  // Launch motion is not pointer feedback: keyboard input must not suppress it.
  bool get _motionEnabled =>
      !MediaQuery.disableAnimationsOf(context) &&
      !MediaQuery.accessibleNavigationOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startWhenReady();
  }

  @override
  void didUpdateWidget(StartupCurtain oldWidget) {
    super.didUpdateWidget(oldWidget);
    _startWhenReady();
  }

  void _startWhenReady({bool timedOut = false}) {
    if (_started) return;
    if (_exiting && !widget.ready && !timedOut) {
      _waitingSince ??= DateTime.now();
      // Keep navigation accessible even if the destination fails to mount.
      _readinessTimeout ??= Timer(AppDurations.startupLoadTimeout,
          () => _startWhenReady(timedOut: true));
      return;
    }
    _readinessTimeout?.cancel();
    _started = true;
    // Start the clock only after the destination has actually painted, and
    // has settled.
    WidgetsBinding.instance.addPostFrameCallback((_) => _settleThen(_begin));
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// L'accueil qui vient d'apparaître occupe le fil principal (fin de
  /// construction, données, images) : une ouverture lancée tout de suite
  /// sautait des images. Le rideau attend que les images sortent à temps
  /// ([AppDurations.startupSettleFrame], plusieurs d'affilée), au plus
  /// [StartupCurtain.settleMax], en gardant le mot posé.
  Ticker? _settle;

  /// L'accueil se peint trop lentement pour animer l'ouverture par-dessus
  /// (cf. [_settleThen]).
  bool _struggling = false;

  void _settleThen(VoidCallback start) {
    final max = StartupCurtain.settleMax;
    if (!mounted) return;
    if (!_exiting || !_motionEnabled || max == Duration.zero) {
      start();
      return;
    }
    Duration? last;
    var calm = 0;
    var frames = 0;
    _settle?.dispose();
    _settle = createTicker((elapsed) {
      if (last != null) {
        calm =
            elapsed - last! <= AppDurations.startupSettleFrame ? calm + 1 : 0;
      }
      last = elapsed;
      frames++;
      if (calm >= AppMotion.startupSettleFrames || elapsed >= max) {
        _settle?.stop();
        // Jamais calme, et des images en moyenne trop espacées : la carte
        // graphique ne suit pas l'accueil. Chaque image de l'ouverture le
        // repeindrait en entier : elle saute au lieu de ramer.
        _struggling = calm < AppMotion.startupSettleFrames &&
            elapsed > Duration.zero &&
            elapsed ~/ frames > AppDurations.startupStrugglingFrame;
        start();
      }
    })
      ..start();
  }

  Future<void> _begin() async {
    if (!mounted) return;
    if (widget.video != null) {
      startupVideoLog(_exiting ? 'ouverture du faisceau' : 'début de l\'intro');
    }
    if (_exiting) {
      setState(() {});
      widget.onOpening?.call();
    }
    if (!_motionEnabled || (_exiting && _struggling)) {
      if (_struggling) {
        startupFrameLogger
            .warning('Démarrage : rendu trop lent, ouverture sans animation.');
      }
      _controller.value = 1;
    } else {
      if (!await _play()) return;
    }
    if (!mounted) return;
    if (_exiting) {
      _waitingSince = null;
      widget.onRevealed!.call();
    } else {
      // Le signe est assemblé : ce qui suit est de l'attente.
      _waitingSince ??= DateTime.now();
      StartupFrameLog.phase(StartupPhase.waiting);
      setState(() => _assembled = true);
      widget.onLogoReady?.call();
    }
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Une touche ou un clic pendant l'assemblage l'amènent à son terme : le
  /// K assemblé, comme s'il venait de finir.
  bool _skip() {
    if (_exiting || _clock?.isActive != true) return false;
    final video = widget.video;
    if (video != null) unawaited(video.skipToEnd());
    // Termine l'animation sans l'annuler : la suite (onLogoReady) se joue.
    _finish(true);
    return true;
  }

  @override
  void dispose() {
    _readinessTimeout?.cancel();
    _finish(false);
    _clock?.dispose();
    _settle?.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Le signe et, dessous sans le déplacer, le trait d'attente.
  Widget _markWithWait(Widget mark, {required bool waiting}) => Stack(
        alignment: Alignment.center,
        children: [
          mark,
          Transform.translate(
            offset: const Offset(
                0, AppBrand.startupMarkSize / 2 + AppBrand.startupWaitGap),
            child: _StartupWaitLine(active: waiting && _motionEnabled),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final motion = _motionEnabled;
    final video = widget.video;
    if (video != null && widget.intro && motion) {
      if (_exiting) {
        return _StartupVideoBeam(
            video: video,
            progress: _controller,
            tint: widget.tint,
            word: widget.word,
            waiting: !_started);
      }
      return _skippable(Stack(fit: StackFit.expand, children: [
        StartupVideoView(video: video, tint: widget.tint),
        // Le trait d'attente pendant la boucle du début (l'intro attend la
        // dominante du film), puis sur le mot posé si l'accueil tarde.
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) =>
              _VideoWaitLine(active: _assembled || _controller.value <= 0),
        ),
      ]));
    }
    final mark =
        StartupMark(progress: 1, intro: widget.intro, word: widget.word);
    if (_exiting && motion && widget.intro) {
      // Les branches du K, en projecteur, ouvrent sur l'accueil.
      return Stack(fit: StackFit.expand, children: [
        const StartupAuroraTicker(),
        AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => CustomPaint(
            painter: StartupIntroBeam(_controller.value,
                markSize: AppBrand.startupMarkSize,
                tint: widget.tint,
                word: widget.word),
          ),
        ),
        Center(
          child: Transform.translate(
            offset: const Offset(
                0, AppBrand.startupMarkSize / 2 + AppBrand.startupWaitGap),
            child: _StartupWaitLine(active: !_started),
          ),
        ),
      ]);
    }
    if (_exiting && motion) {
      return LayoutBuilder(builder: (context, constraints) {
        final notch = StartupMark.notchOffset(AppBrand.startupMarkSize,
            intro: widget.intro, word: widget.word);
        final centre = constraints.biggest.center(Offset.zero) + notch;
        return AnimatedBuilder(
          animation: _controller,
          child: _markWithWait(mark, waiting: !_started),
          builder: (context, child) {
            final opening =
                AppMotion.startupAperture.transform(_controller.value);
            final feather =
                AppBrand.startupApertureFeather * math.sin(math.pi * opening);
            final dive = AppMotion.startupExitDive.transform(_controller.value);
            return Stack(fit: StackFit.expand, children: [
              ClipPath(
                clipper: StartupApertureClipper(opening,
                    feather: feather, centre: centre),
                child: ColoredBox(
                  color: AppColors.background,
                  child: Opacity(
                    opacity: 1 -
                        AppMotion.startupMarkFade.transform(_controller.value),
                    // La caméra plonge dans le creux du K : le signe grandit
                    // autour du point d'où part l'ouverture.
                    child: Center(
                      child: Transform.scale(
                        scale: 1 + (AppMotion.startupExitZoom - 1) * dive,
                        origin: notch,
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
              IgnorePointer(
                  child: CustomPaint(
                painter: _StartupApertureEdge(opening, feather, centre),
              )),
            ]);
          },
        );
      });
    }
    return _skippable(ColoredBox(
      color: AppColors.background,
      child: Stack(fit: StackFit.expand, children: [
        if (widget.intro && motion && !_exiting)
          _ClapBloom(
              progress: _controller, tint: widget.tint, word: widget.word),
        Center(
          child: _exiting || !motion
              ? _markWithWait(mark, waiting: _exiting ? !_started : _assembled)
              : AnimatedBuilder(
                  animation: _controller,
                  builder: (_, __) => _markWithWait(
                      StartupMark(
                          progress: _controller.value,
                          intro: widget.intro,
                          word: widget.word),
                      waiting: _assembled),
                ),
        ),
      ]),
    ));
  }

  /// Une touche ou un clic passent l'assemblage.
  Widget _skippable(Widget child) => Focus(
        autofocus: !_exiting,
        includeSemantics: false,
        onKeyEvent: (_, event) => event is KeyDownEvent && _skip()
            ? KeyEventResult.handled
            : KeyEventResult.ignored,
        // La touche et le clic pour passer restent hors de l'arbre
        // d'accessibilité : leurs nœuds plein écran y absorberaient le
        // libellé du K.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: _skip,
          child: child,
        ),
      );
}

/// Le trait d'attente sous le mot de la vidéo, à sa taille dans l'image.
class _VideoWaitLine extends StatelessWidget {
  const _VideoWaitLine({required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) => Center(
          child: Transform.translate(
            offset: Offset(
                0,
                StartupVideo.markSizeFor(constraints.biggest) / 2 +
                    AppBrand.startupWaitGap),
            child: _StartupWaitLine(active: active),
          ),
        ),
      );
}

/// L'ouverture sur l'intro vidéo : la lame de verre de la vidéo (rendue
/// dans Blender, réfraction et arêtes comprises) traverse l'écran ; derrière
/// son arête arrière, l'accueil, sous une traînée de lumière dans la teinte
/// du film qui s'éteint. La vidéo est découpée le long de cette arête,
/// d'après sa trace image par image ([StartupVideo.bladeEdges]).
class _StartupVideoBeam extends StatelessWidget {
  const _StartupVideoBeam(
      {required this.video,
      required this.progress,
      required this.tint,
      required this.word,
      required this.waiting});
  final StartupVideo video;
  final Animation<double> progress;
  final Color? tint;
  final bool word;
  final bool waiting;

  @override
  Widget build(BuildContext context) {
    final view = Stack(fit: StackFit.expand, children: [
      StartupVideoView(video: video, tint: tint),
      // Le rideau arrive avant la fin de l'intro : le trait attend que la
      // vidéo s'arrête sur sa dernière image.
      ValueListenableBuilder<bool>(
        valueListenable: video.atEnd,
        builder: (context, atEnd, _) =>
            _VideoWaitLine(active: waiting && atEnd),
      ),
    ]);
    return LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: progress,
        child: view,
        builder: (context, child) {
          final edge = _BladeEdge.of(video, constraints.biggest);
          if (edge == null) return child!;
          return Stack(fit: StackFit.expand, children: [
            ClipPath(clipper: _AheadOfBlade(edge), child: child),
            CustomPaint(
              painter: _BladeTrail(edge,
                  tint: tint,
                  glow: 1 -
                      AppMotion.startupVideoBladeTrailOut
                          .transform(progress.value)),
            ),
          ]);
        },
      ),
    );
  }
}

/// L'arête arrière de la lame à l'écran, telle que la vidéo la montre,
/// rapportée à la vue (la vidéo la couvre, centrée, en 16:9).
@immutable
class _BladeEdge {
  const _BladeEdge(this.top, this.bottom);
  final double top, bottom;

  static _BladeEdge? of(StartupVideo video, Size size) {
    final edges = video.bladeEdges;
    if (edges == null) return null;
    final width =
        math.max(size.width, size.height * AppBrand.startupVideoAspect);
    final height = width / AppBrand.startupVideoAspect;
    final dx = (size.width - width) / 2, dy = (size.height - height) / 2;
    // La vue agrandie autour de son centre (le zoom de l'attente).
    final zoom = video.zoom;
    final centre = size.center(Offset.zero);
    // Abscisse de l'arête aux bords haut et bas de la vue.
    double xAt(double y) {
      final unzoomed = centre.dy + (y - centre.dy) / zoom;
      final x = dx + width * edges.back.xAt((unzoomed - dy) / height);
      return centre.dx + (x - centre.dx) * zoom;
    }

    return _BladeEdge(xAt(0), xAt(size.height));
  }

  double xAt(double y, double height) => top + (bottom - top) * y / height;
}

/// Ce qui est devant l'arête arrière de la lame : la vidéo.
class _AheadOfBlade extends CustomClipper<Path> {
  const _AheadOfBlade(this.edge);
  final _BladeEdge edge;

  @override
  Path getClip(Size size) {
    final far = size.width + (edge.top - edge.bottom).abs() + 1;
    return Path()
      ..moveTo(edge.top, 0)
      ..lineTo(math.max(far, edge.top), 0)
      ..lineTo(math.max(far, edge.bottom), size.height)
      ..lineTo(edge.bottom, size.height)
      ..close();
  }

  @override
  bool shouldReclip(_AheadOfBlade oldClipper) =>
      oldClipper.edge.top != edge.top || oldClipper.edge.bottom != edge.bottom;
}

/// La traînée derrière la lame, sur l'accueil : une lueur additive qui part
/// de l'arête arrière et s'éteint en s'en éloignant ([glow] de 1 à 0 en fin
/// de passage).
class _BladeTrail extends CustomPainter {
  const _BladeTrail(this.edge, {required this.tint, required this.glow});
  final _BladeEdge edge;
  final Color? tint;
  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final level = AppBrand.startupVideoBladeTrailGlow * glow;
    if (level <= 0) return;
    final light = tint == null
        ? AppColors.textPrimary
        : Color.lerp(
            AppColors.textPrimary, tint, AppBrand.startupVideoBladeTint)!;
    final behind = size.width * AppBrand.startupVideoBladeTrail;
    // Incliné comme l'arête : x décalé selon la hauteur.
    final lean = (edge.bottom - edge.top) / size.height;
    canvas.save();
    canvas.transform((Matrix4.identity()..setEntry(0, 1, lean)).storage);
    final band = Rect.fromLTWH(edge.top - behind, 0, behind, size.height);
    canvas.drawRect(
        band,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = LinearGradient(colors: [
            light.withValues(alpha: 0),
            light.withValues(alpha: level),
          ]).createShader(band));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BladeTrail oldDelegate) =>
      oldDelegate.edge.top != edge.top ||
      oldDelegate.edge.bottom != edge.bottom ||
      oldDelegate.tint != tint ||
      oldDelegate.glow != glow;
}

/// Trait d'attente sous le signe : invisible pendant
/// [AppDurations.startupWaitDelay], puis un court segment balaie lentement
/// un fil discret. Il compte depuis le début de l'attente ([_waitingSince]),
/// pas depuis sa propre création : il ne repart pas de zéro quand le rideau
/// succède à l'écran de démarrage.
class _StartupWaitLine extends StatefulWidget {
  const _StartupWaitLine({required this.active});
  final bool active;

  @override
  State<_StartupWaitLine> createState() => _StartupWaitLineState();
}

class _StartupWaitLineState extends State<_StartupWaitLine>
    with SingleTickerProviderStateMixin {
  late final _ticker = createTicker((elapsed) {
    setState(() => _elapsed = elapsed);
  });

  /// Attente déjà écoulée quand ce trait a démarré (l'écran de démarrage
  /// l'a peut-être commencée), puis le temps du ticker.
  Duration _before = Duration.zero;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(_StartupWaitLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.active && !_ticker.isActive) {
      final since = _waitingSince;
      _before =
          since == null ? Duration.zero : DateTime.now().difference(since);
      _elapsed = Duration.zero;
      _ticker.start();
    }
    if (!widget.active && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) {
      return const SizedBox(width: AppBrand.startupWaitWidth, height: 1);
    }
    final elapsed = _before + _elapsed - AppDurations.startupWaitDelay;
    final visible =
        (elapsed.inMicroseconds / AppDurations.startupWaitFade.inMicroseconds)
            .clamp(0.0, 1.0);
    final sweep = elapsed.isNegative
        ? 0.0
        : (elapsed.inMicroseconds %
                AppDurations.startupWaitSweep.inMicroseconds) /
            AppDurations.startupWaitSweep.inMicroseconds;
    return Opacity(
      opacity: visible,
      child: CustomPaint(
        size: const Size(AppBrand.startupWaitWidth, 1),
        painter: _WaitLinePainter(Curves.easeInOut.transform(sweep)),
      ),
    );
  }
}

class _WaitLinePainter extends CustomPainter {
  const _WaitLinePainter(this.sweep);
  final double sweep;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..color = AppColors.textPrimary
              .withValues(alpha: AppBrand.startupWaitTrackOpacity));
    // Le segment entre et sort du fil : il part avant le bord gauche et
    // finit après le bord droit, découpé au fil.
    const segment = AppBrand.startupWaitSegment;
    final left = -segment + (size.width + segment) * sweep;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(
        Rect.fromLTWH(left, 0, segment, size.height),
        Paint()
          ..color = AppColors.textPrimary
              .withValues(alpha: AppBrand.startupWaitOpacity));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WaitLinePainter oldDelegate) =>
      oldDelegate.sweep != sweep;
}

class StartupApertureClipper extends CustomClipper<Path> {
  const StartupApertureClipper(this.progress, {this.feather = 0, this.centre});
  final double progress;
  final double feather;

  /// Centre de l'ouverture ; par défaut, celui de l'écran.
  final Offset? centre;

  Offset centreIn(Size size) => centre ?? size.center(Offset.zero);

  /// Rayon qui découvre tout l'écran depuis [centreIn] : la distance au
  /// coin le plus éloigné.
  double fullRadius(Size size) => _farthestCorner(size, centreIn(size));

  @override
  Path getClip(Size size) {
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(
        center: centreIn(size),
        radius: fullRadius(size) * progress + feather,
      ));
  }

  @override
  bool shouldReclip(StartupApertureClipper oldClipper) =>
      oldClipper.progress != progress ||
      oldClipper.feather != feather ||
      oldClipper.centre != centre;
}

double _farthestCorner(Size size, Offset centre) => [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ].map((corner) => (corner - centre).distance).reduce(math.max);

// Feather the mask itself without sampling or blurring the live home layers.
class _StartupApertureEdge extends CustomPainter {
  const _StartupApertureEdge(this.progress, this.feather, this.centre);
  final double progress, feather;
  final Offset centre;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1 || feather <= 0) return;
    final radius = _farthestCorner(size, centre) * progress;
    final outer = radius + feather;
    final bounds = Rect.fromCircle(center: centre, radius: outer);
    canvas.drawCircle(
        centre,
        outer + AppSpacing.xxs,
        Paint()
          ..shader = RadialGradient(
            colors: [
              AppColors.background.withValues(alpha: 0),
              AppColors.background.withValues(alpha: .5),
              AppColors.background,
            ],
            stops: [math.max(0, radius - feather) / outer, radius / outer, 1],
          ).createShader(bounds));
  }

  @override
  bool shouldRepaint(_StartupApertureEdge oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.feather != feather ||
      oldDelegate.centre != centre;
}

/// Aurore qui naît au clap de l'intro longue (cf. [StartupAurora]) : ses
/// taches de couleur s'allument et grandissent, puis dérivent. Si la
/// dominante arrive tard, elle part d'un repli neutre et y passe en fondu.
class _ClapBloom extends StatelessWidget {
  const _ClapBloom(
      {required this.progress, required this.tint, required this.word});
  final Animation<double> progress;
  final Color? tint;
  final bool word;

  // Sans la dominante, l'aurore part de gris profonds (un repli éclairci
  // donnait des taches presque blanches) et glisse vers les vraies couleurs
  // dès qu'elles arrivent : le fond change toujours au clap.
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        const StartupAuroraTicker(),
        TweenAnimationBuilder<double>(
          tween: Tween(end: tint == null ? 0 : 1),
          duration: AppMotion.startupTintFade,
          curve: AppMotion.easeOut,
          builder: (context, ready, _) => CustomPaint(
            painter: _AuroraPainter(
                progress: progress,
                word: word,
                tint: tint,
                colors: StartupAurora.blend(
                    StartupAurora.neutral,
                    tint == null
                        ? StartupAurora.neutral
                        : StartupAurora.colorsFor(tint!),
                    ready),
                liquid: StartupAurora.blend(
                    StartupAurora.liquidNeutral,
                    tint == null
                        ? StartupAurora.liquidNeutral
                        : StartupAurora.liquidColorsFor(tint!),
                    ready),
                letters: StartupAurora.blend(
                    StartupAurora.letterNeutral,
                    tint == null
                        ? StartupAurora.letterNeutral
                        : StartupAurora.letterColorsFor(tint!),
                    ready)),
          ),
        ),
      ]);
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(
      {required this.progress,
      required this.colors,
      required this.liquid,
      required this.letters,
      required this.word,
      this.tint})
      : super(repaint: Listenable.merge([progress, StartupAurora.time]));
  final Animation<double> progress;
  final List<Color> colors;

  /// L'encre et le cœur de la lumière (cf. [StartupAurora.liquid]), et les
  /// couleurs des lettres chargées.
  final List<Color> liquid;
  final List<Color> letters;

  /// La dominante du film (les irisations du verre), `null` tant qu'elle
  /// n'est pas prête.
  final Color? tint;
  final bool word;

  @override
  void paint(Canvas canvas, Size size) {
    // Sans le mot, l'intro s'arrête à la fin de l'assemblage.
    final full = word ? 1.0 : AppMotion.startupIntroAssemblyEnd;
    final bloom = AppMotion.startupIntroBloom.transform(progress.value * full);
    // Le temps depuis le clap, en secondes de la scène (la version courte
    // la joue en accéléré), tiré de l'avancement de l'animation (pas de
    // l'horloge) : la galerie et le K restent synchrones. L'horloge en
    // garde l'origine pour l'ouverture qui suit.
    final story = AppDurations.startupIntro.inMicroseconds / 1e6;
    const clap = AppMotion.startupIntroAssemblyEnd * AppMotion.startupIntroClap;
    final wave = (progress.value * full - clap) * story;
    StartupAurora.clapAt = StartupAurora.time.value - wave;
    if (wave < -AppMotion.startupLightLead) return;
    StartupAurora.letters = letters;
    if (StartupAurora.liquid) {
      final centre = size.center(Offset.zero);
      const mark = AppBrand.startupMarkSize;
      StartupAurora.paintLiquid(canvas, Offset.zero & size,
          colors: liquid,
          wave: wave,
          centre: centre,
          tint: tint, paintMask: (mask) {
        mask.translate(centre.dx - mark / 2, centre.dy - mark / 2);
        StartupMark.paintIntro(mask, const Size.square(mark), progress.value,
            word: word);
      });
      return;
    }
    if (bloom <= 0) return;
    StartupAurora.paint(canvas, Offset.zero & size,
        colors: colors, intensity: bloom);
  }

  @override
  bool shouldRepaint(_AuroraPainter oldDelegate) =>
      oldDelegate.colors != colors ||
      oldDelegate.liquid != liquid ||
      oldDelegate.letters != letters ||
      oldDelegate.tint != tint ||
      oldDelegate.progress != progress;
}
