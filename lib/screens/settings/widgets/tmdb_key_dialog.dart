import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';
import 'package:kinos/screens/shared/focused_outlined_text_field.dart';
import 'package:kinos/services/tmdb_key_store.dart';
import 'package:kinos/theme/app_theme.dart';

Future<void> showTmdbKeyDialog(BuildContext context) => showKinosWindow<void>(
      context,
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
    return KinosWindow(
      title: 'Affiches TMDB',
      kind: 'Facultatif',
      scrolls: true,
      leading: saved
          ? Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                  onPressed: _busy ? null : _remove,
                  child: const Text('Retirer la clé')),
            )
          : null,
      actions: [
        OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annuler')),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(_busy ? 'Vérification…' : 'Enregistrer'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              'Avec une clé TMDB (gratuite, sur themoviedb.org › Paramètres › '
              'API), le partage d\'une séance propose toutes les affiches et '
              'images de fond d\'un film absent de la bibliothèque, au lieu '
              'd\'une seule. La clé reste dans le coffre du système.',
              style: AppWindow.secondary),
          const SizedBox(height: AppSpacing.md),
          FocusedOutlinedTextField(
            label: saved ? 'Remplacer la clé' : 'Clé API ou jeton de lecture',
            controller: _controller,
            keyboardType: TextInputType.visiblePassword,
            errorText: _error,
            onSubmitted: (_) => _save(),
          ),
        ],
      ),
    );
  }
}
