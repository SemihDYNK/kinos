import 'package:kinos/screens/video_player/components/player_motion.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/providers/incognito_mode_provider.dart';
import 'package:kinos/ratings/end_rating.dart';
import 'package:kinos/screens/video_player/components/player_end_rating.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/media_playback_model.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/models/settings/video_player_settings.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/screens/shared/default_title_bar.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/kinos_image.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/navigation_scaffold/components/shared/player_bar_shared.dart';
import 'package:kinos/widgets/shared/progress_floating_button.dart';

/// Le compte à rebours avant la lecture de la suite.
const _countdown = Duration(seconds: 30);

class VideoPlayerNextWrapper extends ConsumerStatefulWidget {
  final Widget video;
  final Widget controls;
  final List<Widget> overlays;
  const VideoPlayerNextWrapper({
    required this.video,
    required this.controls,
    this.overlays = const [],
    super.key,
  });

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _VideoPlayerNextWrapperState();
}

class _VideoPlayerNextWrapperState
    extends ConsumerState<VideoPlayerNextWrapper> {
  bool show = false;
  bool showOverwrite = false;
  late RestartableTimerController timerController = RestartableTimerController(
      _countdown, const Duration(milliseconds: 33),
      onTimeout: onTimeOut);

  void onTimeOut() {
    timerController.cancel();
    if (showOverwrite == true) return;
    final nextUp = ref.read(playBackModel.select((value) => value?.nextVideo));
    if (nextUp != null) {
      ref.read(playbackModelHelper).loadNewVideo(nextUp);
    }
    hideNextUp();
  }

  void showNextScreen(MediaPlaybackModel model) {
    final nextUp = ref.read(playBackModel.select((value) => value?.nextVideo));
    if (nextUp == null && _rated(ref.read) == null) return;
    if (show) return;
    if (showOverwrite) return;
    if (!model.playing) return;
    if (model.buffering) return;

    setState(() {
      show = true;
      if (nextUp != null) {
        timerController.reset();
        timerController.play();
      }
    });
  }

  /// Le titre à noter à la fin ; rien en incognito, qui ne garde pas trace.
  ItemBaseModel? _rated(T Function<T>(ProviderListenable<T>) read) {
    final item = read(playBackModel.select((value) => value?.item));
    return ratableAtEnd(item) && !read(incognitoProvider) ? item : null;
  }

  /// Choisir sa note suspend le compte à rebours.
  void _hold(bool held) {
    if (!show || ref.read(playBackModel)?.nextVideo == null) return;
    held ? timerController.cancel() : timerController.play();
  }

  void determineShow(MediaPlaybackModel model) {
    final playerState =
        ref.watch(mediaPlaybackProvider.select((value) => value.state));
    if (playerState != VideoPlayerState.fullScreen) {
      showOverwrite = false;
      show = false;
      return;
    }

    final nextType = ref.read(
        videoPlayerSettingsProvider.select((value) => value.nextVideoType));
    // « Suite automatique » coupée ne concerne que la suite : la fin d'un
    // film propose toujours sa note.
    final hasNext = ref.read(playBackModel)?.nextVideo != null;
    if (nextType == AutoNextType.off && hasNext ||
        model.duration < const Duration(seconds: 40)) {
      showOverwrite = false;
      show = false;
      return;
    }

    final credits = ref.read(playBackModel)?.mediaSegments?.outro;

    if (nextType == AutoNextType.static || credits == null) {
      if ((model.duration - model.position).abs() <
          const Duration(seconds: 32)) {
        showNextScreen(model);
        return;
      }
    } else {
      final maxTime = ref.read(userProvider
          .select((value) => value?.serverConfiguration?.maxResumePct ?? 90));
      final resumeDuration = model.duration * (maxTime / 100);
      final timeLeft = model.duration - credits.end;
      if (credits.end > resumeDuration &&
          timeLeft < const Duration(seconds: 30)) {
        if (model.position >= credits.start) {
          showNextScreen(model);
          return;
        }
      } else if ((model.duration - model.position).abs() <
          const Duration(seconds: 32)) {
        showNextScreen(model);
        return;
      }
    }
    setState(() {
      show = false;
      showOverwrite = false;
      timerController.cancel();
    });
  }

  void hideNextUp() {
    timerController.cancel();
    setState(() {
      show = false;
      showOverwrite = true;
    });
  }

  @override
  void dispose() {
    timerController.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animSpeed =
        AppMotion.enabled(context) ? AppDurations.selection : Duration.zero;
    final nextUp = ref.watch(playBackModel.select((value) => value?.nextVideo));
    final rated = _rated(ref.watch);

    ref.listen(mediaPlaybackProvider, (previous, next) => determineShow(next));
    return Stack(
      children: [
        // La vidéo reste en plein cadre : les génériques passent, la tuile
        // se pose par-dessus.
        Hero(tag: videoPlayerHeroTag, child: widget.video),
        PlayerControlsMotion(visible: !show, child: widget.controls),
        if (nextUp != null || rated != null)
          Align(
            alignment: Alignment.bottomRight,
            child: PlayerControlsMotion(
              visible: show,
              hiddenOffset: const Offset(AppSpacing.lg, 0),
              child: Padding(
                padding: MediaQuery.paddingOf(context)
                    .add(const EdgeInsets.all(AppSpacing.xl)),
                child: nextUp != null
                    ? NextUpTile(
                        item: nextUp,
                        ended: rated,
                        onHold: _hold,
                        controller: timerController,
                        active: show,
                        onPlay: onTimeOut,
                        onStay: hideNextUp,
                      )
                    : EndTile(
                        item: rated!,
                        active: show,
                        // Le lecteur se ferme lui-même (cf. son PopScope).
                        onQuit: () => Navigator.of(context).maybePop(),
                        onStay: hideNextUp,
                      ),
              ),
            ),
          ),
        if (AdaptiveLayout.of(context).isDesktop)
          IgnorePointer(
            ignoring: !show,
            child: AnimatedOpacity(
              duration: animSpeed,
              opacity: show ? 1 : 0,
              child: const Align(
                alignment: Alignment.topRight,
                child: DefaultTitleBar(shade: false),
              ),
            ),
          ),
      ],
    );
  }
}

