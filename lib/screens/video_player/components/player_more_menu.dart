import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/providers/server_capabilities_provider.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/screens/video_player/components/video_playback_information.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/bitrate_helper.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/map_bool_helper.dart';
import 'package:kinos/util/string_extensions.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';

const _speedPresets = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

/// « 1,5× » : sans zéros inutiles.
String playerSpeedLabel(double speed) =>
    '${speed.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '').replaceFirst('.', ',')}×';

enum _Page { root, speed, quality }

/// Le menu des trois points : l'image, la vitesse, la qualité et les
/// informations de lecture. Vitesse et qualité ouvrent leur liste sur
/// place ; les réglages de l'image se changent sans fermer le menu.
class PlayerMoreMenu extends ConsumerStatefulWidget {
  const PlayerMoreMenu(
      {required this.close, required this.onQuality, super.key});

  final VoidCallback close;
  final void Function(Map<Bitrate, bool> options, Bitrate chosen) onQuality;

  @override
  ConsumerState<PlayerMoreMenu> createState() => _PlayerMoreMenuState();
}

class _PlayerMoreMenuState extends ConsumerState<PlayerMoreMenu> {
  _Page _page = _Page.root;
  bool _limitedBitrates = false;

  void _open(_Page page) => setState(() => _page = page);

  @override
  Widget build(BuildContext context) => PopoverOptionList(
        key: ValueKey(_page),
        options: switch (_page) {
          _Page.root => _root(context),
          _Page.speed => _speeds(),
          _Page.quality => _qualities(context),
        },
      );

  List<PopoverOption> _root(BuildContext context) {
    final settings = ref.watch(videoPlayerSettingsProvider);
    final notifier = ref.read(videoPlayerSettingsProvider.notifier);
    final fit = BoxFit.values.indexOf(settings.videoFit);
    final quality = ref.watch(playBackModel.select(
        (value) => value?.bitRateOptions.enabledFirst.keys.firstOrNull));
    return [
      PopoverOption(
        content: _Setting(
            context.localized.scale, settings.videoFit.name.toUpperCaseSplit()),
        onSelect: () => notifier
            .setFitType(BoxFit.values[(fit + 1) % BoxFit.values.length]),
      ),
      PopoverOption(
        // Coûteux en 4K : un flou recalculé à chaque image.
        content: _Setting(context.localized.playerSettingsAmbientBlurTitle,
            settings.ambientBlur ? 'Activé' : 'Désactivé'),
        onSelect: () => notifier.setAmbientBlur(!settings.ambientBlur),
      ),
      PopoverOption(
        content: _Setting(
            'Vitesse', playerSpeedLabel(ref.watch(playbackRateProvider)),
            opens: true),
        onSelect: () => _open(_Page.speed),
      ),
      if (quality != null && ref.watch(serverCapabilitiesProvider).quality)
        PopoverOption(
          content: _Setting('Qualité', quality.label(context), opens: true),
          onSelect: () => _open(_Page.quality),
        ),
      PopoverOption(
        content: const _Setting('Informations de lecture', ''),
        onSelect: () {
          widget.close();
          showVideoPlaybackInformation(context);
        },
      ),
    ];
  }

  PopoverOption _back(String title) => PopoverOption(
        content: Row(children: [
          const Icon(Icons.chevron_left_rounded,
              size: AppDetailLayout.popoverCheckSize,
              color: AppColors.textSecondary),
          const SizedBox(width: AppSpacing.xxs),
          Text(title, style: const TextStyle(color: AppColors.textSecondary)),
        ]),
        onSelect: () => _open(_Page.root),
      );

  List<PopoverOption> _speeds() {
    final current = ref.watch(playbackRateProvider);
    return [
      _back('Vitesse'),
      for (final speed in _speedPresets)
        PopoverOption(
          content: Text(playerSpeedLabel(speed)),
          selected: (current - speed).abs() < 0.001,
          onSelect: () {
            ref.read(playbackRateProvider.notifier).state = speed;
            ref.read(videoPlayerProvider).setSpeed(speed);
            widget.close();
          },
        ),
    ];
  }

  List<PopoverOption> _qualities(BuildContext context) {
    final options =
        ref.watch(playBackModel.select((value) => value?.bitRateOptions)) ?? {};
    bool limited(Bitrate rate) =>
        rate != Bitrate.original && rate != Bitrate.auto;
    PopoverOption option(MapEntry<Bitrate, bool> entry) => PopoverOption(
          content: Padding(
            padding:
                EdgeInsets.only(left: limited(entry.key) ? AppSpacing.md : 0),
            child: Text(entry.key.label(context)),
          ),
          selected: entry.value,
          onSelect: () {
            widget.onQuality(options, entry.key);
            widget.close();
          },
        );
    final rates = options.entries.where((entry) => limited(entry.key));
    return [
      _back('Qualité'),
      ...options.entries.where((entry) => !limited(entry.key)).map(option),
      if (rates.isNotEmpty)
        PopoverOption(
          content: Row(children: [
            const Expanded(child: Text('Débit limité')),
            Icon(
              _limitedBitrates
                  ? Icons.expand_less_rounded
                  : Icons.expand_more_rounded,
              size: AppDetailLayout.popoverCheckSize,
              color: AppColors.textSecondary,
            ),
          ]),
          onSelect: () => setState(() => _limitedBitrates = !_limitedBitrates),
        ),
      if (_limitedBitrates) ...rates.map(option),
    ];
  }
}

class _Setting extends StatelessWidget {
  const _Setting(this.label, this.value, {this.opens = false});
  final String label;
  final String value;
  final bool opens;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(label)),
        Text(value,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: AppColors.textSecondary)),
        if (opens)
          const Icon(Icons.chevron_right_rounded,
              size: AppDetailLayout.popoverCheckSize,
              color: AppColors.textSecondary),
      ]);
}
