import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:audio_service/audio_service.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smtc_windows/smtc_windows.dart' if (dart.library.html) 'package:kinos/stubs/web/smtc_web.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/audio_model.dart';
import 'package:kinos/models/items/channel_model.dart';
import 'package:kinos/models/items/item_stream_model.dart';
import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/models/media_playback_model.dart';
import 'package:kinos/models/playback/audio_prefetch_buffer.dart';
import 'package:kinos/models/playback/audio_url_resolver.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/models/playback/playback_queue_state.dart';
import 'package:kinos/models/settings/video_player_settings.dart';
import 'package:kinos/playback/subtitle_delay.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/audio_lyrics_provider.dart';
import 'package:kinos/providers/live_tv_provider.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/settings/subtitle_settings_provider.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/providers/window_title_provider.dart';
import 'package:kinos/src/video_player_helper.g.dart' hide PlaybackState;
import 'package:kinos/stats/viewing_recorder.dart' show viewingRecorderProvider;
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/wrappers/players/base_player.dart';
import 'package:kinos/wrappers/players/lib_mdk.dart'
    if (dart.library.html) 'package:kinos/stubs/web/lib_mdk_web.dart';
import 'package:kinos/wrappers/players/lib_mpv.dart';
import 'package:kinos/wrappers/players/native_player.dart';
import 'package:kinos/wrappers/players/player_states.dart';

part 'audio_queue_handler.dart';

class MediaControlsWrapper extends BaseAudioHandler implements VideoPlayerControlsCallback {
  MediaControlsWrapper({required this.ref});

  BasePlayer? _player;
  BasePlayer? _previousPlayer;
  final StreamController<PlayerState> _stateController = StreamController.broadcast();
  StreamSubscription<PlayerState>? _playerStateSubscription;

  bool get hasPlayer => _player != null;

  PlayerOptions? get backend => switch (_player) {
        LibMPV _ => PlayerOptions.libMPV,
        LibMDK _ => PlayerOptions.libMDK,
        _ => null,
      };

  Stream<PlayerState> get stateStream => _stateController.stream;
  PlayerState? get lastState => _player?.lastState;

  Widget? subtitleWidget(bool showOverlay, {GlobalKey? controlsKey}) =>
      _player?.subtitles(showOverlay, controlsKey: controlsKey);
  Widget? videoWidget(Key key, BoxFit fit) => _player?.videoWidget(key, fit);

  final Ref ref;

  List<StreamSubscription> subscriptions = [];
  ProviderSubscription? _subtitleSettingsSubscription;
  SMTCWindows? smtc;

  bool initializedWrapper = false;
  bool _isStopped = false;

  /// Un titre s'ouvre et n'a pas encore joué.
  bool _loading = false;

  /// Cf. [awaitedStart].
  Duration? _awaitedStart;

  /// L'arrêt en cours, partagé par tous ceux qui l'attendent.
  Future<void>? _stopping;

  /// Change à chaque titre demandé et à chaque arrêt : un chargement plus
  /// ancien s'y reconnaît dépassé.
  int _playRequest = 0;

  /// Cf. [requestTitle] et [requestReload].
  int _titleRequest = 0;
  int _reloadRequest = 0;
  int _reloadAccepted = 0;

  /// Le choix de piste en cours (cf. [inTurn]).
  Future<void> _choosing = Future.value();
  bool _isNewPlayback = false;
  bool _isAudioQueueMode = false;
  bool _audioQueueTransitioning = false;
  bool _audioQueueCompletionPending = false;
  bool _wakelockEnabled = false;

  AudioPrefetchBuffer? _prefetchBuffer;
  List<ItemBaseModel> _mpvPlaylistItems = [];
  int _mpvPlaylistCurrentIndex = 0;
  StreamSubscription<int>? _playlistIndexSub;
  bool _syncingPlaylist = false;
  bool _syncPlaylistPending = false;
  bool _audioQueueRefillInProgress = false;
  bool _audioQueueSourceDepleted = false;
  int _audioQueueNextStartIndex = 0;

