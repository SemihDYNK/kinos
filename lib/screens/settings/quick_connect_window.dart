import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/shared/outlined_text_field.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

Future<void> openQuickConnectDialog(BuildContext context) =>
    showKinosWindow<void>(context,
        builder: (context) => const QuickConnectDialog());

/// Autorise un autre appareil avec le code qu'il affiche.
class QuickConnectDialog extends ConsumerStatefulWidget {
  const QuickConnectDialog({super.key});

  @override
  ConsumerState<QuickConnectDialog> createState() => _QuickConnectDialogState();
}

class _QuickConnectDialogState extends ConsumerState<QuickConnectDialog> {
  final _code = TextEditingController();
  bool _busy = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_busy || _done) return;
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _error = context.localized.quickConnectInputACode);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    bool accepted;
    try {
      accepted = (await ref.read(userProvider.notifier).quickConnect(code))
          .isSuccessful;
    } catch (_) {
      accepted = false;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = accepted;
      if (!accepted) {
        _error = context.localized.quickConnectWrongCode;
        _code.clear();
      }
    });
    if (!accepted) return;
    await Future<void>.delayed(AppDurations.windowDone);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => KinosWindow(
        title: context.localized.quickConnectTitle,
        kind: ref.watch(userProvider.select((user) => user?.name)),
        width: AppPanel.width,
        scrolls: true,
        actions: [
          OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(context.localized.cancel)),
          FilledButton(
            onPressed: _busy || _done ? null : _connect,
            child: Text(_done
                ? context.localized.loggedIn
                : _busy
                    ? 'Vérification…'
                    : context.localized.login),
          ),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Entrez le code affiché par l\'appareil à connecter.',
                style: AppWindow.secondary),
            const SizedBox(height: AppSpacing.md),
            OutlinedTextField(
              label: context.localized.code,
              autoFocus: true,
              controller: _code,
              errorText: _error,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.go,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _connect(),
            ),
          ],
        ),
      );
}
