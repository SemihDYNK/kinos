import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import 'package:async/async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/screens/video_player/components/player_more_menu.dart';
import 'package:kinos/screens/video_player/components/player_motion.dart';
import 'package:kinos/theme/app_theme.dart';

/// La vitesse, dans une petite pastille en haut au centre : loin de
/// l'image et des sous-titres. Elle reste là tant que l'accélération est
/// tenue ([boosting], Espace maintenu) et s'en va dès qu'on relâche ;
/// changée autrement, la vitesse s'affiche une seconde.
class VideoPlayerSpeedIndicator extends ConsumerStatefulWidget {
  const VideoPlayerSpeedIndicator({required this.boosting, super.key});
  final ValueGetter<bool> boosting;

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _VideoPlayerSpeedIndicatorState();
}

class _VideoPlayerSpeedIndicatorState
    extends ConsumerState<VideoPlayerSpeedIndicator> {
  late double _speed = ref.read(playbackRateProvider);
  bool _visible = false;
  bool _held = false;
  late final _timer = RestartableTimer(const Duration(seconds: 1), () {
    if (mounted && !_held) setState(() => _visible = false);
  });

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  void _onSpeed(double speed) {
    final released = _held && !widget.boosting();
    setState(() {
      _held = widget.boosting();
      _visible = !released;
      // Relâchée, la pastille s'efface sur « 2× », sans passer par « 1× ».
      if (!released) _speed = speed;
    });
    if (!_held && !released) _timer.reset();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(playbackRateProvider, (_, next) => _onSpeed(next));
    return IgnorePointer(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + AppSpacing.xxl),
          child: PlayerControlsMotion(
            visible: _visible,
            hiddenOffset: const Offset(0, -AppSpacing.xs),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: AppPlayerStyle.controlSurface,
                borderRadius: AppMaterial.pill,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: AppSpacing.xs,
                  children: [
                    Text(
                      playerSpeedLabel(_speed),
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: AppColors.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (_speed > 1)
                      const Icon(CupertinoIcons.forward_fill,
                          size: AppPlayerStyle.speedIconSize,
                          color: AppColors.textPrimary),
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
