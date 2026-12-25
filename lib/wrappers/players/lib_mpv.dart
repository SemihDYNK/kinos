import 'dart:async';
import 'dart:developer';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:audio_session/audio_session.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart' as mpv;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/audio_model.dart';
import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/models/playback/transcode_playback_model.dart';
import 'package:kinos/models/settings/subtitle_settings_model.dart';
import 'package:kinos/models/settings/video_player_settings.dart';
import 'package:kinos/providers/settings/subtitle_settings_provider.dart';
import 'package:kinos/screens/video_player/video_player.dart' as video_screen;
import 'package:kinos/util/subtitle_position_calculator.dart';
import 'package:kinos/wrappers/players/mpv_subtitle_style.dart';
import 'package:kinos/wrappers/players/base_player.dart';
import 'package:kinos/wrappers/players/load_retry.dart';
import 'package:kinos/wrappers/players/start_position.dart';
import 'package:kinos/wrappers/players/player_log.dart';
import 'package:kinos/wrappers/players/player_states.dart';
import 'package:kinos/theme/light_mode.dart';

class LibMPV extends BasePlayer {
  mpv.Player? _player;
  VideoController? _controller;
  String _currentSubtitleCodec = '';

  final StreamController<PlayerState> _stateController = StreamController.broadcast();
  @override
  Stream<PlayerState> get stateStream => _stateController.stream;

  StreamSubscription<bool>? _onCompleted;

  bool _replayGainFallbackLogged = false;
  VideoPlayerSettingsModel _settings = VideoPlayerSettingsModel();

  final LoadRetry _retry = LoadRetry();
  final StartPosition _start = StartPosition();

  /// Change à chaque titre ouvert et à chaque arrêt : une ouverture plus
  /// ancienne s'y reconnaît dépassée.
  int _loadId = 0;

  /// Lecture demandée, ou pause : un titre rouvert reprend dans cet état.
  bool _playWanted = false;
  Completer<void>? _loadCompleter;
  final List<StreamSubscription> _playerStreamSubs = [];
  double _preferredVolume = 100;
  int _crossfadeGeneration = 0;
  Timer? _fadeTimer;
  Duration get playPauseFadeDuration => const Duration(milliseconds: 175);
  AudioSession? _audioSession;

  bool _musicPaused = false;
  bool _musicPlaybackMode = false;

  void setMusicPlaybackMode(bool enabled) {
    _musicPlaybackMode = enabled;
    if (!enabled) _musicPaused = false;
    setState(lastState);
  }

  Future<void> setupAudioSession() async {
    _audioSession = await AudioSession.instance;
    await _audioSession?.configure(const AudioSessionConfiguration.music());
  }

  Future<void> updateSettings(VideoPlayerSettingsModel settings) async {
    _settings = settings;
  }

  @override
  Future<void> init(VideoPlayerSettingsModel settings) async {
    _settings = settings;
    dispose();

    mpv.MediaKit.ensureInitialized();

    _player = mpv.Player(
      configuration: mpv.PlayerConfiguration(
        title: "app.kinos",
        libassAndroidFont: libassFallbackFont,
        libass: !kIsWeb && settings.useLibass,
        bufferSize: settings.bufferSize * 1024 * 1024, // MPV uses buffer size in bytes
        // Les avertissements de mpv alimentent le journal de l'app : sans
        // eux, un écran noir sur une plateforme qu'on ne peut pas tester
        // (macOS) n'a aucune cause lisible.
        logLevel: mpv.MPVLogLevel.warn,
      ),
    );

    if (_player != null) {
      _controller = VideoController(
        _player!,
        configuration: VideoControllerConfiguration(
          enableHardwareAcceleration: settings.hardwareAccel,
        ),
      );
      _setupPlayerStreams(_player!);
    }

    if (_player?.platform is mpv.NativePlayer) {
      final nativePlayer = _player!.platform as dynamic;
      await nativePlayer.setProperty('force-seekable', 'yes');
      await nativePlayer.setProperty('gapless-audio', 'yes');
      await nativePlayer.setProperty('cache', 'yes');
      await nativePlayer.setProperty('demuxer-max-bytes', '150M');
      await nativePlayer.setProperty('network-timeout', '60');
      await nativePlayer.setProperty('stream-buffer-size', '4M');
      await nativePlayer.setProperty('prefetch-playlist', 'yes');
      await _applyLightScaling(nativePlayer);

      if (defaultTargetPlatform == TargetPlatform.android) {
        await nativePlayer.setProperty('ao', 'audiotrack');
      }

      setupAudioSession();
    }

    await _applyReplayGainSettings();
  }

