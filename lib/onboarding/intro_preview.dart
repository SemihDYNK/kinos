import 'dart:async';

import 'package:flutter/material.dart';

import 'package:kinos/screens/shared/classic/startup_curtain.dart' as classic;
import 'package:kinos/screens/shared/startup_aurora.dart';
import 'package:kinos/screens/shared/startup_curtain.dart';
import 'package:kinos/screens/shared/startup_video.dart';
import 'package:kinos/services/startup_session.dart';
import 'package:kinos/services/startup_sounds.dart';
import 'package:kinos/theme/app_theme.dart';

bool _playing = false;

/// Rejoue l'intro de démarrage par-dessus l'app : l'assemblage puis
/// l'ouverture, comme l'écran de démarrage, sans toucher à son état. Un seul
/// aperçu à la fois ; se termine quand le calque est retiré.
Future<void> showIntroPreview(BuildContext context,
    {required StartupIntroStyle style, required bool sound, Color? tint}) {
  if (_playing) return Future.value();
  _playing = true;
  final done = Completer<void>();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned.fill(
      child: _IntroPreview(
        style: style,
        sound: sound,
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

class _IntroPreview extends StatefulWidget {
  const _IntroPreview(
      {required this.style,
      required this.sound,
      required this.tint,
      required this.onDone,
      required this.onGone});

  final StartupIntroStyle style;
  final bool sound;
  final Color? tint;
  final VoidCallback onDone;
  final VoidCallback onGone;

  @override
  State<_IntroPreview> createState() => _IntroPreviewState();
}

class _IntroPreviewState extends State<_IntroPreview> {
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
          child: _ready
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
