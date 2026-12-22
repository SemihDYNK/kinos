import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/plex/plex_access.dart';
import 'package:kinos/plex/plex_link_window.dart';
import 'package:kinos/profiles/servers/add_server_window.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/opening_server_view.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_linker.dart';
import 'package:kinos/profiles/servers/server_selector.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/settings/settings_list_tile.dart';
import 'package:kinos/screens/settings/settings_scaffold.dart';
import 'package:kinos/screens/settings/widgets/seerr_settings_tile.dart';
import 'package:kinos/screens/settings/widgets/settings_label_divider.dart';
import 'package:kinos/screens/settings/widgets/settings_list_group.dart';
import 'package:kinos/screens/shared/input_fields.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/stats/other_servers_backfill.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

const serversTitle = 'Serveurs';

/// Les comptes enregistrés du profil ouvert, tenus à jour avec lui.
final profileAccountsProvider =
    FutureProvider.autoDispose<List<AccountModel>>((ref) async {
  final profile = ref.watch(currentProfileProvider);
  final user = ref.watch(userProvider);
  if (profile == null || user == null) return const [];
  final accounts = await ref.watch(sharedUtilityProvider).getAccounts();
  return [
    for (final account in accounts)
      if (account.sameIdentity(user))
        user
      else if (profile.owns(account))
        account
  ];
});

/// Depuis quand le journal d'un serveur a été lu.
String readSince(DateTime? at, DateTime now) {
  if (at == null) return 'Pas encore lu';
  final age = now.difference(at);
  if (age.inMinutes < 1) return "Lu à l'instant";
  if (age.inHours < 1) return 'Lu il y a ${age.inMinutes} min';
  if (age.inDays < 1) return 'Lu il y a ${age.inHours} h';
  return 'Lu il y a ${age.inDays} j';
}

enum _ServerAction { reconnect, open, rename, remove }

/// Les serveurs du profil : les ouvrir, les nommer, en ajouter.
@RoutePage()
class ServersScreen extends ConsumerWidget {
  const ServersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider);
    final servers = profile?.servers ?? const <ProfileServer>[];
    final open = ref.watch(openServerProvider);
    final accounts = ref.watch(profileAccountsProvider);
    final dates = ref.watch(serverReadDatesProvider).valueOrNull ?? const {};
    final several = servers.length > 1;

    String detail(ProfileServer server) {
      final account = accounts.valueOrNull?.where(server.matches).firstOrNull;
      if (accounts.hasValue && (account?.credentials.token ?? '').isEmpty) {
        return "N'est plus connecté sur cet appareil : retirez-le, puis "
            'ajoutez-le de nouveau';
      }
      final access = ref.watch(plexAccessProvider(server.serverId));
      return [
        if (access != PlexAccess.ok) access.message,
        if (account != null) 'Compte ${account.name}',
        if (server == open)
          'Ouvert'
        else
          readSince(dates[profile!.serverKey(server.serverId)], DateTime.now()),
        if (several && (account?.seerrCredentials?.isConfigured ?? false))
          'Seerr connecté',
      ].join(' · ');
    }

    return SettingsScaffold(
      label: serversTitle,
      items: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Text(
            "Vos films viennent du serveur ouvert. Votre journal, vos notes "
            'et vos statistiques réunissent tous vos serveurs.',
            style: AppTypography.meta.copyWith(color: AppColors.textSecondary),
          ),
        ),
        ...settingsListGroup(context, null, [
          for (final server in servers)
            Builder(
              builder: (context) => SettingsListTile(
                key: ValueKey('${server.serverId}:${server.userId}'),
                icon: AppIcons.servers,
                label: Text(server.label),
                subLabel: Text(detail(server)),
                trailing: several
                    ? const Align(
                        alignment: Alignment.centerRight,
                        child:
                            Icon(AppIcons.more, color: AppColors.textSecondary))
                    : null,
                onTap: several
                    ? () => _menu(context, ref, server, server == open)
                    : ref.watch(plexAccessProvider(server.serverId)) ==
                            PlexAccess.reconnect
                        ? () => reconnectServer(context, ref, server)
                        : null,
              ),
            ),
          SettingsListTile(
            icon: Icons.add_rounded,
            label: const Text('Ajouter un serveur'),
            onTap: () => showAddServerWindow(context),
          ),
        ]),
        // Avec un seul serveur, Seerr reste sur la page du profil.
        if (several)
          ...settingsListGroup(
            context,
            SettingsLabelDivider(label: 'Demandes sur ${open?.label ?? ''}'),
            const [SeerrSettingsTile()],
          ),
      ],
    );
  }

  Future<void> _menu(BuildContext context, WidgetRef ref, ProfileServer server,
      bool isOpen) async {
    final box = context.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final corner =
        box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay);
    PopupMenuItem<_ServerAction> item(_ServerAction action, String label,
            [Color? color]) =>
        PopupMenuItem(
            value: action,
            child: Text(label,
                style: color == null ? null : TextStyle(color: color)));
    final action = await showGlassMenu<_ServerAction>(
      context: context,
      position: RelativeRect.fromLTRB(corner.dx, corner.dy,
          overlay.size.width - corner.dx, overlay.size.height - corner.dy),
      items: [
        if (ref.read(plexAccessProvider(server.serverId)) ==
            PlexAccess.reconnect)
          item(_ServerAction.reconnect, 'Reconnecter'),
        if (!isOpen) item(_ServerAction.open, 'Ouvrir ce serveur'),
        item(_ServerAction.rename, 'Renommer'),
        item(_ServerAction.remove, 'Retirer', AppColors.error),
      ],
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case _ServerAction.reconnect:
        await reconnectServer(context, ref, server);
      case _ServerAction.open:
        await openServer(context, ref, server);
      case _ServerAction.rename:
        await openSimpleTextInput(
          context,
          server.label,
          (value) => ref.read(serverLinkerProvider).rename(server, value),
          'Nom du serveur',
          'Vide, il reprend le nom donné par le serveur.',
          keyboardType: TextInputType.text,
          placeHolder: server.label,
        );
      case _ServerAction.remove:
        await showRemoveServer(context, server, isOpen: isOpen);
    }
  }
}

