import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/providers/seerr_user_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/settings/settings_list_tile.dart';
import 'package:kinos/screens/settings/widgets/seerr_connection_dialog.dart';
import 'package:kinos/util/localization_helper.dart';

/// La connexion à Seerr du serveur ouvert.
class SeerrSettingsTile extends ConsumerWidget {
  const SeerrSettingsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.localized;
    final credentials =
        ref.watch(userProvider.select((user) => user?.seerrCredentials));
    final user = ref.watch(seerrUserProvider);
    final String status;
    if (credentials == null || credentials.serverUrl.isEmpty) {
      status = l10n.seerrNotConfigured;
    } else if (credentials.sessionCookie.isEmpty &&
        credentials.apiKey.isEmpty) {
      status = l10n.none;
    } else if (user == null) {
      status = l10n.seerrLoadingUser;
    } else {
      status = l10n.loggedInAs(user.displayName ??
          user.username ??
          user.email ??
          l10n.seerrUnknownUser);
    }
    return SettingsListTile(
      label: Text(l10n.seerr),
      subLabel: Text(status),
      onTap: () => showSeerrConnectionDialog(context),
    );
  }
}
