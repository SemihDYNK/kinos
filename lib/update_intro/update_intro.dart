import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:intl/intl.dart' show DateFormat;

import 'package:kinos/screens/shared/startup_frame_log.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/update_intro/update_intro_films.dart';
import 'package:kinos/update_intro/update_intro_painter.dart';
import 'package:kinos/update_intro/update_intro_shaders.dart';
import 'package:kinos/update_intro/update_intro_timeline.dart';

/// Les moments de l'intro qui ont un son.
abstract interface class UpdateIntroCues {
  /// Une ligne nommée arrive, ou un film s'ouvre ([index] : le combientième).
  void note(int index);

  /// La montée commence ; elle doit finir dans [length].
  void rise(Duration length);

  /// Les lignes ne font plus qu'un faisceau : silence.
  void hush();

  /// L'élan de l'impact, [AppUpdateIntro.impactPickup] avant lui.
  void impact();

  /// L'intro est passée : tout se tait.
  void skip();
}

/// L'intro « 1.0 », posée par-dessus l'accueil : longue, une fois, après
/// Galaxie ; courte ([brief]), à chaque démarrage pour qui l'a choisie, pendant
/// que l'accueil se prépare.
///
/// [curtain] est l'ouverture habituelle (la lame de Galaxie) : elle découvre
/// le noir de cette intro au lieu de l'accueil. La lame sortie, les lignes
/// commencent ; à la fin, elles ouvrent l'accueil. Un clic ou une touche passe
/// tout, à n'importe quel moment.
class UpdateIntro extends StatefulWidget {
  const UpdateIntro(
      {this.curtain,
      this.brief = false,
      this.ready = true,
      required this.films,
      required this.onOpening,
      required this.onDone,
      this.onCurtainGone,
      this.tint,
      this.cues,
      super.key});

  /// Construit l'ouverture habituelle ; elle appelle `gone` une fois sortie.
  /// Null : l'intro part seule, tout de suite.
  final Widget Function(BuildContext context, VoidCallback gone)? curtain;

  /// La version courte, celle du style « 1.0 ».
  final bool brief;

  /// L'accueil peut se découvrir. Sinon, l'intro reste sur le mot.
  final bool ready;
  final Future<UpdateIntroFilms> films;
  final Color? tint;

  /// Prêts ou non : lus au moment de chaque son.
  final UpdateIntroCues? Function()? cues;

  /// L'accueil commence à se découvrir.
  final VoidCallback onOpening;

  /// Plus rien à montrer : le calque peut partir.
  final VoidCallback onDone;

  /// L'ouverture habituelle n'est plus à l'écran.
  final VoidCallback? onCurtainGone;

  /// Avance maximale par image ; null dans les tests, où le temps saute.
  @visibleForTesting
  static Duration? frameCap = AppUpdateIntro.frameCap;

  @override
  State<UpdateIntro> createState() => _UpdateIntroState();
}