/// Demande avant d'oublier [server].
Future<void> showRemoveServer(BuildContext context, ProfileServer server,
    {required bool isOpen}) {
  final router = isOpen ? context.router.root : null;
  return showDialog<void>(
      context: context,
      builder: (_) => _RemoveServer(
          server: server,
          // Les pages ouvertes montraient les titres de ce serveur.
          onRemoved: isOpen
              ? () => router?.replaceAll([const DashboardRoute()])
              : null));
}

/// Dit que le serveur ouvert n'est plus accessible, avec de quoi y remédier.
void showPlexAccessNotice(BuildContext context, WidgetRef ref) {
  final server = ref.read(openServerProvider);
  if (server == null) return;
  final access = ref.read(plexAccessProvider(server.serverId));
  final several = (ref.read(currentProfileProvider)?.servers.length ?? 0) > 1;
  final (label, action) = switch (access) {
    PlexAccess.reconnect => (
        'Reconnecter',
        () => reconnectServer(context, ref, server)
      ),
    PlexAccess.removed when several => (
        'Retirer',
        () => showRemoveServer(context, server, isOpen: true)
      ),
    // Le refus d'un film se dit en l'ouvrant.
    _ => (null, null),
  };
  if (access != PlexAccess.reconnect && access != PlexAccess.removed) return;
  KinosSnack.show('« ${server.label} » : ${access.message}',
      context: context,
      permanent: true,
      showCloseButton: true,
      actionLabel: label,
      onActionPressed: action);
}

/// Redemande l'accord de Plex pour [server].
Future<void> reconnectServer(
    BuildContext context, WidgetRef ref, ProfileServer server) async {
  final accounts = await ref.read(sharedUtilityProvider).getAccounts();
  final account = accounts.where(server.matches).firstOrNull;
  if (account == null || !context.mounted) return;
  await showPlexReconnectWindow(context, account);
}

class _RemoveServer extends ConsumerStatefulWidget {
  const _RemoveServer({required this.server, this.onRemoved});
  final ProfileServer server;
  final VoidCallback? onRemoved;

  @override
  ConsumerState<_RemoveServer> createState() => _RemoveServerState();
}

class _RemoveServerState extends ConsumerState<_RemoveServer> {
  bool _busy = false;

  Future<void> _remove() async {
    if (_busy) return;
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    final removed = await ref.read(serverLinkerProvider).unlink(widget.server);
    if (navigator.mounted) navigator.pop();
    if (removed) widget.onRemoved?.call();
    KinosSnack.show(removed
        ? '« ${widget.server.label} » est retiré.'
        : "Aucun autre serveur ne s'ouvre : « ${widget.server.label} » reste.");
  }

  @override
  Widget build(BuildContext context) => GlassAlertDialog(
        title: Text('Retirer ${widget.server.label} ?'),
        content: const Text('Kinos oublie ce serveur et son compte Seerr. '
            'Vos séances restent dans le journal.'),
        actions: [
          OutlinedButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.localized.cancel),
          ),
          OutlinedButton(
            style: const ButtonStyle(
                foregroundColor: WidgetStatePropertyAll(AppColors.error)),
            onPressed: _busy ? null : _remove,
            child: Text(_busy ? 'Retrait…' : 'Retirer'),
          ),
        ],
      );
}