  Future<void> init() async {
    if (!initializedWrapper) {
      initializedWrapper = true;
      if (!kIsWeb && Platform.isAndroid) {
        VideoPlayerControlsCallback.setUp(this);
      }
      await AudioService.init(
        builder: () => this,
        config: const AudioServiceConfig(
          androidNotificationChannelId: 'app.kinos.channel.playback',
          androidNotificationChannelName: 'Media playback',
          androidNotificationIcon: 'drawable/ic_notification',
          androidNotificationOngoing: true,
          androidStopForegroundOnPause: true,
          rewindInterval: Duration(seconds: 10),
          fastForwardInterval: Duration(seconds: 15),
          androidNotificationChannelDescription: "Playback",
          androidShowNotificationBadge: true,
        ),
      );
    }

    final player = switch (ref.read(videoPlayerSettingsProvider).wantedPlayer) {
      PlayerOptions.libMDK => LibMDK(),
      PlayerOptions.libMPV => LibMPV(),
      PlayerOptions.nativePlayer => NativePlayer(),
    };

    setup(player);
  }

  Future<void> dispose() async {
    try {
      _subtitleSettingsSubscription?.close();
      _playerStateSubscription?.cancel();
    } finally {
      await _player?.dispose();
    }
  }

  Future<void> setup(BasePlayer newPlayer) async {
    final oldPlayer = _player;
    if (oldPlayer != null && oldPlayer != newPlayer && _previousPlayer != oldPlayer) {
      await oldPlayer.dispose();
    }

    _player = newPlayer;
    await newPlayer.init(ref.read(videoPlayerSettingsProvider));
    _initPlayer();
    _subscribePlayerState();
  }

  void _initPlayer() {
    _subtitleSettingsSubscription?.close();
    for (var element in subscriptions) {
      element.cancel();
    }
    _subscribePlayer();
    _subtitleSettingsSubscription = ref.listen(subtitleSettingsProvider, (_, next) {
      _player?.applySubtitleSettings(next);
    });
  }

  void _subscribePlayerState() {
    _playerStateSubscription?.cancel();
    final player = _player;
    if (player == null) return;

    _playerStateSubscription = player.stateStream.listen((state) {
      if (!_isStopped && state.position > Duration.zero) _awaitedStart = null;
      if (!_stateController.isClosed) {
        _stateController.add(state);
      }
    });
  }

  /// Le départ demandé pour le titre, tant que le lecteur n'en a donné aucune
  /// vraie position : sur un flux lent, il se dit encore à zéro. Null ensuite.
  Duration? get awaitedStart {
    final reached = _player?.lastState.position ?? Duration.zero;
    return reached > Duration.zero ? null : _awaitedStart;
  }

  /// Ce que le serveur garde d'un titre dont rien n'a encore été vu : son
  /// départ ou, relancé du début, la reprise qu'il a déjà. Null dès la
  /// première image.
  Duration? unseenPosition(PlaybackModel model) {
    final start = awaitedStart;
    if (start == null || start > Duration.zero) return start;
    return model.item.userData.playBackPosition;
  }

  /// D'où rouvrir le titre pour une autre piste : sa position, son départ tant
  /// que rien ne s'est affiché, ou là où un premier rechargement l'a arrêté.
  Duration get titlePosition => awaitedStart ?? _player?.lastState.position ?? Duration.zero;

  /// Où en est le titre ouvert : ce que montre l'interface ou, tant qu'elle est
  /// à zéro (elle ne suit pas un titre en pause), ce que sait le lecteur.
  Duration get knownPosition {
    final shown = ref.read(mediaPlaybackProvider).position;
    return shown > Duration.zero ? shown : titlePosition;
  }

  /// Un autre titre se prépare. Rend ce qui dira, une fois prêt, s'il est
  /// toujours voulu : la personne a pu quitter, ou en choisir un autre.
  bool Function() requestTitle() {
    _leaveTitle();
    return watchTitle();
  }

  void _leaveTitle() {
    _titleRequest++;
    _choosing = Future.value();
  }

  /// Les choix de piste passent un par un, dans l'ordre des clics : partis
  /// ensemble, le dernier fini effaçait l'autre.
  Future<T> inTurn<T>(Future<T> Function() choice) {
    final turn = _choosing.then((_) => choice());
    _choosing = turn.then<void>((_) {}, onError: (_) {});
    return turn;
  }

