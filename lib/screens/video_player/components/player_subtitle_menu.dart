import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/models/settings/video_player_settings.dart';
import 'package:kinos/playback/subtitle_auto_sync.dart';
import 'package:kinos/playback/subtitle_delay.dart';
import 'package:kinos/providers/server_capabilities_provider.dart';
import 'package:kinos/providers/settings/subtitle_settings_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/models/settings/subtitle_settings_model.dart';
import 'package:kinos/screens/video_player/components/player_menu_page.dart';
import 'package:kinos/screens/video_player/components/player_subtitle_search.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';
import 'package:kinos/widgets/shared/track_label.dart';
import 'package:kinos/widgets/shared/smooth_paint.dart';

/// « 0,35 s plus tôt » : le sens se lit, sans avoir à retenir un signe.
String subtitleDelayLabel(Duration delay) {
  if (delay == Duration.zero) return 'Aucun';
  final seconds = (delay.inMilliseconds.abs() / 1000)
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'\.?0+$'), '')
      .replaceFirst('.', ',');
  return '$seconds s plus ${delay.isNegative ? 'tôt' : 'tard'}';
}

/// Ce que dit la ligne « Recaler automatiquement ». [size] : poids du
/// fichier, en octets.
String subtitleAutoSyncMessage(SubtitleAutoSyncState sync,
    {String? reference, int? size}) {
  final track = reference == null ? 'une autre piste' : '« $reference »';
  final weight = size == null || size <= 0
      ? ''
      : ' (${(size / 1e9).toStringAsFixed(1).replaceAll('.', ',')} Go)';
  return switch (sync.status) {
    SubtitleAutoSyncStatus.idle =>
      'D’après une autre piste. La première fois, le serveur lit tout le '
          'fichier$weight.',
    SubtitleAutoSyncStatus.working =>
      'Comparaison en cours, jusqu’à quelques minutes. Vous pouvez fermer '
          'ce menu.',
    SubtitleAutoSyncStatus.applied when sync.speed != 1 =>
      'Vitesse corrigée, d’après $track.',
    SubtitleAutoSyncStatus.applied =>
      'Déplacés de ${subtitleDelayLabel(sync.gap)}, d’après $track.',
    SubtitleAutoSyncStatus.alreadyInSync =>
      'Déjà calés sur $track, à une demi-seconde près.',
    SubtitleAutoSyncStatus.unreadable =>
      'Impossible : cette piste n’est pas du texte.',
    SubtitleAutoSyncStatus.noReference =>
      'Impossible : pas d’autre piste texte complète dans le fichier.',
    SubtitleAutoSyncStatus.noMatch =>
      'Impossible : aucun calage sûr, sans doute un autre montage.',
    SubtitleAutoSyncStatus.failed =>
      'Sous-titres illisibles pour l’instant. Réessayez dans quelques '
          'minutes.',
  };
}

enum _Page { tracks, adjust, ear, style, search }

/// Le menu des sous-titres : les pistes, puis leurs réglages sur place. Il
/// reste sur le côté : on juge le réglage sur l'image, pas sur une fenêtre.
class PlayerSubtitleMenu extends ConsumerStatefulWidget {
  const PlayerSubtitleMenu(
      {required this.close, required this.onTrack, super.key});

  final VoidCallback close;
  final ValueChanged<SubStreamModel> onTrack;

  @override
  ConsumerState<PlayerSubtitleMenu> createState() => _PlayerSubtitleMenuState();
}

class _PlayerSubtitleMenuState extends ConsumerState<PlayerSubtitleMenu> {
  static const _delayStep = Duration(milliseconds: 50);
  static const _minSize = 8.0, _maxSize = 160.0;
  static const _heightStep = 0.02;

  _Page _page = _Page.tracks;

  /// Les deux repères du recalage à l'oreille, dans l'ordre où ils viennent.
  Duration? _heard;
  Duration? _read;
  bool _aligned = false;

  /// Null à l'ouverture : la première page n'entre pas en glissant.
  bool? _deeper;