class _UpdateIntroState extends State<UpdateIntro>
    with TickerProviderStateMixin {
  /// Secondes depuis la sortie de la lame ; négatif avant.
  final _time = ValueNotifier<double>(-1);
  late final _fade =
      AnimationController(vsync: this, duration: AppUpdateIntro.skipFade);
  late final _ticker = createTicker(_tick);
  final _focus = FocusScopeNode(debugLabel: 'update-intro');
  FocusNode? _focusBefore;

  UpdateIntroFilms _films = UpdateIntroFilms.none;
  UpdateIntroScene? _scene;
  bool _curtainGone = false, _still = false;
  bool _opened = false, _skipped = false, _done = false;

  /// Passée avant que l'accueil ne soit prêt : elle s'ouvrira dès qu'il l'est.
  bool _hurried = false;

  /// Un accueil qui ne vient jamais n'enferme personne derrière le mot.
  bool get _ready =>
      widget.ready ||
      (_scene?.waited.value ?? 0) > AppDurations.startupLoadTimeout.inSeconds;

  @override
  void initState() {
    super.initState();
    unawaited(UpdateIntroShaders.load());
    _focusBefore = FocusManager.instance.primaryFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      if (widget.curtain == null) _gone();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
  }

  @override
  void didUpdateWidget(UpdateIntro oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.ready && !oldWidget.ready) {
      // Hors de la construction en cours : l'accueil change d'état.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // L'accueil vient d'arriver dessous et a pu prendre le clavier.
        if (!_focus.hasFocus && !_done) {
          _focusBefore = FocusManager.instance.primaryFocus;
          _focus.requestFocus();
        }
        if (_hurried) _skip();
      });
    }
    final scene = _scene;
    if (widget.tint == oldWidget.tint || scene == null) return;
    // Jamais un changement de couleur une fois le mot allumé.
    if (_time.value < scene.timeline.impact) scene.colorFrom(widget.tint);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _fade.dispose();
    _time.dispose();
    _focus.dispose();
    _scene?.dispose();
    _films.dispose();
    super.dispose();
  }

  void _gone() {
    if (_curtainGone || !mounted) return;
    setState(() => _curtainGone = true);
    widget.onCurtainGone?.call();
    if (!_skipped) unawaited(_begin());
  }

  Future<void> _begin() async {
    // Le journal est lu depuis longtemps, d'ordinaire ; sinon, sans lui.
    var late = false;
    final films = await widget.films.then((films) {
      if (late || !mounted) films.dispose();
      return films;
    }).timeout(
        widget.brief
            ? AppUpdateIntro.briefFilmsBudget
            : AppUpdateIntro.filmsBudget, onTimeout: () {
      late = true;
      return UpdateIntroFilms.none;
    }).catchError((_) => UpdateIntroFilms.none);
    if (!mounted || _skipped) {
      if (!late && mounted) films.dispose();
      return;
    }
    _films = films;
    final scene = _build(films);
    if (!_still) await _warm(scene);
    if (!mounted || _skipped) return scene.dispose();
    _scene = scene;
    setState(() {});
    StartupFrameLog.phase(StartupPhase.lines);
    // Juste avant zéro : la première ligne sonne comme les autres, une fois.
    _time.value = -.001;
    _ticker.start();
  }

  /// Dessine une fois, hors de l'écran, ce qui coûte à la première image : les
  /// shaders de la lumière et des lettres, et l'envoi des films à la carte.
  Future<void> _warm(UpdateIntroScene scene) async {
    final line = scene.timeline;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const size = Size(480, 270);
    for (final at in [
      for (final window in line.windows) window.start + window.length / 2,
      line.gather + .8,
      line.impact + .5,
    ]) {
      final time = ValueNotifier(at);
      UpdateIntroPainter(scene: scene, images: _films.images, time: time)
          .paint(canvas, size);
      time.dispose();
    }
    final picture = recorder.endRecording();
    try {
      final image = await picture
          .toImage(size.width.toInt(), size.height.toInt())
          .timeout(AppUpdateIntro.warmBudget);
      image.dispose();
    } catch (_) {
      // Tant pis : la première image coûtera un peu plus.
    } finally {
      picture.dispose();
    }
  }

  UpdateIntroScene _build(UpdateIntroFilms films) {
    final shown = widget.brief
        ? fullCrowd(films.films)
        : films.films.isEmpty
            ? List<IntroFilm?>.filled(AppUpdateIntro.nearOffsets.length, null)
            : films.films;
    final timeline = UpdateIntroTimeline(
        films: shown.length,
        windows: [for (final image in films.images) image.line],
        brief: widget.brief);
    return UpdateIntroScene(
      films: shown,
      timeline: timeline,
      tint: widget.tint,
      titles: [
        for (final (i, film) in films.films.take(films.named).indexed)
          _caption(film,
              first: i == 0,
              brief: widget.brief,
              latest: films.latest,
              library: films.library,
              lines: i == 0 ? 2 : 1,
              size: i == 0 ? AppUpdateIntro.firstTitle : AppUpdateIntro.title,
              width: AppUpdateIntro.referenceWidth * .5),
      ],
      filmTitles: [
        for (final (i, image) in films.images.indexed)
          _caption(films.films[image.line],
              library: films.library,
              size: AppUpdateIntro.filmTitle,
              lines: 2,
              width: timeline.windows[i].width - AppUpdateIntro.filmTitleInset),
      ],
    );
  }

  static IntroText _caption(IntroFilm film,
          {bool first = false,
          bool brief = false,
          bool latest = true,
          required bool library,
          required double size,
          required double width,
          int lines = 1}) =>
      (
        title: _text(
            film.title,
            AppTypography.display
                .copyWith(fontSize: size, color: AppColors.textPrimary),
            width: width,
            lines: lines),
        date: switch (_when(film,
            first: first && (latest || !brief),
            brief: brief,
            library: library)) {
          final seen? => _text(
              seen,
              AppTypography.body.copyWith(
                  fontSize:
                      first ? AppTypography.sectionTitleSmall.fontSize : null,
                  color: AppColors.textPrimary.withValues(alpha: .8)),
              width: width),
          null => null,
        },
      );

  static TextPainter _text(String text, TextStyle style,
          {required double width, int lines = 1}) =>
      TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: TextDirection.ltr,
          maxLines: lines,
          ellipsis: '…')
        ..layout(maxWidth: width);

  static String? _when(IntroFilm film,
      {required bool first, required bool brief, required bool library}) {
    if (library) return 'Dans votre bibliothèque';
    final at = film.at;
    if (at == null) return null;
    final date = DateFormat(
            switch (film.precision) {
              DatePrecision.day => 'd MMMM y',
              DatePrecision.month => 'MMMM y',
              _ => 'y',
            },
            'fr')
        .format(at);
    if (!first) return date;
    return brief
        ? '$date · votre dernière découverte'
        : '$date · votre premier film';
  }

  Duration? _last;

  void _tick(Duration elapsed) {
    final scene = _scene!;
    var step = elapsed - (_last ?? elapsed);
    _last = elapsed;
    _watchPace(step);
    final cap = UpdateIntro.frameCap;
    if (cap != null && !_struggling && step > cap) step = cap;
    var before = _time.value;
    var now = before + step.inMicroseconds / Duration.microsecondsPerSecond;
    final line = scene.timeline;
    if (_still) {
      const out = AppUpdateIntro.stillFade + AppUpdateIntro.stillHold;
      if (!_ready && now > out) now = out - .001;
      _time.value = now;
      if (now >= out) _open();
      if (now >= out + AppUpdateIntro.stillFade) _finish();
      return;
    }
    // La carte graphique ne suit pas : droit à l'impact.
    if (_struggling && now < line.gathered) {
      startupFrameLogger
          .warning('Intro 1.0 : rendu trop lent, passage à l\'impact.');
      // Rien de ce qui est sauté ne sonne.
      scene.plain = true;
      before = now = line.gathered;
      widget.cues?.call()?.hush();
    }
    // Passée avant l'heure : le mot attend l'accueil.
    if (_hurried && now < line.impact) before = now = line.impact;
    if (!_ready && now >= line.opening) {
      scene.waited.value += now - before;
      now = math.max(before, line.opening - .001);
    }
    final cues = _skipped || _hurried ? null : widget.cues?.call();
    bool crossed(double at) => before < at && now >= at;
    if (cues != null) {
      for (final (i, at) in line.notes.indexed) {
        if (crossed(at)) cues.note(i);
      }
      final lead = AppDurations.startupSoundLead.inMicroseconds /
          Duration.microsecondsPerSecond;
      if (crossed(_riseAt(line))) {
        cues.rise(
            Duration(microseconds: ((line.gathered - now) * 1e6).round()));
      }
      if (crossed(line.gathered)) cues.hush();
      if (crossed(line.impact - AppUpdateIntro.impactPickup - lead)) {
        cues.impact();
      }
    }
    _time.value = now;
    if (now >= line.opening) _open();
    if (now >= line.end) _finish();
  }

  /// La montée : les dernières secondes avant le faisceau.
  static double _riseAt(UpdateIntroTimeline line) =>
      line.gathered - 9 > 1 ? line.gathered - 9 : 1;

  bool _struggling = false;
  Duration _paced = Duration.zero;
  int _frames = 0, _slow = 0;

  /// Un accroc isolé ne compte pas : il faut que la plupart des images
  /// d'une fenêtre soient lentes.
  void _watchPace(Duration step) {
    if (UpdateIntro.frameCap == null || step == Duration.zero) return;
    _paced += step;
    _frames++;
    if (step > AppUpdateIntro.strugglingFrame) _slow++;
    if (_paced < AppUpdateIntro.strugglingTime || _frames < 4) return;
    if (_slow * 2 > _frames) _struggling = true;
    _paced = Duration.zero;
    _frames = _slow = 0;
  }

  void _open() {
    if (_opened) return;
    _opened = true;
    StartupFrameLog.phase(StartupPhase.reveal);
    widget.onOpening();
  }

  void _finish() {
    if (_done) return;
    _done = true;
    _ticker.stop();
    // Le clavier revient là où il était, sur l'accueil.
    final before = _focusBefore;
    if (before != null && before.context != null && before.canRequestFocus) {
      before.requestFocus();
    }
    widget.onDone();
  }

  /// Passe tout, en un fondu. Pendant l'ouverture, elle finit d'elle-même.
  void _skip() {
    if (_skipped || _done || _opened) return;
    // Au lancement, la touche qui a ouvert Kinos arrive encore : elle ne passe
    // pas une intro que personne n'a vue.
    if (widget.brief && _time.value < AppUpdateIntro.briefSkipAfter) return;
    if (!_hurried) widget.cues?.call()?.skip();
    if (!_ready) {
      _hurried = true;
      return;
    }
    _skipped = true;
    _open();
    _fade.forward().whenComplete(() {
      if (mounted) _finish();
    });
  }

  @override
  Widget build(BuildContext context) => FocusScope(
        node: _focus,
        child: Focus(
          autofocus: true,
          includeSemantics: false,
          onKeyEvent: (_, event) {
            if (event is KeyDownEvent) _skip();
            return KeyEventResult.handled;
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: _skip,
            child: FadeTransition(
              opacity: ReverseAnimation(_fade),
              child: Stack(fit: StackFit.expand, children: [
                if (_scene case final scene?)
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: _still
                          ? _StillPainter(scene, _time,
                              MediaQuery.devicePixelRatioOf(context))
                          : UpdateIntroPainter(
                              scene: scene,
                              images: _films.images,
                              time: _time,
                              pixelRatio:
                                  MediaQuery.devicePixelRatioOf(context)),
                    ),
                  )
                else
                  const ColoredBox(color: AppColors.scrim),
                if (widget.curtain case final curtain? when !_curtainGone)
                  curtain(context, _gone),
              ]),
            ),
          ),
        ),
      );
}