  @override
  Future<void> dispose() async {
    unawaited(_audioSession?.setActive(false));
    _fadeTimer?.cancel();
    _fadeTimer = null;
    _crossfadeGeneration++;
    _cancelPlayerStreams();
    _onCompleted?.cancel();
    _onCompleted = null;
    final player = _player;
    _player = null;
    _loadId++;
    _retry.cancel();
    await player?.stop();
    await player?.dispose();
  }

  void setState(PlayerState state) {
    final newState = state.update(
      playing: _musicPlaybackMode ? !_musicPaused : state.playing,
    );
    lastState = newState;
    _stateController.add(newState);
  }

  void _cancelPlayerStreams() {
    for (final sub in _playerStreamSubs) {
      sub.cancel();
    }
    _playerStreamSubs.clear();
  }

  void _setupPlayerStreams(mpv.Player player) {
    _playerStreamSubs.addAll([
      player.stream.playing.listen((value) {
        setState(lastState.update(playing: value));
      }),
      player.stream.buffering.listen((value) => setState(lastState.update(buffering: value))),
      player.stream.position.listen((value) {
        if (_start.accepts(value)) setState(lastState.update(position: value));
      }),
      player.stream.duration.listen((value) => setState(lastState.update(duration: value))),
      player.stream.volume.listen((value) {
        setState(lastState.update(volume: value));
      }),
      player.stream.rate.listen((value) => setState(lastState.update(rate: value))),
      player.stream.buffer.listen((value) => setState(lastState.update(buffer: value))),
      player.stream.completed.listen((value) => setState(lastState.update(completed: value))),
      player.stream.error.listen((value) => playerLogger.severe('mpv: ${redactPlayerLog(value)}')),
      player.stream.log.listen(_logMpvMessage),
    ]);
  }

  final Set<String> _loggedMpvWarnings = {};

  void _logMpvMessage(mpv.PlayerLog entry) {
    final text = redactPlayerLog('[${entry.prefix}] ${entry.text.trim()}');
    switch (entry.level) {
      case 'fatal' || 'error':
        playerLogger.severe('mpv $text');
      case 'warn':
        // Un même avertissement revient à chaque image : une fois suffit.
        if (_loggedMpvWarnings.length < 50 && _loggedMpvWarnings.add(text)) {
          playerLogger.warning('mpv $text');
        }
    }
  }

