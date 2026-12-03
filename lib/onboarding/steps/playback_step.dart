import 'package:flutter/material.dart';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart' as enums;
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart' show CultureDto;
import 'package:kinos/models/settings/video_player_settings.dart';
import 'package:kinos/onboarding/onboarding_steps.dart';
import 'package:kinos/onboarding/onboarding_strings.dart';
import 'package:kinos/onboarding/steps/onboarding_page.dart';
import 'package:kinos/providers/cultures_provider.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/settings/settings_list_tile.dart';
import 'package:kinos/util/bitrate_helper.dart';
import 'package:kinos/util/jellyfin_extension.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/item_actions.dart';

/// Langues, mode des sous-titres, épisode suivant et débit à distance. Les
/// trois premiers vivent sur le serveur : sans configuration lue, leurs
/// lignes sont inertes.
class PlaybackStep extends ConsumerWidget {
  const PlaybackStep({super.key});

  static const _modes = [
    enums.SubtitlePlaybackMode.$default,
    enums.SubtitlePlaybackMode.smart,
    enums.SubtitlePlaybackMode.onlyforced,
    enums.SubtitlePlaybackMode.always,
    enums.SubtitlePlaybackMode.none,
  ];

  /// Une langue préférée : « n'importe laquelle » ou une langue du serveur.
  Widget _language(BuildContext context,
      {required String label,
      required bool ready,
      required String? preference,
      required List<CultureDto> cultures,
      required ValueChanged<String?> onSelect}) {
    final chosen = preference?.trim().toLowerCase() ?? '';
    final any = context.localized.anyLanguage;
    return SettingsListTileEnum(
      label: Text(label),
      current: !ready
          ? OnboardingStrings.unavailable
          : chosen.isEmpty
              ? any
              : cultures
                      .firstWhereOrNull((c) => c.matchesLanguageCode(chosen))
                      ?.displayName ??
                  context.localized.unknown,
      itemBuilder: (context) => [
        if (ready) ...[
          ItemActionButton(
              selected: chosen.isEmpty,
              label: Text(any),
              action: () => onSelect(null)),
          for (final culture in cultures)
            ItemActionButton(
              selected: culture.matchesLanguageCode(chosen),
              label: Text(culture.displayName ??
                  culture.name ??
                  context.localized.unknown),
              action: () => onSelect(
                  culture.threeLetterISOLanguageName?.toLowerCase() ??
                      culture.twoLetterISOLanguageName?.toLowerCase()),
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final configuration =
        ref.watch(userProvider.select((u) => u?.userConfiguration));
    final user = ref.read(userProvider.notifier);
    final cultures = ref.watch(culturesProvider);
    final video = ref.watch(videoPlayerSettingsProvider);
    final player = ref.read(videoPlayerSettingsProvider.notifier);
    final ready = configuration != null;

    return OnboardingPage(
      title: OnboardingStrings.step(OnboardingStep.playback),
      lead: OnboardingStrings.playbackLead,
      children: [
        _language(context,
            label: OnboardingStrings.audioLanguage,
            ready: ready,
            preference: configuration?.audioLanguagePreference,
            cultures: cultures,
            onSelect: user.updateAudioLanguagePreference),
        _language(context,
            label: OnboardingStrings.subtitleLanguage,
            ready: ready,
            preference: configuration?.subtitleLanguagePreference,
            cultures: cultures,
            onSelect: user.updateSubtitleLanguagePreference),
        SettingsListTileEnum(
          label: const Text(OnboardingStrings.subtitleMode),
          current: !ready
              ? OnboardingStrings.unavailable
              : configuration.subtitleMode?.label(context) ??
                  context.localized.none,
          itemBuilder: (context) => [
            if (ready)
              for (final mode in _modes)
                ItemActionButton(
                  selected: configuration.subtitleMode == mode,
                  label: Text(mode.label(context)),
                  action: () => user.updateSubtitleMode(mode),
                ),
          ],
        ),
        SettingsListTileEnum(
          label: const Text(OnboardingStrings.autoNext),
          current: video.nextVideoType.label(context),
          itemBuilder: (context) => [
            for (final type in AutoNextType.values)
              ItemActionButton(
                selected: video.nextVideoType == type,
                label: Text(type.label(context)),
                action: () =>
                    player.state = video.copyWith(nextVideoType: type),
              ),
          ],
        ),
        SettingsListTileEnum(
          label: const Text(OnboardingStrings.remoteQuality),
          subLabel: const Text(OnboardingStrings.remoteQualityHint),
          current: video.maxInternetBitrate.label(context),
          itemBuilder: (context) => [
            for (final bitrate in Bitrate.values)
              ItemActionButton(
                selected: video.maxInternetBitrate == bitrate,
                label: Text(bitrate.label(context)),
                action: () =>
                    player.state = video.copyWith(maxInternetBitrate: bitrate),
              ),
          ],
        ),
      ],
    );
  }
}
