import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/screens/shared/adaptive_dialog.dart';
import 'package:kinos/screens/shared/focused_outlined_text_field.dart';
import 'package:kinos/services/tmdb_key_store.dart';
import 'package:kinos/theme/app_theme.dart';

Future<void> showTmdbKeyDialog(BuildContext context) => showDialogAdaptive(
      context: context,
      builder: (context) => const TmdbKeyDialog(),
    );

/// La clé TMDB facultative : elle donne, au partage d'une séance, toutes les
/// affiches et images de fond d'un film absent de la bibliothèque.
class TmdbKeyDialog extends ConsumerStatefulWidget {
  const TmdbKeyDialog({super.key});

  @override
  ConsumerState<TmdbKeyDialog> createState() => _TmdbKeyDialogState();
}

class _TmdbKeyDialogState extends ConsumerState<TmdbKeyDialog> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final key = _controller.text.trim();
    final profile = ref.read(currentProfileProvider)?.id;
    if (key.isEmpty || _busy || profile == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final works = await tmdbKeyWorks(key);
    if (!mounted) return;
    if (!works) {
      setState(() {
        _busy = false;
        _error = 'TMDB refuse cette clé : vérifiez-la (clé API ou jeton '
            'de lecture).';
      });
      return;
    }
    await ref.read(tmdbKeyStoreProvider).save(profile, key);
    ref.invalidate(tmdbApiKeyProvider);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _remove() async {
    final profile = ref.read(currentProfileProvider)?.id;
    if (profile == null) return;
    await ref.read(tmdbKeyStoreProvider).delete(profile);
    ref.invalidate(tmdbApiKeyProvider);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(tmdbApiKeyProvider).valueOrNull != null;
    final meta = AppTypography.meta.copyWith(color: AppColors.textSecondary);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Affiches TMDB',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
                'Facultatif. Avec une clé TMDB (gratuite, sur '
                'themoviedb.org › Paramètres › API), le partage d\'une '
                'séance propose toutes les affiches et images de fond d\'un '
                'film absent de la bibliothèque, au lieu d\'une seule. La '
                'clé reste dans le coffre du système.',
                style: meta),
            const SizedBox(height: AppSpacing.md),
            FocusedOutlinedTextField(
              label: saved ? 'Remplacer la clé' : 'Clé API ou jeton de lecture',
              controller: _controller,
              keyboardType: TextInputType.visiblePassword,
              errorText: _error,
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (saved)
                TextButton(
                    onPressed: _busy ? null : _remove,
                    child: const Text('Retirer la clé')),
              const SizedBox(width: AppSpacing.xs),
              TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Annuler')),
              const SizedBox(width: AppSpacing.xs),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(_busy ? 'Vérification…' : 'Enregistrer'),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
