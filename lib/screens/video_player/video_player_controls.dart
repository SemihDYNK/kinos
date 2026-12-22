import 'package:kinos/plex/plex_access.dart';
import 'package:kinos/screens/video_player/components/pointer_clicks.dart';
import 'package:kinos/screens/video_player/components/active_skip_segment.dart';
import 'package:kinos/screens/video_player/components/player_glyphs.dart';
import 'package:kinos/screens/video_player/components/player_motion.dart';
import 'package:kinos/screens/video_player/components/player_more_menu.dart';
import 'package:kinos/screens/video_player/components/player_subtitle_menu.dart';
import 'package:kinos/screens/video_player/components/player_pause_details.dart';
import 'package:kinos/screens/video_player/components/player_veil.dart';
import 'package:kinos/theme/app_icons.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:async/async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:volume_controller/volume_controller.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/media_segments_model.dart';
import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/models/media_playback_model.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/models/settings/video_player_settings.dart';
import 'package:kinos/providers/arguments_provider.dart';
import 'package:kinos/providers/pip_provider.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/screens/shared/default_title_bar.dart';
import 'package:kinos/screens/shared/media/components/item_logo.dart';
import 'package:kinos/screens/video_player/components/video_playback_information.dart';
import 'package:kinos/screens/video_player/components/video_player_brightness_indicator.dart';
import 'package:kinos/screens/video_player/components/video_player_controls_extras.dart';
import 'package:kinos/screens/video_player/components/video_player_options_sheet.dart';
import 'package:kinos/screens/video_player/components/video_player_quality_controls.dart';
import 'package:kinos/screens/video_player/components/video_player_screenshot_indicator.dart';
import 'package:kinos/screens/video_player/components/video_player_seek_indicator.dart';
import 'package:kinos/screens/video_player/components/video_player_speed_indicator.dart';
import 'package:kinos/screens/video_player/components/video_player_volume_indicator.dart';
import 'package:kinos/screens/video_player/components/video_progress_bar.dart';
import 'package:kinos/screens/video_player/components/video_volume_slider.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/bitrate_helper.dart';
import 'package:kinos/util/duration_extensions.dart';
import 'package:kinos/util/humanize_duration.dart';
import 'package:kinos/util/input_handler.dart';
import 'package:kinos/util/list_padding.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/string_extensions.dart';
import 'package:kinos/widgets/full_screen_helpers/full_screen_wrapper.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';
import 'package:kinos/widgets/shared/track_label.dart';
import 'package:kinos/wrappers/pip_manager.dart';