  /// Dira si le titre d'aujourd'hui est toujours celui qu'on regarde, même
  /// pendant qu'il se recharge.
  bool Function() watchTitle() {
    final title = _titleRequest;
    return () => title == _titleRequest;
  }

  /// Le titre ouvert se recharge, pour une piste ou une qualité. Rend ce qui
  /// dira, une fois la réponse du serveur venue, s'il faut la suivre : non si
  /// un choix plus récent, qui contient celui-ci, l'a déjà été. Refusé, ce
  /// choix plus récent n'écarte rien.
  bool Function() requestReload() {
    final sameTitle = watchTitle();
    final reload = ++_reloadRequest;
    return () {
      if (!sameTitle() || reload < _reloadAccepted) return false;
      _reloadAccepted = reload;
      return true;
    };
  }

  int get playRequest => _playRequest;

  /// Depuis [request], la personne a quitté le lecteur ou choisi un autre
  /// titre.
  bool superseded(int request) => request != _playRequest;

  /// Annonce un nouveau titre, une fois le précédent arrêté pour de bon : son
  /// arrêt, encore en route, effacerait le suivi du nouveau. Null si la
  /// personne a renoncé entre-temps. [reload] : le même, pour une autre piste.
  Future<int?> beginLoad({bool reload = false}) async {
    final request = ++_playRequest;
    if (!reload) _leaveTitle();
    try {
      await stop(forNextTitle: true);
    } catch (error) {
      // L'ancien titre ne doit pas empêcher le nouveau de partir.
      log('Previous title did not stop cleanly: $error');
    }
    if (superseded(request)) return null;
    _loading = true;
    return request;
  }

  Future<void> loadVideo(PlaybackModel model, Duration startPosition, bool play) async {
    final request = _playRequest;
    // Le lecteur garde la position du titre précédent jusqu'à sa première
    // image : elle passerait pour celle de ce titre-ci.
    _player?.lastState.update(position: Duration.zero);
    _awaitedStart = startPosition;
    try {
      if (_player is LibMPV) {
        (_player as LibMPV).setMusicPlaybackMode(false);
      }
      if (_player is NativePlayer) {
        final context = ref.read(localizationContextProvider);
        await (_player as NativePlayer).sendPlaybackDataToNative(context, model, startPosition);
      }
      // Kinos : même ouvert en pause. Sans quoi son début n'était pas rapporté,
      // et la séance manquait au journal.
      _isNewPlayback = true;
      await _player?.loadVideo(model.media?.url ?? "", play, startPosition: startPosition);
      if (superseded(request)) return;
      _player?.applySubtitleSettings(ref.read(subtitleSettingsProvider));

      final context = ref.read(localizationContextProvider);
      if (context != null) {
        ref.read(windowTitleProvider.notifier).setPlayTitle(model.item.windowTitle(context.localized));
      }
    } finally {
      if (!superseded(request)) _isStopped = false;
    }
  }

  Future<void> updateTVGuide(TVGuideModel guide) async {
    if (_player is NativePlayer) {
      (_player as NativePlayer).sendTVGuideModel(guide);
    }
  }

  Future<void> _restorePreviousPlayer() async {
    if (_previousPlayer == null) return;
    await setup(_previousPlayer!);
    _previousPlayer = null;
  }

  Future<void> openPlayer(BuildContext context) async => _player?.open(context);

  Future<void> _updatePositionWithRetry(PlaybackModel model, Duration position, bool isPlaying) async {
    try {
      await model.updatePlaybackPosition(position, isPlaying, ref);
    } catch (error, stackTrace) {
      log('Failed to send playing: $isPlaying state to server. Retrying once. Error: $error\n$stackTrace');
      try {
        await Future.delayed(const Duration(milliseconds: 250));
        await model.updatePlaybackPosition(position, isPlaying, ref);
      } catch (retryError, retryStackTrace) {
        log('Retry failed for playing: $isPlaying state update. Error: $retryError\n$retryStackTrace');
      }
    }
  }