/// La suite, en une tuile de verre : sa vignette, son titre, et le choix de
/// la lancer tout de suite ou de rester sur les génériques. Le bouton se
/// remplit pendant le compte à rebours.
class NextUpTile extends StatelessWidget {
  const NextUpTile({
    required this.item,
    required this.controller,
    required this.active,
    required this.onPlay,
    required this.onStay,
    this.ended,
    this.onHold,
    super.key,
  });

  final ItemBaseModel item;

  /// Le titre qui se termine, à noter ; null pour ne pas le proposer.
  final ItemBaseModel? ended;
  final ValueChanged<bool>? onHold;
  final RestartableTimerController controller;
  final bool active;
  final VoidCallback onPlay;
  final VoidCallback onStay;

  ImageData? get _still => item is EpisodeModel
      ? item.images?.primary ?? item.images?.thumb
      : item.getPosters?.thumb ??
          item.images?.backDrop?.firstOrNull ??
          item.images?.primary;

  @override
  Widget build(BuildContext context) {
    final runTime = item.overview.runTime;
    // Un film porte déjà son titre : le repère « S1 · É2 » n'est que pour un épisode.
    final label = item is EpisodeModel ? item.label(context.localized) : null;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): onStay,
      },
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: AppPlayerLayout.nextTileWidth),
        child: FrostedSurface(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                        child: Text(context.localized.nextUp,
                            style: AppTypography.meta)),
                    StreamBuilder<Duration>(
                      stream: controller.timeLeft,
                      initialData: _countdown,
                      builder: (context, snapshot) => Text(
                        'dans ${((snapshot.data ?? _countdown).inMilliseconds / 1000).ceil()} s',
                        style: AppTypography.meta,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: AppRadii.controlBorder,
                      child: SizedBox(
                        width: AppPlayerLayout.nextThumbWidth,
                        child: AspectRatio(
                          aspectRatio: AppMedia.resumeAspectRatio,
                          child: KinosImage(image: _still),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (label != null)
                            Text(label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.meta),
                          Text(item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.sectionTitle),
                          if (runTime != null)
                            Text('${runTime.inMinutes} min',
                                style: AppTypography.meta),
                        ],
                      ),
                    ),
                  ],
                ),
                if (ended case final ended?) ...[
                  const SizedBox(height: AppSpacing.sm),
                  PlayerEndRating(
                      key: ValueKey(ended.id),
                      item: ended,
                      onHold: onHold ?? (_) {}),
                ],
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          FilledButton.icon(
                            autofocus: active,
                            onPressed: onPlay,
                            icon: const Icon(IconsaxPlusBold.play),
                            label: const Text('Lire maintenant'),
                          ),
                          Positioned.fill(
                            child: IgnorePointer(
                              child: ClipRRect(
                                borderRadius: AppMaterial.pill,
                                child: StreamBuilder<Duration>(
                                  stream: controller.timeLeft,
                                  initialData: _countdown,
                                  builder: (context, snapshot) {
                                    final left = (snapshot.data ?? _countdown)
                                            .inMilliseconds /
                                        _countdown.inMilliseconds;
                                    return Align(
                                      alignment: Alignment.centerRight,
                                      child: FractionallySizedBox(
                                        widthFactor: left.clamp(0.0, 1.0),
                                        child: const ColoredBox(
                                            color: Color(0x1F000000),
                                            child: SizedBox.expand()),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    OutlinedButton(
                        onPressed: onStay, child: const Text('Rester ici')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// La fin d'un film, ou d'un dernier épisode : la note, puis quitter ou rester
/// sur le générique.
class EndTile extends StatelessWidget {
  const EndTile({
    required this.item,
    required this.active,
    required this.onQuit,
    required this.onStay,
    super.key,
  });

  final ItemBaseModel item;
  final bool active;
  final VoidCallback onQuit;
  final VoidCallback onStay;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): onStay,
        },
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: AppPlayerLayout.nextTileWidth),
          child: FrostedSurface(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            item is EpisodeModel
                                ? 'Fin de l’épisode'
                                : 'Fin du film',
                            style: AppTypography.meta),
                        Text(item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.sectionTitle),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  PlayerEndRating(
                      key: ValueKey(item.id),
                      item: item,
                      autofocus: active,
                      onHold: (_) {}),
                  const SizedBox(height: AppSpacing.md),
                  Row(children: [
                    Expanded(
                        child: FilledButton(
                            onPressed: onQuit, child: const Text('Quitter'))),
                    const SizedBox(width: AppSpacing.xs),
                    OutlinedButton(
                        onPressed: onStay, child: const Text('Rester ici')),
                  ]),
                ],
              ),
            ),
          ),
        ),
      );
}
