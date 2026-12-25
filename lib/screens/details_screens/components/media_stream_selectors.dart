import 'package:flutter/material.dart';
import 'package:kinos/widgets/shared/glass_button.dart';

import 'package:collection/collection.dart';

import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/labeled_selector.dart';
import 'package:kinos/widgets/shared/track_label.dart';

/// Version, piste audio et sous-titres : un bouton de verre chacun
/// ([LabeledSelector]), sur la ligne des boutons d'une fiche.
class MediaStreamSelectors extends StatelessWidget {
  final MediaStreamsModel mediaStream;
  final ValueChanged<MediaStreamsModel> onChanged;
  final VoidCallback? onSearchSubtitles;

  const MediaStreamSelectors({
    required this.mediaStream,
    required this.onChanged,
    this.onSearchSubtitles,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final selectors = <Widget>[
      if (mediaStream.versionStreams.length > 1)
        LabeledSelector(
          pill: true,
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
          pill: true,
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
      if (mediaStream.subStreams.isNotEmpty)
        LabeledSelector(
          pill: true,
          label: context.localized.subtitle,
          value: formatSubtitleTrackLabel(
                  context, mediaStream.currentSubStream ?? SubStreamModel.no())
              .primary,
          options: [SubStreamModel.no(), ...mediaStream.subStreams]
              .mapIndexed((index, e) {
            final selected =
                (mediaStream.currentSubStream ?? SubStreamModel.no()) == e;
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
      if (onSearchSubtitles case final search?)
        FocusRing(
            borderRadius: AppMaterial.pill,
            onActivate: search,
            child: ExcludeFocus(
                child: DecoratedBox(
                    decoration: trackPillGround(context),
                    child: IconButton.outlined(
                        style: glassIconButtonStyle,
                        tooltip: 'Rechercher des sous-titres',
                        onPressed: search,
                        icon: const GlassInk(
                            child: Icon(Icons.search_rounded)))))),
    ];

    if (selectors.isEmpty) return const SizedBox.shrink();

    // L'écart avec les boutons au-dessus, seulement s'il y a une piste.
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Wrap(
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: selectors,
      ),
    );
  }
}
