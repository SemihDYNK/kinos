import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/providers/session_info_provider.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/screens/video_player/components/player_menu_page.dart';
import 'package:kinos/screens/video_player/components/video_quality_badge.dart';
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

enum _Page { root, speed, quality, info }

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

  /// Null à l'ouverture : la première page n'entre pas en glissant.
  bool? _deeper;

  /// La ligne d'où l'on est parti, retrouvée au retour.
  int _from = 0;

  void _open(_Page page) => setState(() {
        _deeper = page != _Page.root;
        if (page != _Page.root) _from = _rootPages.indexOf(page);
        _page = page;
      });

  /// La page de chaque ligne du menu, null pour un réglage sur place.
  List<_Page?> _rootPages = const [];

  @override
  Widget build(BuildContext context) => PlayerMenuPage(
        page: _page,
        deeper: _deeper,
        child: PopoverOptionList(
          // La première ligne des autres pages ramène en arrière.
          initialIndex: _page == _Page.root ? _from : 1,
          checks: _page == _Page.speed || _page == _Page.quality,
          options: switch (_page) {
            _Page.root => _root(context),
            _Page.speed => _speeds(),
            _Page.quality => _qualities(context),
            _Page.info => _info(context),
          },
        ),
      );

  List<PopoverOption> _root(BuildContext context) {
    final settings = ref.watch(videoPlayerSettingsProvider);
    final notifier = ref.read(videoPlayerSettingsProvider.notifier);
    final fit = BoxFit.values.indexOf(settings.videoFit);
    final quality = ref.watch(playBackModel.select(
        (value) => value?.bitRateOptions.enabledFirst.keys.firstOrNull));
    _rootPages = [
      _Page.speed,
      if (quality != null) _Page.quality,
      null,
      null,
      _Page.info,
    ];
    return [
      PopoverOption(
        content: PlayerMenuLine(
            'Vitesse', playerSpeedLabel(ref.watch(playbackRateProvider)),
            opens: true),
        onSelect: () => _open(_Page.speed),
      ),
      if (quality != null)
        PopoverOption(
          content:
              PlayerMenuLine('Qualité', quality.label(context), opens: true),
          onSelect: () => _open(_Page.quality),
        ),
      PopoverOption(
        heading: 'Image',
        content: PlayerMenuLine(
            context.localized.scale, settings.videoFit.name.toUpperCaseSplit()),
        onSelect: () => notifier
            .setFitType(BoxFit.values[(fit + 1) % BoxFit.values.length]),
      ),
      PopoverOption(
        // Coûteux en 4K : un flou recalculé à chaque image.
        content: PlayerMenuLine(
            context.localized.playerSettingsAmbientBlurTitle,
            settings.ambientBlur ? 'Activé' : 'Désactivé'),
        onSelect: () => notifier.setAmbientBlur(!settings.ambientBlur),
      ),
      PopoverOption(
        content:
            const PlayerMenuLine('Informations de lecture', '', opens: true),
        onSelect: () => _open(_Page.info),
      ),
    ];
  }

  /// Ce que le lecteur fait du fichier, en clair. Jamais l'adresse du flux :
  /// elle porte le jeton du compte.
  List<PopoverOption> _info(BuildContext context) {
    final playback = ref.watch(playBackModel);
    final streams = playback?.mediaStreams;
    final video = streams?.videoStreams.firstOrNull;
    final audio = streams?.currentAudioStream;
    final transcoding =
        ref.watch(sessionInfoProvider.select((value) => value.transCodeInfo));
    final backend = ref.watch(videoPlayerProvider).backend;
    final container =
        playback?.playbackInfo?.mediaSources?.firstOrNull?.container;
    String? rate(int? bits) => bits == null || bits <= 0
        ? null
        : '${(bits / 1e6).toStringAsFixed(1).replaceFirst('.', ',')} Mb/s';
    final lines = <(String, String?)>[
      ('Lecture', playback?.label(context)),
      ('Moteur', backend?.label(context)),
      ('Fichier', container?.toUpperCase()),
      (
        'Image',
        video == null
            ? null
            : [
                '${video.width} × ${video.height}',
                video.codec.toUpperCase(),
                if (video.frameRate > 0)
                  '${video.frameRate.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '').replaceFirst('.', ',')} i/s',
              ].join(' · ')
      ),
      (
        'Plage',
        playerHdrBadgeLabel(streams?.displayProfile, streams?.resolution)
      ),
      (
        'Son',
        audio == null
            ? null
            : [audio.codec.toUpperCase(), audio.channelLayout]
                .where((part) => part.isNotEmpty)
                .join(' · ')
      ),
      ('Débit', rate(video?.bitRate)),
      (
        'Conversion',
        transcoding?.completionPercentage == null
            ? null
            : '${transcoding!.completionPercentage!.round()} %'
      ),
    ];
    return [
      _back('Informations de lecture'),
      for (final (label, value) in lines)
        if (value != null && value.isNotEmpty)
          PopoverOption(content: PlayerMenuLine(label, value)),
    ];
  }

  PopoverOption _back(String title) =>
      playerMenuBack(title, () => _open(_Page.root));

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
