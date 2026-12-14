import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/playback/subtitle_auto_sync.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/track_label.dart';

/// « · vitesse ×1,043 », ou rien à la vitesse normale.
String subtitleSpeedLabel(double speed) => speed == 1
    ? ''
    : ' · vitesse ×${speed.toStringAsFixed(3).replaceAll('.', ',')}';

/// « Recaler automatiquement », et ce qu'il en est sorti.
class SubtitleAutoSyncButton extends ConsumerWidget {
  const SubtitleAutoSyncButton({super.key});

  static String _seconds(Duration gap, {bool signed = true}) {
    final value = (gap.inMilliseconds.abs() / 1000)
        .toStringAsFixed(1)
        .replaceAll('.', ',');
    return '${!signed ? '' : gap.isNegative ? '−' : '+'}$value s';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(subtitleAutoSyncProvider);
    final size = ref.watch(playBackModel
        .select((model) => model?.mediaStreams?.currentVersionStream?.size));
    final working = sync.status == SubtitleAutoSyncStatus.working;
    final reference = sync.reference;
    final track = reference == null
        ? 'une autre piste'
        : 'la piste « ${formatSubtitleTrackLabel(context, reference).primary} »';
    final weight = size == null || size <= 0
        ? ''
        : ' (${(size / 1e9).toStringAsFixed(1).replaceAll('.', ',')} Go)';

    final message = switch (sync.status) {
      SubtitleAutoSyncStatus.idle =>
        'Compare avec une autre piste du fichier. La première fois, le '
            'serveur lit tout le fichier$weight.',
      SubtitleAutoSyncStatus.working =>
        'Comparaison en cours. Cela peut prendre quelques minutes ; vous '
            'pouvez fermer cette fenêtre.',
      SubtitleAutoSyncStatus.applied when sync.speed != 1 =>
        'Ces sous-titres viennent d’une version à une autre vitesse : elle est '
            'corrigée, d’après $track. À affiner à la main si besoin.',
      SubtitleAutoSyncStatus.applied =>
        'Sous-titres déplacés de ${_seconds(sync.gap)}, d’après $track. '
            'À affiner à la main si besoin.',
      SubtitleAutoSyncStatus.alreadyInSync =>
        'Déjà calés sur $track, à ${_seconds(sync.gap, signed: false)} près. '
            'Rien n’a changé.',
      SubtitleAutoSyncStatus.unreadable =>
        'Impossible : la piste affichée n’est pas du texte. Rien n’a changé.',
      SubtitleAutoSyncStatus.noReference =>
        'Impossible : le fichier n’a pas d’autre piste texte complète à '
            'comparer. Rien n’a changé.',
      SubtitleAutoSyncStatus.noMatch =>
        'Impossible : aucun décalage sûr. Ces sous-titres sont peut-être '
            'ceux d’un autre montage. Rien n’a changé.',
      SubtitleAutoSyncStatus.failed =>
        'Les sous-titres n’ont pas pu être lus. Rien n’a changé. Le serveur '
            'lit peut-être encore le fichier : réessayez dans quelques minutes.',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OutlinedButton.icon(
          // Toujours actif : désactivé, il perdrait le focus du clavier. Une
          // demande en cours n'est jamais doublée.
          onPressed: ref.read(subtitleAutoSyncProvider.notifier).run,
          icon: working
              ? const SizedBox.square(
                  dimension: AppSpacing.md,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.auto_fix_high_rounded),
          label: const Text('Recaler automatiquement'),
        ),
        const SizedBox(height: AppSpacing.xs),
        Semantics(
          liveRegion: true,
          // La fenêtre est posée sur le film, sans voile.
          child: Text(message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textPrimary.withValues(alpha: 0.75))),
        ),
      ],
    );
  }
}