  void _subscribePlayer() {
    if (!kIsWeb && Platform.isWindows) {
      smtc = SMTCWindows(
        config: const SMTCConfig(
          fastForwardEnabled: true,
          nextEnabled: false,
          pauseEnabled: true,
          playEnabled: true,
          rewindEnabled: true,
          prevEnabled: false,
          stopEnabled: true,
        ),
      );

      if (smtc != null) {
        subscriptions.add(
          smtc!.buttonPressStream.listen((event) {
            switch (event) {
              case PressedButton.play:
                play();
                break;
              case PressedButton.pause:
                pause();
                break;
              case PressedButton.fastForward:
                fastForward();
                break;
              case PressedButton.rewind:
                rewind();
                break;
              case PressedButton.stop:
                stop();
                break;
              case PressedButton.previous:
                skipToPrevious();
                break;
              case PressedButton.next:
                skipToNext();
                break;
              case PressedButton.record:
                break;
              case PressedButton.channelUp:
                break;
              case PressedButton.channelDown:
                break;
            }
          }),
        );
      }
    }

    subscriptions.add(_player!.stateStream.listen(_updateStateStream));
  }

  Future<void> _updateStateStream(PlayerState value) async {
    if (_isStopped) return;

    if (value.completed && _isAudioQueueMode && !_audioQueueTransitioning && !_audioQueueCompletionPending) {
      _audioQueueCompletionPending = true;
      unawaited(_onAudioTrackCompleted().whenComplete(() => _audioQueueCompletionPending = false));
    }

    final keepForegroundAlive =
        value.playing || value.buffering || _audioQueueTransitioning || _audioQueueCompletionPending;

    final position = awaitedStart ?? value.position;
    playbackState.add(playbackState.value.copyWith(
      bufferedPosition: value.buffer,
      processingState: value.buffering ? AudioProcessingState.buffering : AudioProcessingState.ready,
      updatePosition: position,
      playing: keepForegroundAlive,
    ));

    smtc?.setPosition(position);
    smtc?.setPlaybackStatus(keepForegroundAlive ? PlaybackStatus.playing : PlaybackStatus.paused);

    return unawaited(_applyWakelock(_shouldKeepScreenOn(keepForegroundAlive)));
  }

  @override
  Future<void> skipToNext() async {
    if (_isAudioQueueMode) {
      final wasRepeatOne = await _disableRepeatOneForSkip();
      if (!wasRepeatOne &&
          _player is LibMPV &&
          _isMpvPlaylistInSync() &&
          _mpvPlaylistItems.length > _mpvPlaylistCurrentIndex + 1) {
        final current = _mpvPlaylistItems[_mpvPlaylistCurrentIndex];
        final next = _mpvPlaylistItems[_mpvPlaylistCurrentIndex + 1];
        if (!_shouldCrossfade(current, next, manual: true)) {
          await (_player as LibMPV).playerNext();
          await Future.delayed(const Duration(milliseconds: 125));
          await _player?.play();
          return;
        }
      }
      await _playNextQueueItem(manual: true);
      await _player?.play();
      return;
    }
    return loadNextVideo();
  }

  @override
  Future<void> skipToPrevious() async {
    if (_isAudioQueueMode) {
      if (_player?.lastState.position != null && _player!.lastState.position >= const Duration(seconds: 3)) {
        await _player?.seek(Duration.zero);
        await Future.delayed(const Duration(milliseconds: 125));
        await _player?.play();
        return;
      }
      final wasRepeatOne = await _disableRepeatOneForSkip();
      if (!wasRepeatOne && _player is LibMPV && _isMpvPlaylistInSync() && _mpvPlaylistCurrentIndex > 0) {
        final current = _mpvPlaylistItems[_mpvPlaylistCurrentIndex];
        final previous = _mpvPlaylistItems[_mpvPlaylistCurrentIndex - 1];
        if (!_shouldCrossfade(current, previous, manual: true)) {
          await (_player as LibMPV).playerPrevious();
          await Future.delayed(const Duration(milliseconds: 125));
          await _player?.play();
          return;
        }
      }
      await _playPreviousQueueItem();
      return;
    }
    return loadPreviousVideo();
  }

