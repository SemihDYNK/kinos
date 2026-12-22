import 'package:flutter/material.dart';
import 'package:kinos/widgets/shared/glass_button.dart';

import 'package:collection/collection.dart';

import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/labeled_selector.dart';
import 'package:kinos/widgets/shared/track_label.dart';

/// Sélecteurs de version, piste audio et sous-titres — [LabeledSelector],
/// jamais une pastille remplie (cf. CLAUDE.md, pas de couleur d'accent
/// décorative).
class MediaStreamSelectors extends StatelessWidget {
  final MediaStreamsModel mediaStream;
  final ValueChanged<MediaStreamsModel> onChanged;
  final VoidCallback? onSearchSubtitles;

  /// Un bouton de verre par piste, pour la ligne des boutons d'une série.
  final bool pills;

  const MediaStreamSelectors({
    required this.mediaStream,
    required this.onChanged,
    this.onSearchSubtitles,
    this.pills = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final selectors = <Widget>[
      if (mediaStream.versionStreams.length > 1)
        LabeledSelector(
          pill: pills,
          label: context.localized.version,
          value: mediaStream.currentVersionStream?.name ?? '',
          options: mediaStream.versionStreams
              .map((e) => (
                    label: e.name,
                    selected: e == mediaStream.currentVersionStream,
                    subtitle: null,
                    onSelect: () => onChanged(
                        mediaStream.copyWith(versionStreamIndex: e.index)),
                  ))
              .toList(),
        ),
      if (mediaStream.audioStreams.isNotEmpty)
        LabeledSelector(
          pill: pills,
          label: context.localized.audio(1),
          value: formatAudioTrackLabel(context,
                  mediaStream.currentAudioStream ?? AudioStreamModel.no())
              .primary,
          options: mediaStream.audioStreams.map((e) {
            final selected = mediaStream.currentAudioStream?.index == e.index;
            final info = formatAudioTrackLabel(context, e);
            return (
              label: info.primary,
              selected: selected,
              subtitle: info.secondaryFlags.isEmpty
                  ? null
                  : Text(info.secondaryLine,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: secondaryTextOf(context))),
              onSelect: () => onChanged(
                  mediaStream.copyWith(defaultAudioStreamIndex: e.index)),
            );
          }).toList(),
        ),
      if (mediaStream.subStreams.isNotEmpty || onSearchSubtitles != null)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (mediaStream.subStreams.isNotEmpty)
              LabeledSelector(
                pill: pills,
                label: context.localized.subtitle,
                value: formatSubtitleTrackLabel(context,
                        mediaStream.currentSubStream ?? SubStreamModel.no())
                    .primary,
                options: [SubStreamModel.no(), ...mediaStream.subStreams]
                    .mapIndexed((index, e) {
                  final selected =
                      (mediaStream.currentSubStream ?? SubStreamModel.no()) ==
                          e;
                  final info = formatSubtitleTrackLabel(context, e);
                  return (
                    label: info.primary,
                    selected: selected,
                    subtitle: info.secondaryFlags.isEmpty
                        ? null
                        : Text(info.secondaryLine,
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: secondaryTextOf(context))),
                    onSelect: () => onChanged(
                        mediaStream.copyWith(defaultSubStreamIndex: e.index)),
                  );
                }).toList(),
              ),
            if (onSearchSubtitles != null)
              IconButton(
                tooltip: 'Rechercher des sous-titres',
                onPressed: onSearchSubtitles,
                icon: const Icon(Icons.search_rounded),
              ),
          ],
        ),
    ];

    if (selectors.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: pills ? AppSpacing.xs : AppSpacing.lg,
      runSpacing: AppSpacing.sm,
      children: selectors,
    );
  }
}
