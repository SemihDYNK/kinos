import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

import 'letterboxd_friends_parser.dart';
import 'letterboxd_friends_providers.dart';
import 'letterboxd_friends_store.dart';

Future<void> showLetterboxdFriendsDialog(BuildContext context) =>
    showKinosWindow<void>(context,
        builder: (_) => const LetterboxdFriendsDialog());

/// Relie un pseudo Letterboxd public au profil pour afficher les notes des
/// comptes suivis sur les fiches des films.
class LetterboxdFriendsDialog extends StatelessWidget {
  const LetterboxdFriendsDialog({super.key});

  @override
  Widget build(BuildContext context) => KinosWindow(
        title: 'Amis Letterboxd',
        scrolls: true,
        child: LetterboxdFriendsPanel(
          autofocus: true,
          actions: [
            OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Fermer')),
          ],
        ),
      );
}

/// La liaison du pseudo (explication, champ ou état, actions), partagée par
/// la fenêtre des réglages et le tutoriel de premier démarrage.
class LetterboxdFriendsPanel extends ConsumerStatefulWidget {
  const LetterboxdFriendsPanel(
      {this.autofocus = false, this.actions = const [], super.key});

  final bool autofocus;

  /// Actions ajoutées après celles du panneau (« Fermer »).
  final List<Widget> actions;

  @override
  ConsumerState<LetterboxdFriendsPanel> createState() => _State();
}

class _State extends ConsumerState<LetterboxdFriendsPanel> {
  final _username = TextEditingController();
  bool _invalid = false;

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  Future<void> _link() async {
    final valid = normalizeLetterboxdUsername(_username.text) != null;
    setState(() => _invalid = !valid);
    if (!valid) return;
    await ref.read(letterboxdFriendsSyncProvider.notifier).link(_username.text);
  }

  static String _ago(DateTime at) {
    final elapsed = DateTime.now().difference(at);
    if (elapsed.inMinutes < 1) return "à l'instant";
    if (elapsed.inHours < 1) return 'il y a ${elapsed.inMinutes} min';
    if (elapsed.inDays < 1) return 'il y a ${elapsed.inHours} h';
    return 'il y a ${elapsed.inDays} j';
  }

  String _status(
      LetterboxdFriendsAccount account, LetterboxdFriendsSyncState sync) {
    if (sync.running) {
      return sync.total == 0
          ? 'Lecture des comptes suivis…'
          : 'Synchronisation · ${sync.done} / ${sync.total} amis';
    }
    return switch (sync.error) {
      'profile' => 'Profil @${account.username} introuvable ou privé.',
      'paused' => 'Letterboxd refuse ${sync.retried ? 'toujours' : 'pour '
              'l\'instant'} les lectures de Kinos. Les notes déjà lues '
          'restent affichées ; nouvel essai automatique à partir de '
          '${letterboxdPauseEnd(sync.pausedUntil ?? DateTime.now())}.',
      'network' => 'Letterboxd ne répond pas. Nouvel essai plus tard.',
      _ => account.syncedAt == null
          ? 'Jamais synchronisé.'
          : '${account.friendCount} amis · synchronisé ${_ago(account.syncedAt!)}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(letterboxdFriendsAccountProvider).valueOrNull;
    final sync = ref.watch(letterboxdFriendsSyncProvider);
    final controller = ref.read(letterboxdFriendsSyncProvider.notifier);
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Kinos lit les profils publics des comptes que vous suivez '
            'sur Letterboxd pour afficher leurs notes sur les fiches des '
            'films. Les films de votre journal (vus au cinéma, '
            'ailleurs) sont marqués vus dans Jellyfin et enrichissent '
            'vos recommandations. Seul votre pseudo est nécessaire, '
            'jamais votre mot de passe. Les comptes privés restent '
            'invisibles.'),
        const SizedBox(height: AppSpacing.md),
        if (account == null) ...[
          WindowField(
              label: 'Pseudo ou adresse du profil',
              builder: (decoration) => TextField(
                    controller: _username,
                    autofocus: widget.autofocus,
                    onSubmitted: (_) => _link(),
                    decoration: decoration.copyWith(
                      hintText: 'ex. davidehrlich',
                      errorText: _invalid ? 'Pseudo invalide' : null,
                    ),
                  )),
        ] else ...[
          Text('Relié à @${account.username}', style: text.titleMedium),
          const SizedBox(height: AppSpacing.xxs),
          Text(_status(account, sync),
              style: text.bodySmall?.copyWith(color: AppColors.textSecondary)),
          if (sync.running) ...[
            const SizedBox(height: AppSpacing.sm),
            LinearProgressIndicator(
                value: sync.total == 0 ? null : sync.done / sync.total),
          ],
        ],
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            if (account != null) ...[
              TextButton(
                  onPressed: controller.unlink, child: const Text('Délier')),
              OutlinedButton(
                  onPressed:
                      sync.running ? null : () => controller.sync(force: true),
                  child: Text(sync.error == null
                      ? 'Synchroniser maintenant'
                      : 'Réessayer maintenant')),
            ] else
              FilledButton(onPressed: _link, child: const Text('Relier')),
            ...widget.actions,
          ],
        ),
      ],
    );
  }
}