  bool _shouldKeepScreenOn(bool playing) {
    final item = ref.read(playBackModel.select((value) => value?.item));
    return playing && item is! AudioModel;
  }

  /// [force] re-applies even when the cached state already matches, since
  /// Android silently clears the keep-screen-on flag while we still think it's set.
  Future<void> _applyWakelock(bool shouldEnable, {bool force = false}) async {
    if (!force && shouldEnable == _wakelockEnabled) return;
    _wakelockEnabled = shouldEnable;
    try {
      if (shouldEnable) {
        await WakelockPlus.enable();
      } else {
        await WakelockPlus.disable();
      }
    } catch (e) {
      // Sans service d'inhibition de veille (DBus ScreenSaver absent, par
      // ex. Hyprland sans hypridle), la lecture continue sans wakelock.
      log('Wakelock unavailable: $e');
    }
  }

  Future<void> reassertWakelock() async =>
      _applyWakelock(_shouldKeepScreenOn(_player?.lastState.playing ?? false), force: true);

  @override
  Future<void> pause() async {
    if (_isStopped) return;
    final model = ref.read(playBackModel);
    if (model == null || !(_player?.lastState.playing == true)) return;
    await _player?.pause();
    if (_isStopped) return;
    final position = titlePosition;
    playbackState.add(playbackState.value.copyWith(
      playing: false,
      updatePosition: position,
      controls: [MediaControl.play],
    ));
    unawaited(_applyWakelock(false));
    final playerState = _player;
    if (playerState != null) {
      await _updatePositionWithRetry(model, unseenPosition(model) ?? position, false);
      if (_isStopped) return;
      await _refreshMediaControls(model: model, playing: false);
    }
    return super.pause();
  }

  @override
  Future<void> play() async {
    // Une touche média pendant l'ouverture : le titre partira de lui-même.
    if (_loading && _isStopped) return;
    _loading = false;
    final playBackItem = ref.read(playBackModel.select((value) => value?.item));
    if (playBackItem is AudioModel) {
      _isStopped = false;
    }
    unawaited(_applyWakelock(_shouldKeepScreenOn(true)));

    await _player?.play();
    if (_isStopped) return;

    // Kinos : sa vraie position ; celle de la fiche date de son ouverture.
    final model = ref.read(playBackModel);
    final currentPosition = model == null || model.isAudioPlayback
        ? await model?.startDuration()
        : unseenPosition(model) ?? titlePosition;
    if (_isStopped) return;
    if (_isNewPlayback || !playbackState.value.playing) {
      _isNewPlayback = false;
      await ref.read(playBackModel)?.playbackStarted(currentPosition ?? Duration.zero, ref);
    }
    if (playBackItem == null) return;

    final playbackModel = ref.read(playBackModel);
    if (playbackModel != null) {
      await _refreshMediaControls(model: playbackModel, playing: true);
    }

    return super.play();
  }

