import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart' as mpv;

import 'package:kinos/services/background_players.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/update_intro/update_intro.dart';

/// Sons de l'intro de la 1.0, choisis avec l'utilisateur : un crotale par
/// film nommé ou ouvert, un orchestre qui s'accorde pendant que les lignes
/// se rejoignent, puis « la signature » : deux coups de timbale, un chœur et
/// le crotale. Comme ceux de [StartupSounds], chacun part au moment où
/// l'animation le franchit.
///
/// Sons sous licence CC0 (freesound.org), coupés, accordés et mis au niveau :
/// « Crótalo (F) 1 » par compoargentino (714282) ; « Orchestra Tuning » par
/// lazymonk (648531) ; « Timpani - E3 » par sgossner (373935) ; « Choir of
/// Voices - Single Chord » par bone666138 (274121).
class UpdateIntroSounds implements UpdateIntroCues {
  UpdateIntroSounds._(this._notes, this._rise, this._impact);

  final List<_Voice> _notes;
  final _Voice _rise;
  final _Voice _impact;

  /// Prépare les sons ; `null` si la lecture audio est indisponible (l'intro
  /// se joue alors sans eux).
  static Future<UpdateIntroSounds?> prepare() async {
    if (kIsWeb) return null;
    final loaded = <_Voice>[];
    try {
      mpv.MediaKit.ensureInitialized();
      Future<_Voice> load(String name) async {
        final player = openBackgroundPlayer(const mpv.PlayerConfiguration(
            vo: 'null', title: 'Kinos', logLevel: mpv.MPVLogLevel.error));
        final voice = _Voice(player);
        loaded.add(voice);
        await player.open(mpv.Media('asset:///assets/sounds/$name.ogg'),
            play: false);
        return voice;
      }

      // Ensemble : la première ligne les attend.
      final voices = await Future.wait([
        for (var i = 1; i <= _pitches; i++) load('intro_1_0_note_$i'),
        load('intro_1_0_rise'),
        load('intro_1_0_impact'),
      ]);
      return UpdateIntroSounds._(
          voices.sublist(0, _pitches), voices[_pitches], voices.last);
    } catch (_) {
      for (final voice in loaded) {
        unawaited(voice.dispose());
      }
      return null;
    }
  }

  static const _pitches = 6;

  /// La hauteur de chaque note, de la plus grave (0) à l'octave (5).
  static const _melody = [0, 3, 2, 5, 1, 4, 2, 3, 0, 5, 1, 3];

  @visibleForTesting
  static int pitchOf(int index) => _melody[index % _melody.length];

  // Volumes mpv (0–100), au niveau des sons de Galaxie : nettement sous la
  // lecture vidéo.
  static const _firstVolume = 37.0;
  static const _namedVolume = 33.0;
  static const _filmVolume = 28.0;
  static const _riseVolume = 31.5;
  static const _impactVolume = 35.5;

  /// La montée du fichier, avant son sommet.
  static const _riseLength = Duration(seconds: 9);

  static const _hushFade = Duration(milliseconds: 350);
  static const _skipFade = Duration(milliseconds: 220);

  bool _silent = false;

  @override
  void note(int index) {
    if (_silent) return;
    _notes[pitchOf(index)].play(switch (index) {
      0 => _firstVolume,
      < 4 => _namedVolume,
      _ => _filmVolume,
    });
  }

  @override
  void rise(Duration length) {
    if (_silent) return;
    // Plus courte (peu de films) : on n'en prend que la fin.
    final skipped = _riseLength - length;
    _rise.play(_riseVolume,
        from: skipped > Duration.zero ? skipped : Duration.zero,
        fadeIn: length * .8);
  }

  @override
  void hush() => _rise.fadeOut(_hushFade);

  @override
  void impact() {
    if (!_silent) _impact.play(_impactVolume);
  }

  @override
  void skip() {
    _silent = true;
    for (final voice in [..._notes, _rise, _impact]) {
      voice.fadeOut(_skipFade);
    }
  }

  /// Libère les lecteurs une fois la résonance de l'impact éteinte.
  void release() {
    unawaited(Future<void>.delayed(AppUpdateIntro.soundTail, dispose));
  }

  Future<void> dispose() async {
    _silent = true;
    for (final voice in [..._notes, _rise, _impact]) {
      await voice.dispose();
    }
  }
}

/// Un son prêt à partir, et son fondu.
class _Voice {
  _Voice(this._player);

  final mpv.Player _player;
  Timer? _fading;
  double _volume = 0;
  bool _started = false;

  bool get _open => backgroundPlayerOpen(_player);

  void play(double volume, {Duration from = Duration.zero, Duration? fadeIn}) {
    if (!_open) return;
    _fading?.cancel();
    if (_started || from > Duration.zero) _player.seek(from);
    _started = true;
    if (fadeIn == null) {
      _set(volume);
    } else {
      _set(0);
      // Le volume de mpv est cubique : sa racine donne une montée régulière.
      _fade(fadeIn, (t) => volume * math.pow(t, 1 / 3));
    }
    _player.play();
  }

  void fadeOut(Duration duration) {
    if (!_open || !_started) return;
    final from = _volume;
    _fade(duration, (t) => from * math.pow(1 - t, 1 / 3),
        whenDone: _player.pause);
  }

  void _set(double volume) => _player.setVolume(_volume = volume);

  void _fade(Duration duration, double Function(double t) at,
      {VoidCallback? whenDone}) {
    _fading?.cancel();
    final clock = Stopwatch()..start();
    _fading = Timer.periodic(_step, (timer) {
      if (!_open) return timer.cancel();
      final t =
          math.min(1.0, clock.elapsedMicroseconds / duration.inMicroseconds);
      _set(at(t));
      if (t < 1) return;
      timer.cancel();
      whenDone?.call();
    });
  }

  static const _step = Duration(milliseconds: 15);

  Future<void> dispose() {
    _fading?.cancel();
    return disposeBackgroundPlayer(_player);
  }
}
