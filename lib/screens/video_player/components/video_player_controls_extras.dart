import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/pill_face.dart';
import 'package:flutter/material.dart';

import 'package:kinos/models/items/media_segments_model.dart';
import 'package:kinos/screens/video_player/components/player_motion.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/util/localization_helper.dart';

class SkipSegmentButton extends StatefulWidget {
  final MediaSegment? segment;
  final SegmentSkip? skipType;
  final SegmentVisibility visibility;
  final VoidCallback pressedSkip;
  const SkipSegmentButton({
    required this.segment,
    this.skipType,
    required this.visibility,
    required this.pressedSkip,
    super.key,
  });

  @override
  State<SkipSegmentButton> createState() => _SkipSegmentButtonState();
}

class _SkipSegmentButtonState extends State<SkipSegmentButton> {
  MediaSegment? _lastSegment;
  bool _pressed = false;

  void _activate() {
    if (AppMotion.enabled(context)) setState(() => _pressed = true);
    widget.pressedSkip();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.segment != null) _lastSegment = widget.segment;
    final segment = _lastSegment;
    final visible = widget.segment != null &&
        widget.skipType != SegmentSkip.none &&
        widget.visibility != SegmentVisibility.hidden;
    final duration =
        AppMotion.enabled(context) ? AppDurations.hover : Duration.zero;
    return PlayerControlsMotion(
      visible: visible,
      hiddenOffset: const Offset(AppSpacing.lg, 0),
      child: AnimatedOpacity(
        duration: duration,
        opacity: widget.visibility == SegmentVisibility.partially
            ? AppPlayerStyle.segmentPartialOpacity
            : 1,
        child: AnimatedScale(
          duration: duration,
          curve: AppMotion.easeOut,
          scale: _pressed ? AppMotion.posterActionScale : 1,
          onEnd: () {
            if (mounted && _pressed) setState(() => _pressed = false);
          },
          child: segment == null
              ? const SizedBox.shrink()
              : FrostedSurface(
                  borderRadius: AppMaterial.pill,
                  child: FocusRing(
                    borderRadius: AppMaterial.pill,
                    hoverOutline: false,
                    onActivate: _activate,
                    child: _SkipFace(
                      label: context.localized
                          .skipButtonLabel(segment.type.label(context)),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _SkipFace extends StatefulWidget {
  const _SkipFace({required this.label});
  final String label;

  @override
  State<_SkipFace> createState() => _SkipFaceState();
}

class _SkipFaceState extends State<_SkipFace> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Semantics(
          button: true,
          child: PillFace(
            hovered: _hovered,
            idleFill: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md, vertical: AppSpacing.sm),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.xs,
                children: [Text(widget.label), const Icon(AppIcons.next)],
              ),
            ),
          ),
        ),
      );
}