class DesktopControls extends ConsumerStatefulWidget {
  const DesktopControls({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _DesktopControlsState();
}

class _DesktopControlsState extends ConsumerState<DesktopControls> {
  final GlobalKey _bottomControlsKey = GlobalKey();

  late final initInputDevice = AdaptiveLayout.inputDeviceOf(context);

  // 3s d'inactivité, pas 5 — refonte du langage visuel du lecteur.
  late RestartableTimer timer = RestartableTimer(
    const Duration(seconds: 3),
    () => mounted ? toggleOverlay(value: false) : null,
  );

  // Un popover ancré par section (audio, sous-titres, « Plus ») — desktop uniquement. AnchoredPopover gère lui-même le
  // positionnement, la fermeture (clic extérieur/Échap) et le retour du
  // focus au déclencheur ; ces contrôleurs ne servent qu'à ouvrir le bon
  // popover depuis un raccourci clavier (S, A) plutôt que depuis le clic
  // sur le bouton lui-même.
  final _audioPopover = AnchoredPopoverController();
  final _subtitlesPopover = AnchoredPopoverController();
  final _morePopover = AnchoredPopoverController();

  // Le mouvement de chaque bouton, joué au clic comme au raccourci.
  final _pulses = {
    for (final glyph in PlayerGlyph.values) glyph: PlayerGlyphPulse()
  };

  // Barre de progression desktop — ~3px au repos, ~5px au survol/focus ;
  // poignée invisible au repos, visible seulement au survol/glissement/
  // focus. La zone cliquable (SizedBox englobant, ci-dessous) reste
  // large : c'est l'apparence qui s'affine, pas la cible.
  bool _progressHovering = false;
  bool _progressFocused = false;
  final _progressFocusNode = FocusNode(debugLabel: 'VideoProgressBar');

  double? previousVolume;

  bool showOverlay = true;
  bool wasPlaying = false;
  SystemUiMode? _currentSystemUiMode;

  bool _speedBoostActive = false;
  double? _originalSpeed;

  /// Rend la vitesse d'avant l'accélération. Gardé tout prêt : `ref` ne
  /// répond plus dans [dispose], et une erreur là empêcherait de fermer toute
  /// la page du lecteur.
  void Function(double speed)? _setSpeed;
  Timer? _spaceHoldTimer;

  /// La vitesse à lire sur la barre, seule à l'écran, un temps après chaque
  /// changement : l'accélération continue sans elle.
  String? _speedMark;
  Timer? _speedMarkTimer;

  /// `mounted` reste vrai pendant [dispose], où l'accélération est rendue.
  bool _closing = false;
  late final PointerClicks _clicks = PointerClicks(
    onClick: () => ref.read(videoPlayerProvider).playOrPause(),
    onDoubleClick: () => fullScreenHelper.toggleFullScreen(ref),
  );

  Offset? _doubleTapPosition;

  final SeekIndicatorController _seekController = SeekIndicatorController();

  late final double topPadding = MediaQuery.of(context).viewPadding.top;
  late final double bottomPadding = MediaQuery.of(context).viewPadding.bottom;

  String? _vDragSide;
  double? _vDragStartValue;
  double? _vDragLastValue;

  int? _lastSelectedSubtitleIndex;

  @override
  void initState() {
    super.initState();
    timer.reset();
    _lastSelectedSubtitleIndex = null;
  }

  @override
  void dispose() {
    _spaceHoldTimer?.cancel();
    _closing = true;
    _speedMarkTimer?.cancel();
    _clicks.dispose();
    final setSpeed = _setSpeed;
    final speed = _originalSpeed;
    if (_speedBoostActive && setSpeed != null && speed != null) {
      scheduleMicrotask(() => setSpeed(speed));
    }
    timer.cancel();
    _progressFocusNode.dispose();
    for (final pulse in _pulses.values) {
      pulse.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isInPip = ref.watch(pipStateProvider).asData?.value ?? false;
    final player = ref.watch(videoPlayerProvider);
    if (isInPip) {
      // Keep only the subtitle widget so it's captured in the PiP frame.
      final pipSubtitleWidget =
          player.subtitleWidget(false, controlsKey: _bottomControlsKey);
      return Stack(
        children: [
          if (pipSubtitleWidget != null)
            Positioned.fill(child: pipSubtitleWidget),
        ],
      );
    }
    final subtitleWidget =
        player.subtitleWidget(showOverlay, controlsKey: _bottomControlsKey);
    final isDesktop = AdaptiveLayout.of(context).isDesktop || kIsWeb;
    final speedBoostEnabled = ref.watch(
        videoPlayerSettingsProvider.select((value) => value.enableSpeedBoost));

    ref.listen(playbackRateProvider, (_, speed) => _onSpeed(speed));

    return Theme(
      data: Theme.of(context).copyWith(
        iconButtonTheme: IconButtonThemeData(
            style: Theme.of(context).iconButtonTheme.style?.copyWith(
                  backgroundColor:
                      const WidgetStatePropertyAll(Colors.transparent),
                  shape: const WidgetStatePropertyAll(RoundedRectangleBorder(
                      borderRadius: AppRadii.controlBorder)),
                )),
      ),
      child: Listener(
        onPointerSignal: setVolume,
        child: InputHandler(
          autoFocus: true,
          keyMap: ref.watch(videoPlayerSettingsProvider
              .select((value) => value.currentShortcuts)),
          keyMapResult: _onKey,
          onKeyEvent: isDesktop && speedBoostEnabled
              ? (node, event) {
                  if (event.logicalKey == LogicalKeyboardKey.space) {
                    return _handleSpacebarEvent(event);
                  }
                  return KeyEventResult.ignored;
                }
              : null,
          child: PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, result) {
              if (!didPop) {
                closePlayer();
              }
            },
            child: MouseRegion(
              cursor: showOverlay
                  ? SystemMouseCursors.basic
                  : SystemMouseCursors.none,
              onExit: (event) => toggleOverlay(value: false),
              onEnter: (event) => toggleOverlay(value: true),
              onHover: AdaptiveLayout.of(context).isDesktop || kIsWeb
                  ? (event) => toggleOverlay(value: true)
                  : null,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: initInputDevice == InputDevice.pointer
                          ? null
                          : () => toggleOverlay(),
                      onDoubleTapDown: initInputDevice == InputDevice.touch
                          ? _handleDoubleTapDown
                          : null,
                      onDoubleTap: initInputDevice == InputDevice.pointer
                          ? null
                          : _handleDoubleTapSeek,
                      onLongPressStart: initInputDevice == InputDevice.touch
                          ? _handleLongPressStart
                          : null,
                      onLongPressEnd: initInputDevice == InputDevice.touch
                          ? _handleLongPressEnd
                          : null,
                      onVerticalDragStart: initInputDevice == InputDevice.touch
                          ? _handleVerticalDragStart
                          : null,
                      onVerticalDragUpdate: initInputDevice == InputDevice.touch
                          ? _handleVerticalDragUpdate
                          : null,
                      onVerticalDragEnd: initInputDevice == InputDevice.touch
                          ? _handleVerticalDragEnd
                          : null,
                      //better play/pause handling on Desktop (works with dragging on click)
                      onHorizontalDragDown:
                          initInputDevice == InputDevice.pointer
                              ? (details) => _clicks.press()
                              : null,
                    ),
                  ),
                  if (subtitleWidget != null) subtitleWidget,
                  if (AdaptiveLayout.of(context).isDesktop)
                    Consumer(builder: (context, ref, child) {
                      final playing = ref.watch(mediaPlaybackProvider
                          .select((value) => value.playing));
                      final buffering = ref.watch(mediaPlaybackProvider
                          .select((value) => value.buffering));
                      return Stack(fit: StackFit.expand, children: [
                        PlayerPauseDetails(paused: !playing && !buffering),
                        PlayerBufferingIndicator(
                            buffering: buffering,
                            slowHint: ref.watch(slowConnectionHintProvider)),
                      ]);
                    }),
                  if (isDesktop) ...[
                    Positioned.fill(
                        child: PlayerVeil(
                            top: showOverlay,
                            bottom: showOverlay || _speedMark != null)),
                    Column(children: [
                      PlayerControlsMotion(
                          visible: showOverlay, child: desktopTopBar(context)),
                      const Spacer(),
                      desktopBottomBar(context),
                    ]),
                  ] else
                    PlayerControlsMotion(
                      visible: showOverlay,
                      child: Column(
                        children: [
                          topButtons(context),
                          const Spacer(),
                          bottomButtons(context),
                        ],
                      ),
                    ),
                  VideoPlayerSeekIndicator(
                      controller: _seekController, handleKeyboard: false),
                  const VideoPlayerVolumeIndicator(),
                  const VideoPlayerBrightnessIndicator(),
                  if (!isDesktop)
                    VideoPlayerSpeedIndicator(
                        boosting: () => _speedBoostActive),
                  const VideoPlayerScreenshotIndicator(),
                  Consumer(
                    builder: (context, ref, child) {
                      final playback = ref.watch(playBackModel);
                      final timing = ref.watch(mediaPlaybackProvider
                          .select((value) => (value.position, value.duration)));
                      final position = timing.$1;
                      final skippedSegments = ref.watch(mediaPlaybackProvider
                          .select((value) => value.skippedSegments));
                      final segment = activeSkipSegment(
                        serverSegments: playback?.mediaSegments,
                        chapters: playback?.chapters,
                        position: position,
                        duration: timing.$2,
                      );
                      SegmentVisibility forceShow =
                          segment?.visibility(position, force: showOverlay) ??
                              SegmentVisibility.hidden;
                      final segmentSkipType = ref.watch(
                          videoPlayerSettingsProvider.select((value) =>
                              value.segmentSkipSettings[segment?.type]));

                      final segmentId = segment != null
                          ? '${segment.type.name}_${segment.start.inMilliseconds}'
                          : null;
                      final wasSkipped = segmentId != null &&
                          skippedSegments.contains(segmentId);

                      final autoSkip = forceShow != SegmentVisibility.hidden &&
                          (segmentSkipType == SegmentSkip.skip ||
                              (segmentSkipType == SegmentSkip.skipOnce &&
                                  !wasSkipped)) &&
                          player.lastState?.buffering == false;

                      if (autoSkip) {
                        skipToSegmentEnd(segment, segmentId);
                      }
                      return Stack(
                        children: [
                          Align(
                            alignment: AlignmentDirectional.bottomEnd,
                            child: Padding(
                              padding: EdgeInsetsDirectional.only(
                                end: AppSpacing.lg,
                                bottom: MediaQuery.paddingOf(context).bottom +
                                    AppPlayerStyle.segmentBottomInset,
                              ),
                              child: SkipSegmentButton(
                                segment: segment,
                                skipType: segmentSkipType,
                                visibility: forceShow,
                                pressedSkip: () =>
                                    skipToSegmentEnd(segment, null),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget topButtons(BuildContext context) {
    final currentItem = ref.watch(playBackModel.select((value) => value?.item));
    final maxHeight = 150
        .clamp(
            50,
            (MediaQuery.sizeOf(context).height * 0.25)
                .clamp(51, double.maxFinite))
        .toDouble();
    return Container(
      decoration: BoxDecoration(
          gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.black.withValues(alpha: 0.8),
          Colors.black.withValues(alpha: 0),
        ],
      )),
      child: Padding(
        padding: MediaQuery.paddingOf(context).copyWith(bottom: 0, top: 0),
        child: Container(
          alignment: Alignment.topCenter,
          child: Column(
            children: [
              const Align(
                alignment: Alignment.topCenter,
                child: DefaultTitleBar(),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  spacing: 16,
                  mainAxisSize: MainAxisSize.max,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    IconButton(
                      onPressed: () => minimizePlayer(context),
                      icon: const Icon(
                        IconsaxPlusLinear.arrow_down_1,
                        size: 24,
                      ),
                    ),
                    if (currentItem != null)
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: maxHeight,
                                ),
                                child: ItemLogo(
                                  item: currentItem,
                                  imageAlignment: Alignment.topLeft,
                                  textStyle:
                                      Theme.of(context).textTheme.headlineLarge,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (initInputDevice == InputDevice.touch)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Tooltip(
                            message: context.localized.stop,
                            child: IconButton(
                                onPressed: () => closePlayer(),
                                icon: const Icon(
                                    IconsaxPlusLinear.close_square))),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Voile haut desktop : le logo du film ou de la série (son titre, sans
  /// logo), une ligne dessous, et à droite réduire et arrêter. Garde
  /// [DefaultTitleBar] (chrome de fenêtre Linux : réduire/agrandir/
  /// fermer, zone de déplacement — cf. window_manager, à ne pas perdre).
  Widget desktopTopBar(BuildContext context) {
    final currentItem = ref.watch(playBackModel.select((value) => value?.item));

    return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const DefaultTitleBar(shade: false),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpacing.xxl, 0, AppSpacing.xl, AppSpacing.xl),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: currentItem == null
                      ? const SizedBox.shrink()
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: AppPlayerStyle.logoHeight,
                              child: Align(
                                alignment: Alignment.bottomLeft,
                                child: ItemLogo(
                                  item: currentItem,
                                  imageAlignment: Alignment.bottomLeft,
                                  textStyle: Theme.of(context)
                                      .textTheme
                                      .headlineLarge
                                      ?.copyWith(
                                          height: 1,
                                          color: AppColors.textPrimary),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            _PlayerMetaLine(item: currentItem),
                          ],
                        ),
                ),
                const SizedBox(width: AppSpacing.md),
                _glyphButton(
                  PlayerGlyph.minimize,
                  tooltip: 'Réduire',
                  onPressed: () => minimizePlayer(context),
                ),
                _glyphButton(
                  PlayerGlyph.close,
                  tooltip:
                      _tooltipFor(context.localized.stop, VideoHotKeys.exit),
                  onPressed: closePlayer,
                ),
              ],
            ),
          ),
        ],
    );
  }

  /// Bas de l'écran desktop — barre de progression pleine largeur en tête,
  /// puis une rangée de contrôles alignée à gauche (disposition au
  /// pouce, pas centrée) : transport, puis sous-titres/audio/réglages.
  /// Volume et plein écran à droite. Raccourcis visibles en dessous, pas
  /// seulement dans les infobulles.
  Widget desktopBottomBar(BuildContext context) {
    return Consumer(builder: (context, ref, child) {
      final mediaPlayback = ref.watch(mediaPlaybackProvider);
      final playing = mediaPlayback.playing;

      return Padding(
          padding: EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.xl,
              AppSpacing.xl,
              MediaQuery.paddingOf(context).bottom + AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PlayerControlsMotion(
                visible: showOverlay || _speedMark != null,
                child: Row(
                children: [
                  // La barre s'aligne sur le logo ; les boutons portent déjà
                  // leur propre marge.
                  const SizedBox(width: AppSpacing.md),
                  _timeLabel(mediaPlayback.position.readAbleDuration),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: MouseRegion(
                onEnter: (_) => setState(() => _progressHovering = true),
                onExit: (_) => setState(() => _progressHovering = false),
                child: Listener(
                  // `Listener`, pas `GestureDetector` : la barre elle-même
                  // reconnaît déjà tap/glissement en interne — un second
                  // détecteur de geste au-dessus lui disputerait l'arène
                  // gestuelle. `Listener` reçoit l'évènement brut sans
                  // entrer en concurrence.
                  onPointerDown: (_) => _progressFocusNode.requestFocus(),
                  child: Focus(
                    focusNode: _progressFocusNode,
                    onFocusChange: (focused) =>
                        setState(() => _progressFocused = focused),
                    onKeyEvent: (node, event) {
                      if (event is! KeyDownEvent) return KeyEventResult.ignored;
                      switch (event.logicalKey) {
                        case LogicalKeyboardKey.arrowLeft:
                          seekBack(ref, seconds: 5);
                          return KeyEventResult.handled;
                        case LogicalKeyboardKey.arrowRight:
                          seekForward(ref, seconds: 5);
                          return KeyEventResult.handled;
                        default:
                          return KeyEventResult.ignored;
                      }
                    },
                    // La zone cliquable (SizedBox) reste large — c'est le
                    // SliderTheme ci-dessous qui affine l'apparence du
                    // trait peint, pas la cible.
                    child: SliderTheme(
                      data: SliderThemeData(
                        trackHeight:
                            _progressHovering || _progressFocused ? 5 : 3,
                      ),
                      child: SizedBox(
                        height: 20,
                        child: VideoProgressBar(
                          wasPlayingChanged: (value) => wasPlaying = value,
                          wasPlaying: wasPlaying,
                          duration: mediaPlayback.duration,
                          position: mediaPlayback.position,
                          buffer: mediaPlayback.buffer,
                          buffering: mediaPlayback.buffering,
                          timerReset: () => timer.reset(),
                          handleVisible: _progressHovering || _progressFocused,
                          hideHandleAtRest: true,
                          speed: _speedMark,
                          onPositionChanged: (position) =>
                              ref.read(videoPlayerProvider).seek(position),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  _timeLabel(
                      '-${(mediaPlayback.duration - mediaPlayback.position).readAbleDuration}'),
                  const SizedBox(width: AppSpacing.md),
                ],
              )),
              const SizedBox(height: AppSpacing.sm),
              // Le transport à gauche, là où l'œil revient ; les options,
              // le son et la fenêtre à droite. Les options rétrécissent
              // (FittedBox) avant que le transport ne bouge.
              PlayerControlsMotion(
                visible: showOverlay,
                child: Row(
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: AppSpacing.xxs,
                    children: [
                      _desktopEpisodeButton(previous: true),
                      _desktopChapterButton(next: false),
                      _glyphButton(
                        PlayerGlyph.back10,
                        tooltip:
                            _tooltipFor('Reculer de 10 s', VideoHotKeys.seekBack),
                        onPressed: () => seekBack(ref, seconds: 10),
                      ),
                      _glyphButton(
                        PlayerGlyph.play,
                        active: playing,
                        size: AppPlayerStyle.playIconSize,
                        tooltip: _tooltipFor(
                            context.localized.playPause, VideoHotKeys.playPause),
                        onPressed: () =>
                            ref.read(videoPlayerProvider).playOrPause(),
                      ),
                      _glyphButton(
                        PlayerGlyph.forward10,
                        tooltip: _tooltipFor(
                            'Avancer de 10 s', VideoHotKeys.seekForward),
                        onPressed: () => seekForward(ref, seconds: 10),
                      ),
                      _desktopChapterButton(next: true),
                      _desktopEpisodeButton(previous: false),
                    ],
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: AppSpacing.xxs,
                          children: [
                            _desktopSubtitleButton(),
                            _desktopPopoverButton(
                              glyph: PlayerGlyph.audio,
                              tooltip: _tooltipFor(
                                  'Audio', VideoHotKeys.openAudioPanel),
                              controller: _audioPopover,
                              optionsBuilder: _audioOptions,
                            ),
                            _desktopMoreButton(),
                            const SizedBox(width: AppSpacing.md),
                            VideoVolumeSlider(
                              compact: true,
                              onChanged: () => resetTimer(),
                            ),
                            _desktopFullScreenButton(mediaPlayback.fullScreen),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              )),
            ],
          ),
      );
    });
  }

  Widget _timeLabel(String text) => Text(
        text,
        maxLines: 1,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AppColors.textPrimary,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      );

  /// Épisode précédent ou suivant : absent quand il n'y en a pas (un
  /// film), plutôt qu'un bouton grisé.
  Widget _desktopEpisodeButton({required bool previous}) {
    return Consumer(builder: (context, ref, _) {
      final video = ref.watch(playBackModel.select(
          (value) => previous ? value?.previousVideo : value?.nextVideo));
      if (video == null) return const SizedBox.shrink();
      final action = previous
          ? loadPreviousVideo(ref, video: video)
          : loadNextVideo(ref, video: video);
      final label = previous ? 'Épisode précédent' : 'Épisode suivant';
      return _glyphButton(
        previous ? PlayerGlyph.episodePrevious : PlayerGlyph.episodeNext,
        tooltip: _tooltipFor(
            '$label · ${video.detailedName(context.localized) ?? video.name}',
            previous ? VideoHotKeys.prevVideo : VideoHotKeys.nextVideo),
        onPressed: action ?? () {},
      );
    });
  }

  /// Chapitre précédent ou suivant, quand le titre en a plusieurs.
  Widget _desktopChapterButton({required bool next}) {
    return Consumer(builder: (context, ref, _) {
      final count = ref.watch(
          playBackModel.select((value) => value?.chapters?.length ?? 0));
      if (count < 2) return const SizedBox.shrink();
      return _glyphButton(
        next ? PlayerGlyph.chapterNext : PlayerGlyph.chapterPrevious,
        tooltip: next
            ? _tooltipFor(
                context.localized.nextChapter, VideoHotKeys.nextChapter)
            : _tooltipFor(
                context.localized.prevChapter, VideoHotKeys.prevChapter),
        onPressed: () => _changeChapter(next: next),
      );
    });
  }

  void _changeChapter({required bool next}) {
    final settings = ref.read(videoPlayerSettingsProvider.notifier);
    next ? settings.nextChapter() : settings.prevChapter();
    resetTimer();
  }

  String _tooltipFor(String label, VideoHotKeys key) {
    final combo = ref
        .read(
            videoPlayerSettingsProvider.select((v) => v.currentShortcuts[key]))
        ?.label;
    return combo == null || combo.isEmpty ? label : '$label ($combo)';
  }

  /// Un bouton animé du lecteur. Les sauts jouent leur mouvement depuis
  /// [_seek], que le clavier appelle aussi.
  Widget _glyphButton(
    PlayerGlyph glyph, {
    required String tooltip,
    required VoidCallback? onPressed,
    bool active = false,
    String? label,
    double size = AppPlayerStyle.iconSize,
  }) {
    final pulse = _pulses[glyph]!;
    final seeks =
        glyph == PlayerGlyph.back10 || glyph == PlayerGlyph.forward10;
    // L'état lecture ou plein écran change de lui-même l'icône.
    final stateful =
        glyph == PlayerGlyph.play || glyph == PlayerGlyph.fullscreen;
    return PlayerGlyphButton(
      tooltip: tooltip,
      onPressed: onPressed == null
          ? null
          : () {
              if (!seeks && !stateful) pulse.fire();
              onPressed();
            },
      icon: PlayerGlyphIcon(glyph,
          active: active, label: label, pulse: pulse, size: size),
    );
  }

  Widget _desktopFullScreenButton(bool fullScreen) {
    if (ref.watch(argumentsStateProvider.select((value) => value.htpcMode))) {
      return const SizedBox.shrink();
    }
    return _glyphButton(
      PlayerGlyph.fullscreen,
      active: fullScreen,
      tooltip:
          _tooltipFor(context.localized.fullScreen, VideoHotKeys.fullScreen),
      onPressed: () => fullScreenHelper.toggleFullScreen(ref),
    );
  }

  BoxConstraints get _menuConstraints => BoxConstraints.tightFor(
          width: AppPlayerStyle.menuWidth)
      .copyWith(
          maxHeight: math.min(AppPlayerStyle.menuMaxHeight,
              MediaQuery.sizeOf(context).height * .7));

  /// Image, vitesse et qualité, derrière les trois points ; une vitesse
  /// autre que 1× s'affiche à leur place.
  Widget _desktopMoreButton() {
    return Consumer(builder: (context, ref, _) {
      final speed = ref.watch(playbackRateProvider);
      return AnchoredPopover(
        constraints: _menuConstraints,
        gap: AppPlayerLayout.menuGap,
        controller: _morePopover,
        alignEnd: true,
        onOpenChanged: _onPopoverChanged,
        popoverBuilder: (context, close) => PlayerMoreMenu(
          close: close,
          onQuality: _selectQuality,
        ),
        child: _glyphButton(
          PlayerGlyph.more,
          tooltip: 'Image, vitesse et qualité',
          label: (speed - 1).abs() < .001 ? null : playerSpeedLabel(speed),
          onPressed: _morePopover.toggle,
        ),
      );
    });
  }

  Widget _desktopSubtitleButton() => AnchoredPopover(
        constraints: _menuConstraints,
        gap: AppPlayerLayout.menuGap,
        controller: _subtitlesPopover,
        onOpenChanged: _onPopoverChanged,
        popoverBuilder: (context, close) => PlayerSubtitleMenu(
          close: close,
          onTrack: _selectSubtitle,
        ),
        child: _glyphButton(
          PlayerGlyph.subtitles,
          active: ref.watch(playBackModel.select((value) =>
              (value?.mediaStreams?.defaultSubStreamIndex ?? -1) != -1)),
          tooltip: _tooltipFor('Sous-titres', VideoHotKeys.toggleSubtitles),
          onPressed: _subtitlesPopover.toggle,
        ),
      );

  // Le popover est un OverlayPortal posé au-dessus de tout, y compris le
  // voile — sans ça, il resterait affiché flottant, sans plus rien pour
  // l'ancrer visuellement, une fois le voile estompé par inactivité.
  void _onPopoverChanged(bool open) =>
      open ? toggleOverlay(value: true) : resetTimer();

  /// Bouton de barre ouvrant un [AnchoredPopover] ancré sur lui : Audio et
  /// Sous-titres, jamais le panneau latéral qu'ils remplacent.
  Widget _desktopPopoverButton({
    required PlayerGlyph glyph,
    required String tooltip,
    required AnchoredPopoverController controller,
    required List<PopoverOption> Function() optionsBuilder,
    bool active = false,
  }) {
    return AnchoredPopover(
      constraints: _menuConstraints,
        gap: AppPlayerLayout.menuGap,
      controller: controller,
      onOpenChanged: _onPopoverChanged,
      popoverBuilder: (context, close) => PopoverOptionList(
        options: optionsBuilder(),
        onSelected: close,
      ),
      child: _glyphButton(
        glyph,
        active: active,
        tooltip: tooltip,
        onPressed: controller.toggle,
      ),
    );
  }

  Future<void> _selectAudio(AudioStreamModel stream) async {
    final playbackModel = ref.read(playBackModel);
    if (playbackModel == null) return;
    final player = ref.read(videoPlayerProvider);
    final newModel = await playbackModel.setAudio(stream, player);
    ref.read(playBackModel.notifier).update((state) => newModel);
    if (newModel != null) {
      await ref.read(playbackModelHelper).shouldReload(newModel);
    }
  }

  Future<void> _selectSubtitle(SubStreamModel stream) async {
    final playbackModel = ref.read(playBackModel);
    if (playbackModel == null) return;
    final player = ref.read(videoPlayerProvider);
    final newModel = await playbackModel.setSubtitle(stream, player);
    ref.read(playBackModel.notifier).update((state) => newModel);
    if (newModel != null) {
      await ref.read(playbackModelHelper).shouldReload(newModel);
    }
  }

  Future<void> _selectQuality(
      Map<Bitrate, bool> options, Bitrate chosen) async {
    final playbackModel = ref.read(playBackModel);
    final newModel = await playbackModel?.setQualityOption(
      options.map((key, value) => MapEntry(key, key == chosen)),
    );
    ref.read(playBackModel.notifier).update((state) => newModel);
    if (newModel != null) {
      await ref.read(playbackModelHelper).shouldReload(newModel);
    }
  }

  List<PopoverOption> _audioOptions() {
    // watch, pas read : la liste doit se rafraîchir si elle change
    // pendant que le popover est ouvert (ex. piste par défaut arrivée
    // après coup) — sûr ici, appelé uniquement pendant la construction
    // (popoverBuilder n'est invoqué que popover ouvert).
    final playbackModel = ref.watch(playBackModel);
    final currentIndex = playbackModel?.mediaStreams?.defaultAudioStreamIndex;
    final streams = playbackModel?.audioStreams ?? const [];
    return streams
        .map((stream) => PopoverOption(
              content: TrackLabelText(
                info: formatAudioTrackLabel(context, stream),
                selected: stream.index == currentIndex,
              ),
              selected: stream.index == currentIndex,
              onSelect: () => _selectAudio(stream),
            ))
        .toList();
  }

  Widget bottomButtons(BuildContext context) {
    return Consumer(builder: (context, ref, child) {
      final playing =
          ref.watch(mediaPlaybackProvider.select((state) => state.playing));
      final bitRateOptions =
          ref.watch(playBackModel.select((value) => value?.bitRateOptions));
      return Container(
        key: _bottomControlsKey,
        decoration: BoxDecoration(
            gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            Colors.black.withValues(alpha: 0.8),
            Colors.black.withValues(alpha: 0),
          ],
        )),
        child: Padding(
          padding: MediaQuery.paddingOf(context).add(
            const EdgeInsets.symmetric(horizontal: 16).copyWith(bottom: 12),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Consumer(
                  builder: (context, ref, child) {
                    final mediaPlayback = ref.watch(mediaPlaybackProvider);
                    return progressBar(mediaPlayback);
                  },
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    flex: 2,
                    child: Row(
                      children: <Widget>[
                        IconButton(
                            onPressed: () => showVideoPlayerOptions(
                                context, () => minimizePlayer(context)),
                            icon: const Icon(IconsaxPlusLinear.more)),
                        if (pipPlatformSupported &&
                            MediaQuery.orientationOf(context) ==
                                Orientation.landscape)
                          IconButton(
                            tooltip: context.localized.pictureInPictureTitle,
                            onPressed: () async {
                              final ok =
                                  await ref.read(pipManagerProvider).enter();
                              if (!ok && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                      content: Text(context.localized
                                          .pictureInPictureNotSupported)),
                                );
                              }
                            },
                            icon: const Icon(IconsaxPlusLinear.screenmirroring),
                          ),
                        if (AdaptiveLayout.layoutOf(context) ==
                            ViewSize.tablet) ...[
                          IconButton(
                            onPressed: () => showSubSelection(context),
                            icon: const Icon(AppIcons.subtitles),
                          ),
                          IconButton(
                            onPressed: () => showAudioSelection(context),
                            icon: const Icon(AppIcons.audio),
                          ),
                        ],
                        if (AdaptiveLayout.layoutOf(context) >=
                            ViewSize.desktop) ...[
                          Flexible(
                            child: ElevatedButton.icon(
                              onPressed: () => showSubSelection(context),
                              icon: const Icon(AppIcons.subtitles),
                              label: Text(
                                ref.watch(playBackModel.select((value) {
                                      final language = value?.mediaStreams
                                          ?.currentSubStream?.language;
                                      return language?.isEmpty == true
                                          ? context.localized.off
                                          : language;
                                    }))?.capitalize() ??
                                    "",
                                maxLines: 1,
                              ),
                            ),
                          ),
                          Flexible(
                            child: ElevatedButton.icon(
                              onPressed: () => showAudioSelection(context),
                              icon: const Icon(AppIcons.audio),
                              label: Text(
                                ref.watch(playBackModel.select((value) {
                                      final language = value?.mediaStreams
                                          ?.currentAudioStream?.language;
                                      return language?.isEmpty == true
                                          ? context.localized.off
                                          : language;
                                    }))?.capitalize() ??
                                    "",
                                maxLines: 1,
                              ),
                            ),
                          )
                        ],
                      ].addInBetween(const SizedBox(
                        width: 4,
                      )),
                    ),
                  ),
                  previousButton(),
                  seekBackwardButton(ref),
                  IconButton.filledTonal(
                    iconSize: 38,
                    onPressed: () {
                      ref.read(videoPlayerProvider).playOrPause();
                    },
                    icon: Icon(
                      playing ? AppIcons.pause : AppIcons.play,
                    ),
                  ),
                  seekForwardButton(ref),
                  nextVideoButton(),
                  Flexible(
                    flex: 2,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (initInputDevice == InputDevice.pointer ||
                            AdaptiveLayout.of(context).isDesktop)
                          Tooltip(
                            message: context.localized.stop,
                            child: IconButton(
                              onPressed: () => closePlayer(),
                              icon: const Icon(IconsaxPlusLinear.close_square),
                            ),
                          ),
                        const Spacer(),
                        if (AdaptiveLayout.viewSizeOf(context) >=
                                ViewSize.tablet &&
                            ref.read(videoPlayerProvider).hasPlayer) ...{
                          if (bitRateOptions?.isNotEmpty == true)
                            Tooltip(
                              message: context.localized.qualityOptionsTitle,
                              child: IconButton(
                                onPressed: () => openQualityOptions(context),
                                icon: const Icon(AppIcons.speed),
                              ),
                            ),
                        },
                        if ((initInputDevice == InputDevice.pointer ||
                                AdaptiveLayout.of(context).isDesktop) &&
                            AdaptiveLayout.viewSizeOf(context) >
                                ViewSize.phone) ...[
                          VideoVolumeSlider(
                            onChanged: () => resetTimer(),
                          ),
                          const FullScreenButton(),
                        ]
                      ].addInBetween(const SizedBox(width: 8)),
                    ),
                  ),
                ].addInBetween(const SizedBox(width: 6)),
              ),
            ],
          ),
        ),
      );
    });
  }

  Widget progressBar(MediaPlaybackModel mediaPlayback) {
    return Consumer(
      builder: (context, ref, child) {
        final playbackModel = ref.watch(playBackModel);
        final item = playbackModel?.item;
        final List<String?> details = [
          if (AdaptiveLayout.of(context).isDesktop)
            item?.label(context.localized),
          context.localized.endsAt(DateTime.now().add(Duration(
            milliseconds: (mediaPlayback.duration.inMilliseconds -
                    mediaPlayback.position.inMilliseconds) ~/
                ref.read(playbackRateProvider),
          )))
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    details.nonNulls.join(' - '),
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                    maxLines: 2,
                  ),
                ),
                const Spacer(),
                if (playbackModel != null)
                  InkWell(
                    onTap: () => showVideoPlaybackInformation(context),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        child: Text(
                          playbackModel.label(context) ?? "",
                        ),
                      ),
                    ),
                  ),
                if (item != null) ...{
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      child: Text(
                        item.streamModel?.mediaInfoTag ?? "",
                      ),
                    ),
                  ),
                },
              ].addPadding(const EdgeInsets.symmetric(horizontal: 4)),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 25,
              child: VideoProgressBar(
                wasPlayingChanged: (value) => wasPlaying = value,
                wasPlaying: wasPlaying,
                duration: mediaPlayback.duration,
                position: mediaPlayback.position,
                buffer: mediaPlayback.buffer,
                buffering: mediaPlayback.buffering,
                timerReset: () => timer.reset(),
                onPositionChanged: (position) =>
                    ref.read(videoPlayerProvider).seek(position),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mediaPlayback.position.readAbleDuration,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                Text(
                  "-${(mediaPlayback.duration - mediaPlayback.position).readAbleDuration}",
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  /// `iconSize` : 30 par défaut (comportement historique, layout
  /// tactile inchangé — aucun de ses appels ne passe ce paramètre) ;
  /// `desktopBottomBar` passe 32 pour rejoindre la taille commune des
  /// icônes secondaires du transport.
  Widget previousButton({double iconSize = 30}) {
    return Consumer(
      builder: (context, ref, child) {
        final previousVideo =
            ref.watch(playBackModel.select((value) => value?.previousVideo));
        return Tooltip(
          message: previousVideo?.detailedName(context.localized) ?? "",
          textAlign: TextAlign.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color:
                Theme.of(context).colorScheme.surface.withValues(alpha: 0.95),
          ),
          textStyle: Theme.of(context).textTheme.labelLarge,
          child: IconButton(
            onPressed: loadPreviousVideo(ref, video: previousVideo),
            iconSize: iconSize,
            icon: const Icon(
              AppIcons.previous,
            ),
          ),
        );
      },
    );
  }

  Function()? loadPreviousVideo(WidgetRef ref, {ItemBaseModel? video}) {
    final previousVideo = video ??
        ref.read(playBackModel.select((value) => value?.previousVideo));
    final buffering =
        ref.read(mediaPlaybackProvider.select((value) => value.buffering));
    return previousVideo != null && !buffering
        ? () => ref.read(playbackModelHelper).loadNewVideo(previousVideo)
        : null;
  }

  /// `iconSize` : cf. [previousButton].
  Widget nextVideoButton({double iconSize = 30}) {
    return Consumer(
      builder: (context, ref, child) {
        final nextVideo =
            ref.watch(playBackModel.select((value) => value?.nextVideo));
        return Tooltip(
          message: nextVideo?.detailedName(context.localized) ?? "",
          textAlign: TextAlign.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color:
                Theme.of(context).colorScheme.surface.withValues(alpha: 0.95),
          ),
          textStyle: Theme.of(context).textTheme.labelLarge,
          child: IconButton(
            onPressed: loadNextVideo(ref, video: nextVideo),
            iconSize: iconSize,
            icon: const Icon(
              AppIcons.next,
            ),
          ),
        );
      },
    );
  }

  Function()? loadNextVideo(WidgetRef ref, {ItemBaseModel? video}) {
    final nextVideo =
        video ?? ref.read(playBackModel.select((value) => value?.nextVideo));
    final buffering =
        ref.read(mediaPlaybackProvider.select((value) => value.buffering));
    return nextVideo != null && !buffering
        ? () => ref.read(playbackModelHelper).loadNewVideo(nextVideo)
        : null;
  }

  Widget seekBackwardButton(WidgetRef ref) {
    final backwardSpeed = ref.read(userProvider.select(
        (value) => value?.userSettings?.skipBackDuration.inSeconds ?? 30));
    return IconButton(
      onPressed: () => seekBack(ref, seconds: backwardSpeed),
      tooltip: "-$backwardSpeed",
      iconSize: 40,
      icon: Stack(
        alignment: Alignment.center,
        children: [
          const Icon(
            IconsaxPlusBroken.refresh,
            size: 45,
          ),
          Transform.translate(
            offset: const Offset(0, 1),
            child: Text(
              "-$backwardSpeed",
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  Widget seekForwardButton(WidgetRef ref) {
    final forwardSpeed = ref.read(userProvider.select(
        (value) => value?.userSettings?.skipForwardDuration.inSeconds ?? 30));
    return IconButton(
      onPressed: () => seekForward(ref, seconds: forwardSpeed),
      tooltip: forwardSpeed.toString(),
      iconSize: 40,
      icon: Stack(
        alignment: Alignment.center,
        children: [
          Transform.flip(
            flipX: true,
            child: const Icon(
              IconsaxPlusBroken.refresh,
              size: 45,
            ),
          ),
          Transform.translate(
            offset: const Offset(0, 1),
            child: Text(
              forwardSpeed.toString(),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  void skipToSegmentEnd(MediaSegment? mediaSegment, String? segmentId) {
    final end = mediaSegment?.end;
    if (end != null) {
      resetTimer();
      ref.read(videoPlayerProvider).seek(end);

      if (segmentId != null) {
        Future(() {
          final currentSkipped =
              ref.read(mediaPlaybackProvider).skippedSegments;
          ref.read(mediaPlaybackProvider.notifier).update(
                (state) => state.copyWith(
                  skippedSegments: {...currentSkipped, segmentId},
                ),
              );
        });
      }
    }
  }

  void seekBack(WidgetRef ref, {int seconds = 15}) {
    _seek(ref, -seconds);
  }

  void seekForward(WidgetRef ref, {int seconds = 15}) {
    _seek(ref, seconds);
  }

  void _seek(WidgetRef ref, int seconds) {
    final mediaPlayback = ref.read(mediaPlaybackProvider);
    resetTimer();
    _seekController.show(seconds);
    _pulses[seconds < 0 ? PlayerGlyph.back10 : PlayerGlyph.forward10]!
        .fire(seconds.abs());
    final newPosition = (mediaPlayback.position.inSeconds + seconds)
        .clamp(0, mediaPlayback.duration.inSeconds);
    ref.read(videoPlayerProvider).seek(Duration(seconds: newPosition));
  }

  void stepBack(WidgetRef ref) {
    _step(ref, -1);
  }

  void stepForward(WidgetRef ref) {
    _step(ref, 1);
  }

  void _step(WidgetRef ref, int frames) {
    final mediaPlayback = ref.read(mediaPlaybackProvider);
    final framerate = ref.read(playBackModel
        .select((value) => value?.mediaStreams?.videoStreams.first.frameRate));
    if (framerate == null || framerate == 0) return;

    final step = ((1000000.0 / framerate) * frames).round();
    resetTimer();
    final newPosition = (mediaPlayback.position.inMicroseconds + step)
        .clamp(0, mediaPlayback.duration.inMicroseconds);
    ref.read(videoPlayerProvider).seek(Duration(microseconds: newPosition));
  }

  void seekBackWithIndicator() {
    _seekController.seekBack();
  }

  void seekForwardWithIndicator() {
    _seekController.seekForward();
  }

  bool get _anyPopoverOpen =>
      _audioPopover.isOpen ||
      _subtitlesPopover.isOpen ||
      _morePopover.isOpen;

  // Reste affiché tant que la lecture est en pause, et tant qu'un
  // popover est ouvert — dans ces deux cas, il n'y a rien à masquer, et
  // masquer quand même laisserait le popover ou les contrôles inatteignables.
  void toggleOverlay({bool? value}) {
    final requested = value ?? !showOverlay;
    final playing = ref.read(mediaPlaybackProvider.select((v) => v.playing));
    final mustStayVisible = !playing || _anyPopoverOpen;
    final desired = mustStayVisible || requested;

    if (showOverlay != desired) {
      setState(() => showOverlay = desired);

      final desiredMode =
          desired ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky;
      if (_currentSystemUiMode != desiredMode) {
        _currentSystemUiMode = desiredMode;
        SystemChrome.setEnabledSystemUIMode(desiredMode, overlays: []);
      }

      SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarDividerColor: Colors.transparent,
      ));
    }

    // Repart à chaque appel plutôt que seulement au changement d'état :
    // un mouvement de souris pendant que le voile est déjà affiché doit
    // quand même repousser l'inactivité de 3s, pas la laisser courir
    // depuis la première apparition du voile.
    if (mustStayVisible) {
      timer.cancel();
    } else {
      resetTimer();
    }
  }

  void minimizePlayer(BuildContext context) {
    clearOverlaySettings();
    ref
        .read(mediaPlaybackProvider.notifier)
        .update((state) => state.copyWith(state: VideoPlayerState.minimized));
    Navigator.of(context).pop();
  }

  void resetTimer() => timer.reset();

  Future<void> closePlayer() async {
    clearOverlaySettings();
    ref.read(videoPlayerProvider).stop();
    Navigator.of(context).pop();
  }

  Future<void> clearOverlaySettings() async {
    toggleOverlay(value: true);
    if (initInputDevice != InputDevice.pointer) {
      ScreenBrightness().resetApplicationScreenBrightness();
    } else {
      disableFullScreen();
    }

    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarIconBrightness: ref.read(clientSettingsProvider
          .select((value) => value.statusBarBrightness(context))),
    ));

    timer.cancel();
  }

  Future<void> disableFullScreen() async {
    resetTimer();
    if (AdaptiveLayout.of(context).isDesktop &&
        defaultTargetPlatform != TargetPlatform.macOS) {
      fullScreenHelper.closeFullScreen(ref);
    }
  }

  void setVolume(PointerEvent event) {
    if (event is PointerScrollEvent) {
      if (event.scrollDelta.dy > 0) {
        ref.read(videoPlayerSettingsProvider.notifier).steppedVolume(-5);
      } else {
        ref.read(videoPlayerSettingsProvider.notifier).steppedVolume(5);
      }
    }
  }

  void _activateSpeedBoost() {
    if (_speedBoostActive) return;

    final settings = ref.read(videoPlayerSettingsProvider);
    if (!settings.enableSpeedBoost) return;

    _originalSpeed = ref.read(playbackRateProvider);
    _speedBoostActive = true;
    // La barre reste seule, sans les boutons ; un geste de souris les ramène.
    if (!_anyPopoverOpen) setState(() => showOverlay = false);
    final player = ref.read(videoPlayerProvider);
    final rate = ref.read(playbackRateProvider.notifier);
    _setSpeed = (speed) {
      player.setSpeed(speed);
      if (rate.mounted) rate.state = speed;
    };
    _setSpeed!(settings.speedBoostRate);
  }

  /// Une vitesse choisie, au clavier ou en tenant Espace, se lit sur la barre
  /// puis s'en va ; relâchée, elle part aussitôt.
  void _onSpeed(double speed) {
    if (_closing) return;
    _speedMarkTimer?.cancel();
    if (!_speedBoostActive && _originalSpeed != null) {
      setState(() => _speedMark = null);
      return;
    }
    setState(() => _speedMark = playerSpeedLabel(speed));
    _speedMarkTimer = Timer(AppPlayerStyle.speedMarkStay, () {
      if (mounted) setState(() => _speedMark = null);
    });
  }

  void _deactivateSpeedBoost() {
    if (!_speedBoostActive) return;

    _speedBoostActive = false;
    if (_originalSpeed != null) {
      _setSpeed?.call(_originalSpeed!);
      _originalSpeed = null;
    }
  }

  // --- Keyboard Speed Boost Handler (Desktop) ---

  KeyEventResult _handleSpacebarEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      _spaceHoldTimer ??= Timer(const Duration(milliseconds: 200), () {
        _spaceHoldTimer = null;
        if (ref.read(mediaPlaybackProvider).playing) _activateSpeedBoost();
      });
      return KeyEventResult.handled;
    } else if (event is KeyRepeatEvent) {
      final isPlaying =
          ref.read(mediaPlaybackProvider.select((value) => value.playing));
      if (isPlaying) {
        _activateSpeedBoost();
      }
      return KeyEventResult.handled;
    } else if (event is KeyUpEvent) {
      _spaceHoldTimer?.cancel();
      _spaceHoldTimer = null;
      if (_speedBoostActive) {
        _deactivateSpeedBoost();
      } else {
        ref.read(videoPlayerProvider).playOrPause();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // --- Touch Gesture Handlers (Mobile) ---

  void _handleDoubleTapDown(TapDownDetails details) {
    final doubleTapSeekEnabled = ref.read(videoPlayerSettingsProvider
        .select((value) => value.enableDoubleTapSeek));
    if (doubleTapSeekEnabled) {
      _doubleTapPosition = details.globalPosition;
    }
  }

  void _handleDoubleTapSeek() {
    final doubleTapSeekEnabled = ref.read(videoPlayerSettingsProvider
        .select((value) => value.enableDoubleTapSeek));
    if (!doubleTapSeekEnabled) return;

    final screenWidth = MediaQuery.sizeOf(context).width;
    final tapX = _doubleTapPosition?.dx ?? screenWidth / 2;
    final zoneThird = screenWidth / 3;

    if (tapX < zoneThird) {
      seekBackWithIndicator();
    } else if (tapX > zoneThird * 2) {
      seekForwardWithIndicator();
    } else {
      ref.read(videoPlayerProvider).playOrPause();
    }
    _doubleTapPosition = null;
  }

  void _handleLongPressStart(LongPressStartDetails details) {
    final settings = ref.read(videoPlayerSettingsProvider);
    final isPlaying =
        ref.read(mediaPlaybackProvider.select((value) => value.playing));
    if (settings.enableSpeedBoost && isPlaying) {
      _activateSpeedBoost();
    }
  }

  void _handleLongPressEnd(LongPressEndDetails details) {
    _deactivateSpeedBoost();
  }

  Future<void> _handleVerticalDragStart(DragStartDetails details) async {
    final settings = ref.read(videoPlayerSettingsProvider);
    if (!settings.enableEdgeGestures) return;

    final size = MediaQuery.sizeOf(context);
    final y = details.localPosition.dy;
    // Safety margin of 10% top/bottom to avoid accidental system gestures (notification tray, home bar)
    if (y < size.height * 0.1 || y > size.height * 0.9) {
      _vDragSide = null;
      return;
    }

    final isLeft = details.localPosition.dx < size.width / 2;
    final isBrightness = settings.reverseEdgeGestures ? !isLeft : isLeft;

    _vDragSide = isBrightness ? 'brightness' : 'volume';

    if (isBrightness) {
      _vDragStartValue = settings.screenBrightness ?? 1.0;
    } else {
      final currentVolume = ({TargetPlatform.android, TargetPlatform.iOS}
              .contains(defaultTargetPlatform))
          ? (await VolumeController.instance.getVolume())
          : settings.volume / 100;
      _vDragStartValue = currentVolume;
    }
    _vDragLastValue = _vDragStartValue;
  }

  void _handleVerticalDragUpdate(DragUpdateDetails details) {
    if (_vDragSide == null || _vDragStartValue == null) return;

    final screenHeight = MediaQuery.sizeOf(context).height;
    // Slide up to increase, down to decrease.
    // details.delta.dy is positive when sliding down.
    final delta = -details.primaryDelta! /
        (screenHeight * 0.7); // 70% of screen height for full range
    final newValue = (_vDragLastValue! + delta).clamp(0.0, 1.0);

    if (newValue == _vDragLastValue) return;
    _vDragLastValue = newValue;

    if (_vDragSide == 'brightness') {
      ref
          .read(videoPlayerSettingsProvider.notifier)
          .setScreenBrightness(newValue);
    } else {
      ref.read(videoPlayerSettingsProvider.notifier).setVolume(newValue * 100);
    }
  }

  void _handleVerticalDragEnd(DragEndDetails details) {
    _vDragSide = null;
    _vDragStartValue = null;
    _vDragLastValue = null;
  }

  void _toggleSubtitles() {
    final playbackModel = ref.read(playBackModel);
    final player = ref.read(videoPlayerProvider);
    final subStreams = playbackModel?.subStreams;

    if (subStreams == null || subStreams.isEmpty) return;

    // Filter out the "off" track (index == -1)
    final availableSubtitles = subStreams.where((s) => s.index != -1).toList();
    if (availableSubtitles.isEmpty) return;

    final currentIndex =
        playbackModel?.mediaStreams?.defaultSubStreamIndex ?? -1;
    if (currentIndex != -1) {
      // Subtitles are ON -> Turn OFF and remember this index
      _lastSelectedSubtitleIndex = currentIndex;
      _setSubtitleTrack(SubStreamModel.no(), playbackModel, player);
    } else {
      // Subtitles are OFF -> Turn ON
      if (_lastSelectedSubtitleIndex != null) {
        // Use the last selected index
        final lastSub = subStreams.firstWhere(
          (s) => s.index == _lastSelectedSubtitleIndex,
          orElse: () => availableSubtitles.first,
        );
        _setSubtitleTrack(lastSub, playbackModel, player);
      } else if (availableSubtitles.length == 1) {
        // If only one subtitle is available, just use it
        _setSubtitleTrack(availableSubtitles.first, playbackModel, player);
      } else {
        // Multiple subtitles and no last selection -> Show selection dialog
        showSubSelection(context).then((_) {
          final newModel = ref.read(playBackModel);
          final selectedIndex = newModel?.mediaStreams?.defaultSubStreamIndex;
          if (selectedIndex != null && selectedIndex != -1) {
            _lastSelectedSubtitleIndex = selectedIndex;
          }
        });
      }
    }
  }

  void _setSubtitleTrack(SubStreamModel subModel, PlaybackModel? playbackModel,
      dynamic player) async {
    if (playbackModel == null) return;
    final newModel = await playbackModel.setSubtitle(subModel, player);
    ref.read(playBackModel.notifier).update((state) => newModel);
    if (newModel != null) {
      await ref.read(playbackModelHelper).shouldReload(newModel);
    }
  }

  bool _onKey(VideoHotKeys value) {
    final playback = ref.read(playBackModel);
    final timing = ref.read(mediaPlaybackProvider);
    final position = timing.position;
    final playing =
        ref.read(mediaPlaybackProvider.select((value) => value.playing));

    final segment = activeSkipSegment(
      serverSegments: playback?.mediaSegments,
      chapters: playback?.chapters,
      position: position,
      duration: timing.duration,
    );

    final volume =
        ref.read(videoPlayerSettingsProvider.select((value) => value.volume));

    switch (value) {
      case VideoHotKeys.playPause:
        if (_speedBoostActive) {
          return false;
        }
        ref.read(videoPlayerProvider).playOrPause();
        return true;
      case VideoHotKeys.volumeUp:
        resetTimer();
        ref.read(videoPlayerSettingsProvider.notifier).steppedVolume(5);
        return true;
      case VideoHotKeys.volumeDown:
        resetTimer();
        ref.read(videoPlayerSettingsProvider.notifier).steppedVolume(-5);
        return true;
      case VideoHotKeys.speedUp:
        resetTimer();
        ref.read(videoPlayerSettingsProvider.notifier).steppedSpeed(0.1);
        return true;
      case VideoHotKeys.speedDown:
        resetTimer();
        ref.read(videoPlayerSettingsProvider.notifier).steppedSpeed(-0.1);
        return true;
      case VideoHotKeys.fullScreen:
        fullScreenHelper.toggleFullScreen(ref);
        return true;
      case VideoHotKeys.skipMediaSegment:
        if (segment != null) {
          skipToSegmentEnd(segment, null);
        }
        return true;
      case VideoHotKeys.exit:
        if (ModalRoute.of(context)?.isCurrent == true) {
          closePlayer();
          return true;
        }
        return false;

      case VideoHotKeys.mute:
        if (volume != 0) {
          previousVolume = volume;
        }
        ref
            .read(videoPlayerSettingsProvider.notifier)
            .setVolume(volume == 0 ? (previousVolume ?? 100) : 0);
        return true;
      case VideoHotKeys.nextVideo:
        _pulses[PlayerGlyph.episodeNext]!.fire();
        loadNextVideo(ref)?.call();
        return true;
      case VideoHotKeys.prevVideo:
        _pulses[PlayerGlyph.episodePrevious]!.fire();
        loadPreviousVideo(ref)?.call();
        return true;
      case VideoHotKeys.nextChapter:
        _pulses[PlayerGlyph.chapterNext]!.fire();
        _changeChapter(next: true);
        return true;
      case VideoHotKeys.prevChapter:
        _pulses[PlayerGlyph.chapterPrevious]!.fire();
        _changeChapter(next: false);
        return true;
      case VideoHotKeys.toggleSubtitles:
        // Desktop : ouvre le popover Sous-titres, comme le bouton de la
        // barre. Ailleurs (pas de popover hors desktop) : bascule
        // rapide sans UI, comportement déjà en place.
        if (AdaptiveLayout.of(context).isDesktop || kIsWeb) {
          _pulses[PlayerGlyph.subtitles]!.fire();
          _subtitlesPopover.toggle();
        } else {
          _toggleSubtitles();
        }
        return true;
      case VideoHotKeys.openAudioPanel:
        if (AdaptiveLayout.of(context).isDesktop || kIsWeb) {
          _pulses[PlayerGlyph.audio]!.fire();
          _audioPopover.toggle();
          return true;
        }
        return false;
      case VideoHotKeys.seekForward:
        // Fixe à 10s, indépendant de la durée de saut configurée pour les
        // boutons à l'écran (cf. seekForwardInstant : même principe).
        seekForward(ref, seconds: 10);
        return true;
      case VideoHotKeys.seekBack:
        seekBack(ref, seconds: 10);
        return true;
      case VideoHotKeys.seekForwardInstant:
        seekForward(ref, seconds: 60);
        return true;
      case VideoHotKeys.seekBackInstant:
        seekBack(ref, seconds: 60);
        return true;
      case VideoHotKeys.stepForward:
        playing
            ? ref.read(videoPlayerProvider).playOrPause()
            : stepForward(ref);
        return true;
      case VideoHotKeys.stepBack:
        playing ? ref.read(videoPlayerProvider).playOrPause() : stepBack(ref);
        return true;
      default:
        return false;
    }
  }
}

/// Sous le logo : l'épisode ou l'année et la durée, puis l'heure de fin.
class _PlayerMetaLine extends ConsumerWidget {
  const _PlayerMetaLine({required this.item});
  final ItemBaseModel item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final speed = ref.watch(playbackRateProvider);
    final localizations = MaterialLocalizations.of(context);
    // Le texte de l'heure, pas la position : la ligne ne se reconstruit
    // qu'une fois par minute.
    final end = ref.watch(mediaPlaybackProvider.select((value) {
      final left = value.duration - value.position;
      if (value.duration <= Duration.zero || left <= Duration.zero) return null;
      return localizations.formatTimeOfDay(TimeOfDay.fromDateTime(
          DateTime.now().add(left * (1 / (speed <= 0 ? 1 : speed)))));
    }));
    final year = item.overview.yearAired ?? item.overview.productionYear;
    final parts = [
      if (item is EpisodeModel)
        item.detailedName(context.localized)
      else ...[year?.toString(), item.overview.runTime?.humanize],
      if (end != null) 'Finit à $end',
    ].nonNulls.where((part) => part.isNotEmpty);
    return Text(
      parts.join(' · '),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context)
          .textTheme
          .bodyMedium
          ?.copyWith(color: AppColors.textPrimary.withValues(alpha: .75)),
    );
  }
}