  Future<void> crossfadeToUrl(String url, Duration startPosition, {double? replayGainDb}) async {
    if (!_settings.enableCrossfade || !VideoPlayerSettingsModel.crossfadeSupportedOnCurrentPlatform) {
      await _applyReplayGainSettings(trackGainDb: replayGainDb);
      await loadVideo(url, true, startPosition: startPosition);
      return;
    }

    final oldPlayer = _player;
    if (oldPlayer == null) {
      await loadVideo(url, true, startPosition: startPosition);
      return;
    }

    const stepMs = 16;
    final steps = math.max(1, _settings.crossfadeDurationMs ~/ stepMs);

    final incomingPlayer = mpv.Player(
      configuration: mpv.PlayerConfiguration(
        title: "app.kinos",
        libassAndroidFont: libassFallbackFont,
        libass: !kIsWeb && _settings.useLibass,
        bufferSize: _settings.bufferSize * 1024 * 1024,
      ),
    );

    if (incomingPlayer.platform is mpv.NativePlayer) {
      final native = incomingPlayer.platform as dynamic;
      await native.setProperty('force-seekable', 'yes');
      await native.setProperty('gapless-audio', 'weak');
      if (defaultTargetPlatform == TargetPlatform.android) {
        await native.setProperty('ao', 'audiotrack');
      }
      await native.setProperty('start', '${startPosition.inMilliseconds / 1000}');
    }

    await _applyReplayGainSettings(trackGainDb: replayGainDb, targetPlayer: incomingPlayer);
    _fadeTimer?.cancel();
    _fadeTimer = null;
    await incomingPlayer.setVolume(0.0);
    await incomingPlayer.open(mpv.Media(url), play: true);

    final generation = ++_crossfadeGeneration;
    final fromVolume = oldPlayer.state.volume.clamp(0.0, 100.0);

    bool aborted = false;
    for (var i = 1; i <= steps; i++) {
      if (generation != _crossfadeGeneration) {
        aborted = true;
        break;
      }
      final progress = i / steps;
      await oldPlayer.setVolume(fromVolume * (1.0 - progress));
      await incomingPlayer.setVolume(_preferredVolume * progress);
      if (i < steps) await Future.delayed(const Duration(milliseconds: stepMs));
    }

    if (aborted || generation != _crossfadeGeneration) {
      incomingPlayer.stop();
      incomingPlayer.dispose();
      return;
    }

    _cancelPlayerStreams();
    _player = incomingPlayer;
    _controller = null;
    _setupPlayerStreams(incomingPlayer);

    _retry.cancel();
    _loadCompleter = null;
    _start.expect(null);

    oldPlayer.stop();
    oldPlayer.dispose();

    setState(lastState.update(
      playing: incomingPlayer.state.playing,
      buffering: incomingPlayer.state.buffering,
      position: incomingPlayer.state.position,
      duration: incomingPlayer.state.duration,
      volume: _preferredVolume,
      buffer: incomingPlayer.state.buffer,
      completed: false,
    ));
  }