  /// La ligne quittée sur chaque page, retrouvée au retour.
  final _left = <_Page, int>{};

  static int _depth(_Page page) => switch (page) {
        _Page.tracks => 0,
        _Page.adjust || _Page.search => 1,
        _Page.ear || _Page.style => 2,
      };

  void _open(_Page page) => setState(() {
        _deeper = _depth(page) > _depth(_page);
        _page = page;
        _heard = _read = null;
        _aligned = false;
      });

  @override
  Widget build(BuildContext context) => PlayerMenuPage(
        page: _page,
        deeper: _deeper,
        child: _page == _Page.search
            ? PlayerSubtitleSearch(
                onBack: () => _open(_Page.tracks), onDone: widget.close)
            : _list(context),
      );

  Widget _list(BuildContext context) {
    final options = switch (_page) {
      _Page.tracks => _tracks(context),
      _Page.adjust => _adjust(context),
      _Page.ear => _ear(),
      _ => _style(),
    };
    return PopoverOptionList(
      key: ValueKey(_page),
      // La première ligne des pages de réglage ramène en arrière.
      initialIndex: _deeper == false
          ? (_left[_page] ?? 0).clamp(0, options.length - 1)
          : _page == _Page.tracks
              ? 0
              : 1,
      restoreIndex: _deeper == false,
      onIndex: (index) => _left[_page] = index,
      checks: _page == _Page.tracks || _page == _Page.ear,
      options: options,
    );
  }

  List<PopoverOption> _tracks(BuildContext context) {
    final model = ref.watch(playBackModel);
    final current = model?.mediaStreams?.defaultSubStreamIndex ?? -1;
    return [
      // PlaybackModel.subStreams inclut déjà l'option désactivée.
      for (final stream in model?.subStreams ?? const <SubStreamModel>[])
        PopoverOption(
          content: TrackLabelText(
            info: formatSubtitleTrackLabel(context, stream),
            selected: stream.index == current,
          ),
          selected: stream.index == current,
          onSelect: () {
            widget.onTrack(stream);
            widget.close();
          },
        ),
      if (current >= 0)
        PopoverOption(
          content: const _Line('Régler les sous-titres', opens: true),
          onSelect: () => _open(_Page.adjust),
        ),
      if (ref.watch(serverCapabilitiesProvider).remoteSubtitles)
        PopoverOption(
          content: const _Line('Rechercher des sous-titres', opens: true),
          onSelect: () => _open(_Page.search),
        ),
    ];
  }

  PopoverOption _back(String title, _Page page) =>
      playerMenuBack(title, () => _open(page));

  PopoverOption _stepper(String label, String value,
          {required ValueChanged<int> onAdjust,
          required String less,
          required String more,
          String? heading}) =>
      PopoverOption(
        heading: heading,
        content: PlayerMenuStepper(
            label: label,
            value: value,
            less: less,
            more: more,
            onAdjust: onAdjust),
        onAdjust: onAdjust,
      );

  List<PopoverOption> _adjust(BuildContext context) {
    final settings = ref.watch(subtitleSettingsProvider);
    final notifier = ref.read(subtitleSettingsProvider.notifier);
    final canShift = ref.watch(videoPlayerProvider
        .select((player) => player.backend != PlayerOptions.libMDK));
    return [
      _back('Sous-titres', _Page.tracks),
      if (canShift)
        ..._timing(context)
      else
        const PopoverOption(
          heading: 'Calage',
          enabled: false,
          content: Text('Impossible avec le moteur MDK. Choisissez mpv dans '
              'les réglages du lecteur.'),
        ),
      _stepper('Taille', settings.fontSize.round().toString(),
          heading: 'Apparence',
          less: 'Plus petits',
          more: 'Plus grands',
          onAdjust: (by) => notifier.setFontSize(
              (ref.read(subtitleSettingsProvider).fontSize.round() + by)
                  .toDouble()
                  .clamp(_minSize, _maxSize))),
      _stepper('Hauteur', '${(settings.verticalOffset * 100).round()} %',
          less: 'Plus bas',
          more: 'Plus haut',
          onAdjust: (by) => notifier.setVerticalOffset(
              (ref.read(subtitleSettingsProvider).verticalOffset +
                      by * _heightStep)
                  .clamp(0.0, 1.0))),
      PopoverOption(
        content: const _Line('Style et couleurs', opens: true),
        onSelect: () => _open(_Page.style),
      ),
    ];
  }

