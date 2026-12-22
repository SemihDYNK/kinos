import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:intl/intl.dart' show DateFormat;

import 'package:kinos/screens/shared/startup_frame_log.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/update_intro/update_intro_films.dart';
import 'package:kinos/update_intro/update_intro_painter.dart';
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

/// L'intro de la mise à jour 1.0, posée par-dessus l'accueil déjà construit.
///
/// [curtain] est l'ouverture habituelle (la lame de Galaxie) : elle découvre
/// le noir de cette intro au lieu de l'accueil. La lame sortie, les lignes
/// commencent ; à la fin, elles ouvrent l'accueil. Un clic ou une touche passe
/// tout, à n'importe quel moment.
class UpdateIntro extends StatefulWidget {
  const UpdateIntro(
      {required this.curtain,
      required this.films,
      required this.onOpening,
      required this.onDone,
      this.onCurtainGone,
      this.tint,
      this.cues,
      super.key});

  /// Construit l'ouverture habituelle ; elle appelle `gone` une fois sortie.
  final Widget Function(BuildContext context, VoidCallback gone) curtain;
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

  @override
  void initState() {
    super.initState();
    _focusBefore = FocusManager.instance.primaryFocus;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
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
    }).timeout(AppUpdateIntro.filmsBudget, onTimeout: () {
      late = true;
      return UpdateIntroFilms.none;
    }).catchError((_) => UpdateIntroFilms.none);
    if (!mounted || _skipped) {
      if (!late && mounted) films.dispose();
      return;
    }
    _films = films;
    _scene = _build(films);
    setState(() {});
    StartupFrameLog.phase(StartupPhase.lines);
    // Juste avant zéro : la première ligne sonne comme les autres, une fois.
    _time.value = -.001;
    _ticker.start();
  }

  UpdateIntroScene _build(UpdateIntroFilms films) {
    final shown = films.films.isEmpty
        ? List<IntroFilm?>.filled(AppUpdateIntro.nearOffsets.length, null)
        : films.films;
    final timeline =
        UpdateIntroTimeline(films: shown.length, windows: films.images.length);
    final named = films.films
        .take(AppUpdateIntro.titleHeights.length)
        .where((film) => film.title.isNotEmpty);
    return UpdateIntroScene(
      films: shown,
      timeline: timeline,
      tint: widget.tint,
      titles: [
        for (final (i, film) in named.indexed)
          (
            title: _text(
                film.title,
                AppTypography.display.copyWith(
                    fontSize: i == 0
                        ? AppUpdateIntro.firstTitle
                        : AppUpdateIntro.title,
                    color: AppColors.textPrimary)),
            date: switch (_when(film, first: i == 0, library: films.library)) {
              final seen? => _text(
                  seen,
                  AppTypography.body.copyWith(
                      fontSize: i == 0
                          ? AppTypography.sectionTitleSmall.fontSize
                          : null,
                      color: AppColors.textPrimary.withValues(alpha: .8))),
              null => null,
            },
          ),
      ],
    );
  }

  static TextPainter _text(String text, TextStyle style) => TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…')
    ..layout(maxWidth: AppUpdateIntro.referenceWidth * .55);

  static String? _when(IntroFilm film,
      {required bool first, required bool library}) {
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
    return first ? '$date · votre premier film' : date;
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
      _time.value = now;
      const out = AppUpdateIntro.stillFade + AppUpdateIntro.stillHold;
      if (now >= out) _open();
      if (now >= out + AppUpdateIntro.stillFade) _finish();
      return;
    }
    // La carte graphique ne suit pas : droit à l'impact.
    if (_struggling && now < line.gathered) {
      startupFrameLogger
          .warning('Intro 1.0 : rendu trop lent, passage à l\'impact.');
      // Rien de ce qui est sauté ne sonne.
      before = now = line.gathered;
      widget.cues?.call()?.hush();
    }
    final cues = _skipped ? null : widget.cues?.call();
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
    _skipped = true;
    widget.cues?.call()?.skip();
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
                if (!_curtainGone) widget.curtain(context, _gone),
              ]),
            ),
          ),
        ),
      );
}

/// Animations réduites : « KINOS 1.0 » apparaît, reste, et laisse la place.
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
