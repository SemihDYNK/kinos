import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:kinos/profiles/servers/profile_tiles.dart';
import 'package:kinos/profiles/servers/server_linker.dart';
import 'package:kinos/providers/auth_provider.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

class LoginEditUser extends ConsumerWidget {
  final ProfileTile tile;
  final ValueChanged<String>? onTapServer;
  const LoginEditUser({required this.tile, this.onTapServer, super.key});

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
    final user = tile.account;
    final servers = tile.accounts.length;
    final url = user.credentials.url;
    return GlassDialog(
      child: KinosWindow(
        kind: 'Profil',
        title: tile.shown.name,
        hints: const [KeyHint('Échap', 'fermer')],
        actions: [
          OutlinedButton(
            style: const ButtonStyle(foregroundColor: WidgetStatePropertyAll(AppColors.error)),
            onPressed: () async {
              await ref.read(serverLinkerProvider).forget(user);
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
              if (servers > 1)
                _line('Serveurs', tile.accounts.map((a) => a.credentials.serverName).where((n) => n.isNotEmpty).join(', '))
              else if (user.credentials.serverName.isNotEmpty)
                _line('Serveur', user.credentials.serverName),
              if (url.isNotEmpty && servers == 1)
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
