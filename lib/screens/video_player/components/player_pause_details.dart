import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/items/chapters_model.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/screens/video_player/components/player_motion.dart';
import 'package:kinos/screens/video_player/components/video_quality_badge.dart';
import 'package:kinos/theme/app_theme.dart';

/// En pause : l'image s'assombrit, et le synopsis, le chapitre et le détail
/// technique se posent au-dessus de la barre. Après un temps seulement, pour
/// laisser relire un sous-titre ou regarder une image.
class PlayerPauseDetails extends ConsumerStatefulWidget {
  const PlayerPauseDetails({required this.paused, super.key});
  final bool paused;

  @override
  ConsumerState<PlayerPauseDetails> createState() => _PlayerPauseDetailsState();
}

class _PlayerPauseDetailsState extends ConsumerState<PlayerPauseDetails> {
  Timer? _delay;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(covariant PlayerPauseDetails oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paused != widget.paused) _update();
  }

  void _update() {
    _delay?.cancel();
    if (!widget.paused) {
      _visible = false;
      return;
    }
    _delay = Timer(AppPlayerStyle.pauseDelay, () {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playback = ref.watch(playBackModel);
    final window = MediaQuery.sizeOf(context);
    const needed = AppPlayerStyle.pauseMinWindow;
    if (playback == null ||
        window.width < needed.width ||
        window.height < needed.height) {
      return const SizedBox.shrink();
    }
    final summary = playback.item.overview.summary.trim();
    final chapter = ref.watch(mediaPlaybackProvider.select((value) =>
        playback.chapters?.getChapterFromDuration(value.position)?.name));
    final streams = playback.mediaStreams;
    final details = [
      chapter,
      playback.label(context),
      playerHdrBadgeLabel(streams?.displayProfile, streams?.resolution),
    ].nonNulls.where((part) => part.isNotEmpty).join(' · ');
    final text = Theme.of(context).textTheme;
    final ink = AppColors.textPrimary;
    return IgnorePointer(
      child: PlayerControlsMotion(
        visible: _visible,
        hiddenOffset: Offset.zero,
        child: ColoredBox(
          color: AppColors.scrim.withValues(alpha: AppPlayerStyle.pauseDim),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: Padding(
              padding: const EdgeInsets.only(
                  left: AppSpacing.xxl,
                  bottom: AppPlayerStyle.pauseBottomInset),
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: AppPlayerStyle.pauseWidth),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (summary.isNotEmpty) ...[
                      Text(summary,
                          maxLines: 5,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyLarge?.copyWith(color: ink)),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    Text(details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodyMedium
                            ?.copyWith(color: ink.withValues(alpha: .75))),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