  static const _colors = [
    ('Blanc', Colors.white),
    ('Jaune', Colors.yellow),
    ('Gris', Colors.grey),
    ('Noir', Colors.black),
  ];
  static const _weights = [
    ('Fine', FontWeight.w300),
    ('Normale', FontWeight.normal),
    ('Grasse', FontWeight.bold),
  ];

  /// Un choix parmi quelques-uns : la flèche passe au suivant et reboucle.
  PopoverOption _cycle<T>(String label, List<(String, T)> choices, T current,
      bool Function(T, T) same, ValueChanged<T> onPick) {
    final at = choices.indexWhere((choice) => same(choice.$2, current));
    void move(int by) =>
        onPick(choices[(at < 0 ? (by > 0 ? 0 : choices.length - 1) : at + by) %
                choices.length]
            .$2);
    return _stepper(label, at < 0 ? 'Personnalisée' : choices[at].$1,
        less: 'Précédente', more: 'Suivante', onAdjust: move);
  }

  List<PopoverOption> _style() {
    final settings = ref.watch(subtitleSettingsProvider);
    final notifier = ref.read(subtitleSettingsProvider.notifier);
    bool hue(Color a, Color b) =>
        (a.a == 0) == (b.a == 0) &&
        (a.a == 0 || a.withValues(alpha: 1) == b.withValues(alpha: 1));
    int percent(double value) => (value * 100).round();
    return [
      _back('Style et couleurs', _Page.adjust),
      _cycle('Couleur', _colors, settings.color, hue, notifier.setSubColor),
      _cycle('Graisse', _weights, settings.fontWeight, (a, b) => a == b,
          notifier.setFontWeight),
      _cycle(
          'Couleur du contour',
          [..._colors, ('Aucun', Colors.transparent)],
          settings.outlineColor,
          hue,
          (color) => notifier.setOutlineColor(
              color.a == 0 ? color : color.withValues(alpha: .85))),
      _stepper('Contour', settings.outlineSize.round().toString(),
          less: 'Plus fin',
          more: 'Plus épais',
          onAdjust: (by) => notifier.setOutlineThickness(
              (ref.read(subtitleSettingsProvider).outlineSize.round() + by)
                  .toDouble()
                  .clamp(1, 25))),
      _stepper('Ombre', '${percent(settings.shadow)} %',
          less: 'Plus légère',
          more: 'Plus forte',
          onAdjust: (by) => notifier.setShadowIntensity(
              ((percent(ref.read(subtitleSettingsProvider).shadow) + by * 5) /
                      100)
                  .clamp(0, 1))),
      _stepper('Fond', '${percent(settings.backGroundColor.a)} %',
          less: 'Plus transparent',
          more: 'Plus opaque',
          onAdjust: (by) => notifier.setBackGroundOpacity(
              ((percent(ref.read(subtitleSettingsProvider).backGroundColor.a) +
                          by * 5) /
                      100)
                  .clamp(0, 1))),
      _cycle(
          'Couleur du fond',
          _colors,
          settings.backGroundColor.withValues(alpha: 1),
          hue,
          notifier.setBackgroundColor),
      PopoverOption(
        content: const Text('Rétablir le style d’origine'),
        // La taille et la hauteur ont leur propre page : elles restent.
        onSelect: () => notifier.resetSettings(
            value: SubtitleSettingsModel(
                fontSize: settings.fontSize,
                verticalOffset: settings.verticalOffset)),
      ),
    ];
  }

