import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/screens/shared/classic/startup_curtain.dart' as classic;
import 'package:kinos/screens/shared/startup_aurora.dart';
import 'package:kinos/screens/shared/startup_curtain.dart';
import 'package:kinos/screens/shared/startup_video.dart';
import 'package:kinos/services/startup_session.dart';
import 'package:kinos/services/startup_sounds.dart';
import 'package:kinos/services/update_intro_sounds.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/update_intro/update_intro.dart';
import 'package:kinos/update_intro/update_intro_films.dart';

bool _playing = false;

/// Rejoue l'intro de démarrage par-dessus l'app : l'assemblage puis
/// l'ouverture, comme l'écran de démarrage, sans toucher à son état. Un seul
/// aperçu à la fois ; se termine quand le calque est retiré.
Future<void> showIntroPreview(BuildContext context,
    {required StartupIntroStyle style,
    required bool sound,
    bool brief = false,
    Color? tint}) {
  if (_playing) return Future.value();
  _playing = true;
  final done = Completer<void>();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned.fill(
      child: _IntroPreview(
        style: style,
        sound: sound,
        brief: brief,
        tint: tint,
        onDone: () {
          if (done.isCompleted) return;
          entry.remove();
          entry.dispose();
          _playing = false;
          done.complete();
        },
        // Le calque retiré avec l'app (tests, fermeture) libère la place.
        onGone: () {
          _playing = false;
          if (!done.isCompleted) done.complete();
        },
      ),
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
  return done.future;
}

class _IntroPreview extends ConsumerStatefulWidget {
  const _IntroPreview(
      {required this.style,
      required this.sound,
      required this.brief,
      required this.tint,
      required this.onDone,
      required this.onGone});

  final StartupIntroStyle style;
  final bool sound;

  /// Le style « 1.0 » en version rapide.
  final bool brief;
  final Color? tint;
  final VoidCallback onDone;
  final VoidCallback onGone;

  @override
  ConsumerState<_IntroPreview> createState() => _IntroPreviewState();
}

class _IntroPreviewState extends ConsumerState<_IntroPreview> {
  late final _films = widget.style == StartupIntroStyle.films;
  UpdateIntroSounds? _filmSounds;
  Future<UpdateIntroSounds?>? _filmCues;
  late final Future<UpdateIntroFilms> _shown;

  late final _galaxy = widget.style == StartupIntroStyle.galaxy;
  late final _classic = widget.style == StartupIntroStyle.aurora;

  /// Un lecteur neuf pour l'aperçu : celui du lancement est déjà libéré.
  StartupVideo? _video;
  late bool _ready = !_galaxy;
  StartupSounds? _sounds;
  bool _opening = false;

  /// Pris dès l'ouverture, avant même la vidéo : les touches n'atteignent
  /// pas la page de dessous.
  final _focus = FocusScopeNode(debugLabel: 'intro-preview');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
    if (_films) {
      final films = updateIntroFilmsProvider(widget.brief);
      final container = ProviderScope.containerOf(context, listen: false);
      _shown = (container..invalidate(films)).read(films.future);
      // D'autres films la prochaine fois.
      if (widget.brief) container.invalidate(nextIntroFilmsProvider);
      if (widget.sound) {
        _filmCues = UpdateIntroSounds.prepare().then((sounds) {
          if (mounted) {
            _filmSounds = sounds;
          } else {
            unawaited(sounds?.dispose());
          }
          return sounds;
        });
      }
      return;
    }
    if (!_classic) unawaited(StartupAurora.loadLiquid());
    if (_galaxy) {
      unawaited(StartupVideo.fresh().then((video) {
        if (!mounted) {
          video?.release();
          return;
        }
        video?.startIntro();
        setState(() {
          _video = video;
          _ready = true;
        });
      }));
    }
    if (widget.sound) {
      unawaited(StartupSounds.prepare().then((sounds) {
        if (!mounted) {
          sounds?.release();
          return;
        }
        _sounds = sounds;
        sounds?.start();
      }));
    }
  }

  @override
  void dispose() {
    // Libéré une fois le calque parti : sous Linux, détruire la texture
    // d'une vidéo encore à l'écran fait tomber Kinos (cf. release).
    _video?.release();
    _sounds?.release();
    _filmSounds?.release();
    _focus.dispose();
    widget.onGone();
    super.dispose();
  }

  void _open() {
    if (mounted) setState(() => _opening = true);
  }

  @override
  Widget build(BuildContext context) => FocusScope(
        node: _focus,
        // Aucun clic non plus ne traverse, même pendant l'ouverture.
        child: Listener(
          behavior: HitTestBehavior.opaque,
          child: _films
              ? UpdateIntro(
                  brief: widget.brief,
                  films: _shown,
                  tint: widget.tint,
                  cues: _filmCues,
                  onOpening: () {},
                  onDone: widget.onDone)
              : _ready
              ? _curtain()
              : const ColoredBox(color: AppColors.background),
        ),
      );

  Widget _curtain() {
    // Deux rideaux comme au démarrage : le premier assemble, le second
    // ouvre. La clé les distingue.
    final key = ValueKey(_opening);
    final onRevealed = _opening ? widget.onDone : null;
    final onLogoReady = _opening ? null : _open;
    void clap() => _sounds?.clap();
    return _classic
        ? classic.StartupCurtain(
            key: key,
            intro: true,
            tint: widget.tint,
            onClap: clap,
            onLogoReady: onLogoReady,
            onRevealed: onRevealed)
        : StartupCurtain(
            key: key,
            intro: true,
            tint: widget.tint,
            video: _video,
            onClap: clap,
            onLogoReady: onLogoReady,
            onRevealed: onRevealed);
  }
}