  Future<void> _refreshMediaControls({PlaybackModel? model, required bool playing}) async {
    if (_isStopped) return;
    if (!ref.read(clientSettingsProvider).enableMediaKeys) return;
    final playbackModel = model ?? ref.read(playBackModel);
    if (playbackModel == null) return;

    final playBackItem = playbackModel.item;
    final poster =
        playBackItem.images?.primary ?? (playBackItem is ItemStreamModel ? playBackItem.parentImages?.primary : null);
    final currentPosition =
        awaitedStart ?? _player?.lastState.position ?? await playbackModel.startDuration() ?? Duration.zero;
    if (_isStopped) return;

    windowSMTCSetup(playBackItem, currentPosition, playing);

    final hasNextVideo = ref.read(playBackModel.select((value) => value?.nextVideo != null));
    final hasPreviousVideo = ref.read(playBackModel.select((value) => value?.previousVideo != null));

    final queue = playbackModel.queue;
    final currentQueueIndex = queue.indexWhere((entry) => entry.id == playbackModel.item.id);
    final hasAudioQueue = queue.length > 1;
    final hasNextAudio = hasAudioQueue && (currentQueueIndex >= 0 ? currentQueueIndex < queue.length - 1 : true);
    final hasPreviousAudio = _isAudioQueueMode || (hasAudioQueue && (currentQueueIndex > 0 || currentQueueIndex == -1));

    final canSkipNext = hasNextVideo || hasNextAudio;
    final canSkipPrevious = hasPreviousVideo || hasPreviousAudio;

    final isMusic = playBackItem is AudioModel;

    final album = playBackItem is AudioModel ? playBackItem.album : null;
    final artist = playBackItem is AudioModel ? playBackItem.artistModel?.name : null;

    mediaItem.add(MediaItem(
      id: playBackItem.id,
      album: album,
      artist: artist,
      title: playBackItem.title,
      genre: playBackItem.overview.genres.join(', '),
      rating: Rating.newHeartRating(playBackItem.userData.isFavourite),
      duration: playBackItem.overview.runTime ?? const Duration(seconds: 0),
      artUri: poster != null ? _imageDataToUri(poster.path) : null,
    ));
    playbackState.add(PlaybackState(
      playing: playing,
      updatePosition: currentPosition,
      bufferedPosition: _player?.lastState.buffer ?? playbackState.value.bufferedPosition,
      controls: [
        if (playing) MediaControl.pause else MediaControl.play,
        if (canSkipNext) MediaControl.skipToNext,
        if (canSkipPrevious) MediaControl.skipToPrevious,
      ],
      systemActions: {
        if (canSkipNext) MediaAction.skipToNext,
        if (canSkipPrevious) MediaAction.skipToPrevious,
        MediaAction.seek,
        if (!isMusic) MediaAction.fastForward,
        MediaAction.setSpeed,
        if (!isMusic) MediaAction.rewind,
      },
      processingState:
          (_player?.lastState.buffering ?? false) ? AudioProcessingState.buffering : AudioProcessingState.ready,
    ));
  }

  Future<void> windowSMTCSetup(ItemBaseModel playBackItem, Duration currentPosition, bool playing) async {
    final mainContext = ref.read(localizationContextProvider);
    final poster =
        playBackItem.images?.primary ?? (playBackItem is ItemStreamModel ? playBackItem.parentImages?.primary : null);

    //Windows setup
    smtc?.updateMetadata(MusicMetadata(
      title: playBackItem.title,
      artist: mainContext != null ? playBackItem.label(mainContext.localized) : null,
      thumbnail: poster != null ? _imageDataToUri(poster.path).toString() : null,
    ));
    smtc?.updateTimeline(
      PlaybackTimeline(
        startTimeMs: 0,
        endTimeMs: (playBackItem.overview.runTime ?? const Duration(seconds: 0)).inMilliseconds,
        positionMs: currentPosition.inMilliseconds,
        minSeekTimeMs: 0,
        maxSeekTimeMs: (playBackItem.overview.runTime ?? const Duration(seconds: 0)).inMilliseconds,
      ),
    );

    smtc?.enableSmtc();
    smtc?.setPlaybackStatus(playing ? PlaybackStatus.playing : PlaybackStatus.paused);
  }

  /// [settle] laisse passer le dernier rapport de position avant celui de
  /// l'arrêt ; la fermeture de Kinos n'en a pas le temps. [forNextTitle] :
  /// un titre attend cet arrêt pour s'ouvrir (cf. [beginLoad]).
  @override
  Future<void> stop({Duration settle = const Duration(seconds: 1), bool forNextTitle = false}) {
    if (!forNextTitle) {
      _playRequest++;
      _leaveTitle();
    }
    if (_stopping case final pending?) return pending;
    if (_isStopped && !_loading) return Future.value();
    return _stopping = _stopNow(settle).then<void>((ended) async {
      if (ended) await super.stop();
    }).whenComplete(() => _stopping = null);
  }