  List<PopoverOption> _timing(BuildContext context) {
    final timing = ref.watch(subtitleDelayProvider);
    final delay = ref.read(subtitleDelayProvider.notifier);
    final sync = ref.watch(subtitleAutoSyncProvider);
    final size = ref.watch(playBackModel
        .select((model) => model?.mediaStreams?.currentVersionStream?.size));
    final reference = sync.reference;
    final canSync = ref.watch(serverCapabilitiesProvider).subtitleSync;
    return [
      if (canSync)
        PopoverOption(
          heading: 'Calage',
          content: _Line(
            'Recaler automatiquement',
            busy: sync.status == SubtitleAutoSyncStatus.working,
            detail: subtitleAutoSyncMessage(sync,
                size: size,
                reference: reference == null
                    ? null
                    : formatSubtitleTrackLabel(context, reference).primary),
          ),
          // Une demande en cours n'est jamais doublée.
          onSelect: ref.read(subtitleAutoSyncProvider.notifier).run,
        ),
      PopoverOption(
        heading: canSync ? null : 'Calage',
        content: const _Line('Recaler à l’oreille', opens: true),
        onSelect: () => _open(_Page.ear),
      ),
      _stepper(
          'Décalage',
          [
            if (timing.delay != Duration.zero || timing.speed == 1)
              subtitleDelayLabel(timing.delay),
            if (timing.speed != 1)
              '×${timing.speed.toStringAsFixed(3).replaceFirst('.', ',')}',
          ].join(' · '),
          less: 'Plus tôt',
          more: 'Plus tard',
          onAdjust: (by) => delay
              .set(ref.read(subtitleDelayProvider).delay + _delayStep * by)),
      // Toujours là : apparaître déplacerait les lignes sous le curseur.
      PopoverOption(
        enabled: timing != subtitleTimingZero,
        content: const Text('Annuler le calage'),
        onSelect: () => delay.set(Duration.zero, speed: 1),
      ),
    ];
  }

  void _mark({required bool heard}) {
    final at = ref.read(videoPlayerProvider).lastState?.position;
    if (at == null) return;
    setState(() {
      if (_aligned) _heard = _read = null;
      _aligned = false;
      heard ? _heard = at : _read = at;
      final (h, r) = (_heard, _read);
      if (h == null || r == null) return;
      _aligned = true;
      ref.read(subtitleDelayProvider.notifier).set(alignedSubtitleDelay(
          current: ref.read(subtitleDelayProvider).delay, heard: h, read: r));
    });
  }

  List<PopoverOption> _ear() {
    final delay = ref.watch(subtitleDelayProvider).delay;
    return [
      _back('Recaler à l’oreille', _Page.adjust),
      PopoverOption(
        heading: switch ((_aligned, _heard, _read)) {
          (true, _, _) => 'C’est recalé : ${subtitleDelayLabel(delay)}.',
          (_, null, null) => 'Choisissez une réplique, puis validez à '
              'l’instant où vous l’entendez et où elle s’affiche.',
          (_, null, _) => 'Maintenant, quand vous l’entendez.',
          _ => 'Maintenant, quand elle s’affiche.',
        },
        content: const Text('Je l’entends'),
        selected: _heard != null,
        onSelect: () => _mark(heard: true),
      ),
      PopoverOption(
        content: const Text('Je la lis'),
        selected: _read != null,
        onSelect: () => _mark(heard: false),
      ),
    ];
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, {this.detail, this.opens = false, this.busy = false});

  final String label;
  final String? detail;
  final bool opens;
  final bool busy;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label),
              if (detail case final detail?) ...[
                const SizedBox(height: AppSpacing.xxs),
                Semantics(
                  liveRegion: true,
                  child: Text(detail,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: AppColors.textSecondary)),
                ),
              ],
            ],
          ),
        ),
        if (busy)
          const SizedBox.square(
              dimension: AppSpacing.md,
              child: SmoothPaint(
                  child: CircularProgressIndicator(strokeWidth: 2))),
        if (opens)
          const Icon(Icons.chevron_right_rounded,
              size: AppDetailLayout.popoverCheckSize,
              color: AppColors.textSecondary),
      ]);
}
