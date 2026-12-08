import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/providers/auth_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

class LoginEditUser extends ConsumerWidget {
  final AccountModel user;
  final ValueChanged<String>? onTapServer;
  const LoginEditUser({required this.user, this.onTapServer, super.key});

  Widget _line(String label, String value, {VoidCallback? onTap}) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
      child: Row(
        children: [
          Text(label, style: AppTypography.meta),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(value, textAlign: TextAlign.end, style: AppTypography.cardTitle),
          ),
        ],
      ),
    );
    if (onTap == null) return row;
    return FocusRing(borderRadius: AppRadii.controlBorder, onActivate: onTap, child: row);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = context.localized.localeName;
    final url = user.credentials.url;
    return GlassDialog(
      child: KinosWindow(
        kind: 'Profil',
        title: user.name,
        hints: const [KeyHint('Échap', 'fermer')],
        actions: [
          OutlinedButton(
            style: const ButtonStyle(foregroundColor: WidgetStatePropertyAll(AppColors.error)),
            onPressed: () async {
              await ref.read(sharedUtilityProvider).removeAccount(user);
              await ref.read(authProvider.notifier).getSavedAccounts();
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            },
            child: const Text('Retirer ce profil'),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.localized.close),
          ),
        ],
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (user.credentials.serverName.isNotEmpty) _line('Serveur', user.credentials.serverName),
              if (url.isNotEmpty)
                _line('Adresse', url, onTap: onTapServer == null ? null : () => onTapServer!(url)),
              _line('Connexion', user.authMethod.name(context)),
              _line(
                'Dernière utilisation',
                '${DateFormat.yMMMEd(locale).format(user.lastUsed)}, ${DateFormat.Hm(locale).format(user.lastUsed)}',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