/// Animations réduites : « KINOS » apparaît, reste, et laisse la place.
class _StillPainter extends CustomPainter {
  _StillPainter(this.scene, this.time, this.pixelRatio) : super(repaint: time);
  final UpdateIntroScene scene;
  final ValueNotifier<double> time;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    const fade = AppUpdateIntro.stillFade;
    final t = time.value;
    final shown = unit(t, 0, fade);
    final left = 1 -
        unit(t, fade + AppUpdateIntro.stillHold,
            fade * 2 + AppUpdateIntro.stillHold);
    final scale = size.height / AppUpdateIntro.height;
    final width = size.width / scale;
    scene.resolution = scale * pixelRatio;
    final height = [
      AppUpdateIntro.wordHeight,
      (width - AppUpdateIntro.wordMargin * 2) * 256 / UpdateWord.width
    ].reduce((a, b) => a < b ? a : b);
    canvas.drawRect(Offset.zero & size,
        Paint()..color = AppColors.scrim.withValues(alpha: left));
    if (height <= 0 || shown * left <= 0) return;
    canvas.saveLayer(Offset.zero & size,
        Paint()..color = AppColors.scrim.withValues(alpha: shown * left));
    canvas.scale(scale);
    UpdateIntroPainter.paintWord(
        canvas,
        scene,
        Offset((width - UpdateWord.width * height / 256) / 2,
            AppUpdateIntro.height / 2),
        height,
        lit: 1);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StillPainter old) =>
      old.scene != scene || old.pixelRatio != pixelRatio;
}