  /// Faux si rien n'était ouvert.
  Future<bool> _stopNow(Duration settle) async {
    // Jamais parti : sa position, zéro, effacerait la reprise sur le serveur.
    final played = !_loading;
    _loading = false;
    _isStopped = true;

    if (_player is LibMPV) {
      (_player as LibMPV).setMusicPlaybackMode(false);
    }

    smtc?.setPlaybackStatus(PlaybackStatus.stopped);
    smtc?.clearMetadata();
    smtc?.disableSmtc();
    mediaItem.value = null;
    playbackState.add(
      playbackState.value.copyWith(
        playing: false,
        processingState: AudioProcessingState.completed,
        controls: [],
      ),
    );

    final playbackModel = ref.read(playBackModel);
    if (playbackModel == null && played) return false;

    ref.read(mediaPlaybackProvider.notifier).update((state) => state.copyWith(state: VideoPlayerState.disposed));
    unawaited(_applyWakelock(false));

    _player?.stop();
    ref.read(windowTitleProvider.notifier).setPlayTitle(null);

    final position = _player?.lastState.position ?? Duration.zero;
    final totalDuration = _player?.lastState.duration;
    // Quitté avant la première image : zéro effacerait la reprise.
    final resume = playbackModel == null ? null : unseenPosition(playbackModel);
    // Gardé pour une piste changée pendant l'arrêt (cf. [titlePosition]).
    _awaitedStart = titlePosition;

    try {
      if (playbackModel != null && played) {
        // Small delay so we don't post right after playback/progress update
        await Future.delayed(settle);

        if (resume != null) {
          // Rien n'a été regardé : pas de séance. La durée n'est pas connue
          // non plus, et à zéro le titre passerait pour vu en entier.
          ref.read(viewingRecorderProvider).forget(playbackModel.item.id);
          await playbackModel.playbackStopped(resume, null, ref);
        } else {
          await playbackModel.playbackStopped(position, totalDuration, ref);
        }
      }
    } finally {
      ref.read(playBackModel.notifier).update((_) => null);

      ref.read(mediaPlaybackProvider.notifier).update((state) => state.copyWith(position: Duration.zero));

      // Même si le rapport a échoué : le film suivant s'ouvrirait en musique.
      if (_isAudioQueueMode) {
        _isAudioQueueMode = false;
        _playlistIndexSub?.cancel();
        _playlistIndexSub = null;
        _prefetchBuffer?.invalidate();
        _prefetchBuffer = null;
        _mpvPlaylistItems = [];
        _mpvPlaylistCurrentIndex = 0;
        _syncingPlaylist = false;
        _syncPlaylistPending = false;
        await _restorePreviousPlayer();
      }
    }

    return true;
  }

  Future<void> playOrPause() async {
    await _player?.playOrPause();
    if (_isStopped) return;
    final playing = _player?.lastState.playing ?? false;

    final position = _player?.lastState.position ?? Duration.zero;
    playbackState.add(playbackState.value.copyWith(
      playing: playing,
      updatePosition: titlePosition,
      controls: [playing ? MediaControl.pause : MediaControl.play],
    ));

    unawaited(_applyWakelock(_shouldKeepScreenOn(playing)));

    final playerState = _player;
    if (playerState != null) {
      ref.read(mediaPlaybackProvider.notifier).update((state) => state.copyWith(position: position));

      final model = ref.read(playBackModel);
      if (model != null) {
        await _updatePositionWithRetry(model, unseenPosition(model) ?? position, playerState.lastState.playing);
        if (_isStopped) return;
        await _refreshMediaControls(model: model, playing: playing);
      }
    }
  }