  /// Mode léger fort : l'image mise à l'échelle au plus simple, comme le
  /// profil `fast` de mpv. Le rendu reste `gpu-next`.
  Future<void> _applyLightScaling(dynamic nativePlayer) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (!lightModeOf(preferences).fastScaling) return;
      for (final (name, value) in const [
        ('scale', 'bilinear'),
        ('dscale', 'bilinear'),
        ('cscale', 'bilinear'),
        ('dither', 'no'),
        ('correct-downscaling', 'no'),
        ('linear-downscaling', 'no'),
        ('sigmoid-upscaling', 'no'),
        ('deband', 'no'),
        ('hdr-compute-peak', 'no'),
      ]) {
        await nativePlayer.setProperty(name, value);
      }
    } catch (error) {
      log('Mode léger : mise à l\'échelle simple non appliquée ($error)');
    }
  }

  @override
  Future<void> loadVideo(String url, bool play, {Duration startPosition = Duration.zero}) async {
    // Avant toute attente : l'ancien titre ne doit plus se rouvrir.
    _retry.cancel();
    final load = ++_loadId;
    _playWanted = play;
    _loadCompleter = Completer<void>();
    _start.expect(startPosition > Duration.zero ? startPosition : null);

    await setStartPosition(startPosition);
    if (load != _loadId) return;

    await _player?.open(mpv.Media(url), play: play);
    if (load != _loadId) return;

    _retry.start((wanted) async {
      log('Retrying to load video ${redactPlayerLog(url)}');
      await setStartPosition(_start.wanted ?? startPosition);
      if (!wanted()) return;
      await _player?.open(mpv.Media(url), play: _playWanted);
    });

    // Wait for the player to be ready
    if (_loadCompleter?.isCompleted == false) {
      StreamSubscription? subBuffering;
      StreamSubscription? subDuration;

      void onReady() {
        subBuffering?.cancel();
        subDuration?.cancel();
        if (load != _loadId || _loadCompleter?.isCompleted == true) return;
        _finishedLoading();
      }

      subBuffering = _player?.stream.buffering.listen((event) {
        if (event == false && (_player?.state.duration ?? Duration.zero) > Duration.zero) {
          onReady();
        }
      });
      subDuration = _player?.stream.duration.listen((event) {
        if (event > Duration.zero) onReady();
      });
    }

    _loadCompleter?.future.then(
      (value) async {
        // Backup seek in case property didn't work
        final missed = _start.missed(_player?.state.position ?? Duration.zero);
        if (missed == null || load != _loadId) return;
        await _player?.seek(missed);
        // Un flux où l'on ne peut pas sauter : sa position compte quand même.
        await Future<void>.delayed(const Duration(seconds: 10));
        if (load == _loadId) _start.expect(null);
      },
    );
    return setState(lastState.update(buffering: true));
  }

  /// Apply ReplayGain normalization for the given [item] before loading it.
  /// Call this before [loadVideo] when starting an audio queue item.
  Future<void> applyReplayGainForItem(ItemBaseModel? item) async {
    double? gainDb;
    if (item is AudioModel) {
      final gain = item.normalizationGain;
      if (gain != null && !gain.isNaN && !gain.isInfinite) {
        gainDb = gain.clamp(-60.0, 0).toDouble();
      }
    }
    await _applyReplayGainSettings(trackGainDb: gainDb);
  }

  double get _replayGainVolumeOffsetDb {
    return _settings.replayGainVolumeLevel.replayGainOffsetDb;
  }

  Future<void> _applyReplayGainSettings({double? trackGainDb, mpv.Player? targetPlayer}) async {
    final player = targetPlayer ?? _player;
    if (player?.platform is! mpv.NativePlayer) {
      return;
    }

    final nativePlayer = player!.platform as dynamic;

    if (!_settings.enableReplayGain) {
      try {
        await nativePlayer.setProperty('af', '');
      } catch (_) {
        // Best effort clear.
      }
      return;
    }

    final replayGainOffsetDb = clampReplayGainDb(_replayGainVolumeOffsetDb);
    final replayGainFallbackDb = _settings.replayGainVolumeLevel.adjustedReplayGainDb(trackGainDb);

    try {
      await nativePlayer.setProperty('replaygain', 'track');
      await nativePlayer.setProperty('replaygain-clip', 'yes');
      await nativePlayer.setProperty('replaygain-fallback', '$replayGainFallbackDb');
      await nativePlayer.setProperty('replaygain-preamp', '$replayGainOffsetDb');
      await nativePlayer.setProperty('af', '');
      _replayGainFallbackLogged = false;
    } catch (error, stackTrace) {
      if (!_replayGainFallbackLogged) {
        log('ReplayGain unsupported by current mpv backend, falling back to loudnorm. $error\n$stackTrace');
      }
      _replayGainFallbackLogged = true;

      try {
        final gainFilter = ',volume=${replayGainFallbackDb}dB';
        await nativePlayer.setProperty('af', 'format=stereo,loudnorm$gainFilter');
      } catch (fallbackError, fallbackStackTrace) {
        log('Unable to set loudnorm fallback filter. $fallbackError\n$fallbackStackTrace');
      }
    }
  }

  Future<void> setStartPosition(Duration position) async {
    if (_player?.platform is mpv.NativePlayer) {
      await (_player?.platform as dynamic).setProperty(
        'start',
        '${position.inMilliseconds / 1000}',
      );
    }
  }

  void _finishedLoading() {
    _loadCompleter?.complete();
    _retry.cancel();
  }

  @override
  Future<void> open(BuildContext context) async => Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          // External mpv textures cannot be rasterized by route snapshots.
          allowSnapshotting: false,
          builder: (context) => const video_screen.VideoPlayer(),
        ),
      );

  List<mpv.SubtitleTrack> get subTracks => _player?.state.tracks.subtitle ?? [];

  List<mpv.AudioTrack> get audioTracks => _player?.state.tracks.audio ?? [];

  void _startPlaybackFade(bool fadingIn) {
    final player = _player;
    if (player == null) return;

    _fadeTimer?.cancel();

    if (!_settings.enablePlayPauseFade) {
      if (fadingIn) {
        player.play();
      } else {
        player.pause();
      }
      return;
    }

    const stepMs = 16;
    final steps = playPauseFadeDuration.inMilliseconds ~/ stepMs;
    final stepSize = _preferredVolume / steps;

    if (fadingIn) player.play();

    _fadeTimer = Timer.periodic(const Duration(milliseconds: stepMs), (timer) {
      final p = _player;
      if (p == null) {
        timer.cancel();
        return;
      }
      if (fadingIn) {
        final next = (p.state.volume + stepSize).clamp(0.0, _preferredVolume);
        p.setVolume(next);
        if (next >= _preferredVolume) timer.cancel();
      } else {
        final next = (p.state.volume - stepSize).clamp(0.0, 100.0);
        p.setVolume(next);
        if (next <= 0.0) {
          timer.cancel();
          p.pause();
        }
      }
    });
  }

  @override
  Future<void> pause() async {
    _musicPaused = true;
    _playWanted = false;
    setState(lastState.update(playing: false));
    unawaited(_audioSession?.setActive(false));
    _startPlaybackFade(false);
  }

  @override
  Future<void> play() async {
    _musicPaused = false;
    _playWanted = true;
    setState(lastState.update(playing: true));
    unawaited(_audioSession?.setActive(true));
    _startPlaybackFade(true);
  }

  @override
  Future<void> playOrPause() async {
    if ((_player?.state.playing ?? lastState.playing) == true) {
      await pause();
    } else {
      await play();
    }
  }

  @override
  Future<void> seek(Duration position) async {
    // Tant que le titre n'est pas arrivé à son départ, c'est là qu'il doit
    // aller : le rattrapage annulerait ce saut.
    if (_start.wanted != null || _loadCompleter?.isCompleted == false) _start.expect(position);
    await _player?.seek(position);
  }

  // mpv parses tracks asynchronously after open(); at playback start the list is still empty, so a
  // positional lookup would miss and leave mpv on its own default pick. Wait (capped) for [index].
  Future<void> _awaitTrack(int index, int Function(mpv.Tracks) count) async {
    final player = _player;
    if (player == null || index < 0 || count(player.state.tracks) > index + 2) return;
    await player.stream.tracks
        .firstWhere((tracks) => count(tracks) > index + 2)
        .timeout(const Duration(seconds: 5), onTimeout: () => player.state.tracks);
  }

  @override
  Future<int> setAudioTrack(AudioStreamModel? model, PlaybackModel playbackModel) async {
    final wantedAudioStream = model ?? playbackModel.defaultAudioStream;
    if (wantedAudioStream == null) return -1;
    if (wantedAudioStream.index == AudioStreamModel.no().index) {
      await _player?.setAudioTrack(mpv.AudioTrack.no());
    } else if (playbackModel is TranscodePlaybackModel) {
      // Kinos : le serveur n'a gardé que la piste choisie. L'attendre à son
      // rang d'origine retardait le film de cinq secondes.
      await _player?.setAudioTrack(mpv.AudioTrack.auto());
    } else {
      // Par son numéro : le serveur a pu relister les pistes depuis.
      final index =
          (playbackModel.audioStreams?.indexWhere((stream) => stream.index == wantedAudioStream.index) ?? -1) - 1;
      final load = _loadId;
      await _awaitTrack(index, (tracks) => tracks.audio.length);
      // Un autre titre s'est ouvert : ce rang serait celui d'une de ses pistes.
      if (load != _loadId) return wantedAudioStream.index;
      final internalTracks = audioTracks.getRange(2, audioTracks.length).toList();
      final audioTrack = index < 0 ? null : internalTracks.elementAtOrNull(index);
      if (audioTrack != null) {
        await _player?.setAudioTrack(audioTrack);
      }
    }
    return wantedAudioStream.index;
  }

  @override
  Future<void> setSpeed(double speed) async => _player?.setRate(speed);

  @override
  Future<void> setSubtitleDelay(Duration delay) async {
    final native = _player?.platform;
    if (native is mpv.NativePlayer) {
      await (native as dynamic).setProperty('sub-delay', (delay.inMilliseconds / 1000).toStringAsFixed(3));
    }
  }

  @override
  Future<void> setSubtitleSpeed(double speed) async {
    final native = _player?.platform;
    if (native is mpv.NativePlayer) {
      await (native as dynamic).setProperty('sub-speed', '$speed');
    }
  }

  /// Kinos : mpv dessine lui-même les sous-titres sur ordinateur, il doit
  /// donc recevoir leurs réglages.
  @override
  Future<void> applySubtitleSettings(SubtitleSettingsModel settings) async {
    final native = _player?.platform;
    if (native is! mpv.NativePlayer) return;
    for (final MapEntry(:key, :value) in mpvSubtitleProperties(settings).entries) {
      await (native as dynamic).setProperty(key, value);
    }
  }

  @override
  Future<int> setSubtitleTrack(SubStreamModel? model, PlaybackModel playbackModel) async {
    if (_player == null) return -1;
    final wantedSubtitle = model ?? playbackModel.defaultSubStream;
    if (wantedSubtitle == null || wantedSubtitle.index == SubStreamModel.no().index) {
      await _player?.setSubtitleTrack(mpv.SubtitleTrack.no());
      return -1;
    }
    _currentSubtitleCodec = wantedSubtitle.codec;
    if (playbackModel is TranscodePlaybackModel) {
      // Kinos : à son adresse si le serveur en donne une ; sinon il est déjà
      // dessiné dans l'image.
      final url = wantedSubtitle.url;
      await _player?.setSubtitleTrack(url == null ? mpv.SubtitleTrack.no() : mpv.SubtitleTrack.uri(url));
      return wantedSubtitle.index;
    }
    final index =
        playbackModel.subStreams?.sublist(1).indexWhere((element) => element.index == wantedSubtitle.index) ?? -1;
    final load = _loadId;
    if (!wantedSubtitle.isExternal) await _awaitTrack(index, (tracks) => tracks.subtitle.length);
    if (load != _loadId) return wantedSubtitle.index;
    final internalTrack = subTracks.getRange(2, subTracks.length).toList();
    final subTrack = index < 0 ? null : internalTrack.elementAtOrNull(index);
    if (wantedSubtitle.isExternal && wantedSubtitle.url != null) {
      // Toujours par son adresse : une piste externe déjà ajoutée décale les
      // rangs, et un rang désignerait alors la mauvaise.
      await _player?.setSubtitleTrack(mpv.SubtitleTrack.uri(wantedSubtitle.url!));
    } else if (subTrack != null) {
      await _player?.setSubtitleTrack(subTrack);
    }
    return wantedSubtitle.index;
  }

  @override
  Future<void> addToPlaylist(String url) async => _player?.add(mpv.Media(url));

  @override
  Future<void> removeFromPlaylist(int index) async => _player?.remove(index);

  @override
  Future<void> playerNext() async => _player?.next();

  @override
  Future<void> playerPrevious() async => _player?.previous();

  @override
  Stream<int> get playlistIndexStream => _player?.stream.playlist.map((p) => p.index) ?? const Stream<int>.empty();

  @override
  Future<void> stop() async {
    // Sans quoi le titre se rouvrait après qu'on l'a quitté.
    _loadId++;
    _retry.cancel();
    unawaited(_audioSession?.setActive(false));
    return _player?.stop();
  }

  @override
  Future<Uint8List?> takeScreenshot() async {
    return _player?.screenshot(format: "image/png", includeLibassSubtitles: true);
  }

  @override
  Widget? videoWidget(
    Key key,
    BoxFit fit,
  ) =>
      _controller == null
          ? null
          : Video(
              key: key,
              controller: _controller!,
              wakelock: false,
              fill: Colors.transparent,
              fit: fit,
              subtitleViewConfiguration: const SubtitleViewConfiguration(visible: false),
              controls: NoVideoControls,
            );

  @override
  Widget? subtitles(
    bool showOverlay, {
    GlobalKey? controlsKey,
  }) =>
      _controller != null
          ? _VideoSubtitles(
              controller: _controller!,
              showOverlay: showOverlay,
              controlsKey: controlsKey,
              currentSubtitleCodec: _currentSubtitleCodec,
            )
          : null;

  @override
  Future<void> setVolume(double volume) async {
    _fadeTimer?.cancel();
    _preferredVolume = volume.clamp(0.0, 100.0);
    await _player?.setVolume(_preferredVolume);
  }

  @override
  Future<void> loop(bool loop) async {
    if (loop && _onCompleted == null) {
      _onCompleted = _player?.stream.completed.listen((completed) {
        if (completed) {
          _player?.play();
        }
      });
    } else {
      _onCompleted?.cancel();
    }
  }
}

