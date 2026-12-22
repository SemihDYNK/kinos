import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/plex/plex_access.dart';
import 'package:kinos/plex/plex_link_window.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_linker.dart';
import 'package:kinos/profiles/servers/server_selector.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';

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

/// Demande avant d'oublier [server].
Future<void> showRemoveServer(BuildContext context, ProfileServer server,
    {required bool isOpen}) {
  final router = isOpen ? context.router.root : null;
  return showGlassPanel<void>(context,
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
    if (mounted) GlassPanel.finish(context);
    if (navigator.mounted) navigator.pop();
    if (removed) widget.onRemoved?.call();
    KinosSnack.show(removed
        ? '« ${widget.server.label} » est retiré.'
        : "Aucun autre serveur ne s'ouvre : « ${widget.server.label} » reste.");
  }

  @override
  Widget build(BuildContext context) => PanelPage(
        title: 'Retirer ${widget.server.label} ?',
        body: 'Kinos oublie ce serveur et son compte Seerr. '
            'Vos séances restent dans le journal.',
        actions: [
          OutlinedButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.localized.cancel),
          ),
          OutlinedButton(
            style: PanelPage.dangerStyle,
            onPressed: _busy ? null : _remove,
            child: Text(_busy ? 'Retrait…' : 'Retirer'),
          ),
        ],
      );
}