  Uri _imageDataToUri(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return Uri.parse(path);
    }
    return Uri.file(path);
  }

  bool _isMpvPlaylistInSync() {
    final playbackModel = ref.read(playBackModel);
    if (playbackModel == null) return false;
    if (_mpvPlaylistItems.isEmpty) return false;
    if (_mpvPlaylistCurrentIndex < 0 || _mpvPlaylistCurrentIndex >= _mpvPlaylistItems.length) return false;
    return _mpvPlaylistItems[_mpvPlaylistCurrentIndex].id == playbackModel.item.id;
  }

  Future<int> setAudioTrack(AudioStreamModel? model, PlaybackModel playbackModel) async =>
      await _player?.setAudioTrack(model, playbackModel) ?? -1;

  Future<int> setSubtitleTrack(SubStreamModel? model, PlaybackModel playbackModel) async {
    final request = _playRequest;
    final index = await _player?.setSubtitleTrack(model, playbackModel) ?? -1;
    // Kinos : un autre titre l'a remplacé, son décalage n'est pas pour lui.
    if (superseded(request)) return index;
    // Kinos : chaque piste a son décalage (cf. subtitle_delay.dart).
    final timing = await ref
        .read(subtitleDelayProvider.notifier)
        .restore(playbackModel.item, model ?? playbackModel.defaultSubStream);
    if (!superseded(request)) await setSubtitleTiming(timing);
    return index;
  }

  Future<void> setSubtitleTiming(SubtitleTiming timing) async {
    await _player?.setSubtitleSpeed(timing.speed);
    await _player?.setSubtitleDelay(timing.delay);
  }

  Future<void> setVolume(double volume) async {
    //Do not set volume on Android/iOS since we use the system volume for that.
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      _player?.setVolume(100);
      return;
    }
    return _player?.setVolume(volume);
  }

  @override
  Future<void> seek(Duration position) {
    _awaitedStart = _isStopped || awaitedStart != null ? position : null;
    _player?.seek(position);
    if (_player?.lastState.playing == false) {
      ref.read(mediaPlaybackProvider.notifier).update((state) => state.copyWith(position: position));
    }
    return super.seek(position);
  }

  @override
  Future<void> setSpeed(double speed) {
    _player?.setSpeed(speed);
    return super.setSpeed(speed);
  }

  //Native player calls
  @override
  Future<void> loadNextVideo() async {
    final nextVideo = ref.read(playBackModel.select((value) => value?.nextVideo));
    final buffering = ref.read(mediaPlaybackProvider.select((value) => value.buffering));
    if (nextVideo != null && !buffering) ref.read(playbackModelHelper).loadNewVideo(nextVideo);
  }

  @override
  Future<void> loadPreviousVideo() async {
    final previousVideo = ref.read(playBackModel.select((value) => value?.previousVideo));
    final buffering = ref.read(mediaPlaybackProvider.select((value) => value.buffering));
    if (previousVideo != null && !buffering) ref.read(playbackModelHelper).loadNewVideo(previousVideo);
  }

  @override
  void onStop() => stop();

  @override
  void swapAudioTrack(int value) async {
    final playbackModel = ref.read(playBackModel);
    if (playbackModel == null) return;
    await ref.read(playbackModelHelper).applyChange(playbackModel,
        (model) => model.setAudio(model.audioStreams?.firstWhere((element) => element.index == value), this));
  }

  @override
  void swapSubtitleTrack(int value) async {
    final playbackModel = ref.read(playBackModel);
    if (playbackModel == null) return;
    await ref.read(playbackModelHelper).applyChange(playbackModel,
        (model) => model.setSubtitle(model.subStreams?.firstWhere((element) => element.index == value), this));
  }

  @override
  Future<void> loadProgram(GuideChannel selection) async {
    final channelId = selection.channelId;
    final model = await ref.read(liveTvProvider.notifier).fetchDashboard();
    final channel = model.channels.firstWhereOrNull((c) => c.id == channelId);
    if (channel != null) {
      await ref.read(playbackModelHelper).loadTVChannel(channel);
    }
  }

  @override
  Future<List<GuideProgram>> fetchProgramsForChannel(String channelId) async {
    final channel =
        (await ref.read(jellyApiProvider).usersUserIdItemsItemIdGet(itemId: channelId)).body as ChannelModel;

    final programs = await ref.read(liveTvProvider.notifier).fetchProgramsForChannel(channel);

    final context = ref.read(localizationContextProvider);

    return programs
        .map((p) => GuideProgram(
              id: p.id,
              channelId: channelId,
              name: p.name,
              startMs: p.startDate.millisecondsSinceEpoch,
              endMs: p.endDate.millisecondsSinceEpoch,
              primaryPoster: p.images?.primary?.path,
              overview: p.overview,
              subTitle: context != null ? p.subLabel(context.localized) : null,
            ))
        .toList();
  }

  Future<Uint8List?> takeScreenshot() {
    final player = _player;

    if (player == null) {
      return Future.value(null);
    }

    return player.takeScreenshot();
  }
}