class _VideoSubtitles extends ConsumerStatefulWidget {
  final VideoController controller;
  final bool showOverlay;
  final GlobalKey? controlsKey;
  final String currentSubtitleCodec;

  const _VideoSubtitles({
    required this.controller,
    this.showOverlay = false,
    this.controlsKey,
    this.currentSubtitleCodec = '',
  });

  @override
  _VideoSubtitlesState createState() => _VideoSubtitlesState();
}

class _VideoSubtitlesState extends ConsumerState<_VideoSubtitles> {
  late List<String> subtitle;
  String _cachedSubtitleText = '';
  List<String>? _lastSubtitleList;
  StreamSubscription<List<String>>? subscription;

  double? _cachedMenuHeight;

  @override
  void initState() {
    super.initState();
    subtitle = widget.controller.player.state.subtitle;
    subscription = widget.controller.player.stream.subtitle.listen((value) {
      if (mounted) {
        setState(() {
          subtitle = value;
          _lastSubtitleList = null;
        });
      }
    });
  }

  @override
  void dispose() {
    subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _measureMenuHeight();

    final settings = ref.watch(subtitleSettingsProvider);
    final padding = MediaQuery.paddingOf(context);

    if (!const ListEquality().equals(subtitle, _lastSubtitleList)) {
      _lastSubtitleList = List<String>.from(subtitle);
      _cachedSubtitleText = subtitle.where((line) => line.trim().isNotEmpty).map((line) => line.trim()).join('\n');
    }

    final text = _cachedSubtitleText;

    final bool isLibassEnabled = widget.controller.player.platform?.configuration.libass ?? false;

    if (isLibassEnabled) {
      // On desktop (Linux/Windows/macOS), mpv burns ALL subtitle formats into the video when libass is enabled.
      // On mobile (Android/iOS), only ASS/SSA subs are burned in by libass; other formats need the Flutter overlay.
      final bool isDesktop = defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS;
      if (isDesktop) {
        return const SizedBox.shrink();
      }
      final currentSubCodec = widget.currentSubtitleCodec.toLowerCase();
      final bool isAssSubtitle = currentSubCodec.contains('ass') || currentSubCodec.contains('ssa');
      if (isAssSubtitle || text.isEmpty) {
        return const SizedBox.shrink();
      }
    } else if (text.isEmpty) {
      return const SizedBox.shrink();
    }

    final offset = SubtitlePositionCalculator.calculateOffset(
      settings: settings,
      showOverlay: widget.showOverlay,
      screenHeight: MediaQuery.sizeOf(context).height,
      menuHeight: _cachedMenuHeight,
    );

    return SubtitleText(
      subModel: settings,
      padding: padding,
      offset: offset,
      text: text,
    );
  }

  void _measureMenuHeight() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.controlsKey == null) return;

      final RenderBox? renderBox = widget.controlsKey?.currentContext?.findRenderObject() as RenderBox?;
      final newHeight = renderBox?.size.height;

      if (newHeight != _cachedMenuHeight && newHeight != null) {
        setState(() {
          _cachedMenuHeight = newHeight;
        });
      }
    });
  }
}
