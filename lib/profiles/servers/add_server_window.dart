import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_link_window.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_linker.dart';
import 'package:kinos/providers/discovery_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/screens/login/widgets/add_server_dialog.dart';
import 'package:kinos/screens/login/widgets/login_server_step.dart';
import 'package:kinos/screens/login/widgets/login_step_parts.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/screens/shared/outlined_text_field.dart';
import 'package:kinos/services/local_network_permission.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

Future<void> showAddServerWindow(BuildContext context) => showDialog<void>(
      context: context,
      builder: (context) => const GlassDialog(child: AddServerWindow()),
    );

/// Les serveurs déjà connus de cet appareil qui ne sont pas dans le profil.
final knownServersProvider =
    FutureProvider.autoDispose<List<DiscoveryInfo>>((ref) async {
  final linked = {
    ...?ref.watch(currentProfileProvider)?.servers.map((s) => s.serverId)
  };
  final accounts = await ref.watch(sharedUtilityProvider).getAccounts();
  final seen = <String>{};
  return [
    for (final account in accounts)
      if (!linked.contains(account.credentials.serverId) &&
          seen.add(account.credentials.serverId))
        DiscoveryInfo(
            id: account.credentials.serverId,
            name: account.credentials.serverName,
            address: account.credentials.url,
            endPointAddress: null)
  ];
});

/// Ajoute un serveur au profil, en deux étapes comme la connexion : le
/// serveur, puis le compte qu'on y a.
class AddServerWindow extends ConsumerStatefulWidget {
  const AddServerWindow({super.key});

  @override
  ConsumerState<AddServerWindow> createState() => _AddServerWindowState();
}

class _AddServerWindowState extends ConsumerState<AddServerWindow> {
  final _name = TextEditingController();
  final _password = TextEditingController();
  FoundServer? _server;
  String? _connecting;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _find(String address) async {
    if (_connecting != null) return;
    setState(() {
      _connecting = address;
      _error = null;
    });
    final found = await ref.read(serverLinkerProvider).find(address);
    if (!mounted) return;
    setState(() {
      _connecting = null;
      _error = found.failure?.message;
      if (found.failure == null) _server = found;
    });
  }

  Future<void> _type() async {
    final address = await showAddServerDialog(context);
    if (!mounted || address == null || address.trim().isEmpty) return;
    await _find(address);
  }

  Future<void> _plex() async {
    if (await showPlexLinkWindow(context, firstLogin: false) && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _link() async {
    final server = _server;
    if (server == null || _busy) return;
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Indiquez votre nom sur ce serveur.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final failure = await ref.read(serverLinkerProvider).link(
        url: server.address,
        userName: _name.text.trim(),
        password: _password.text);
    if (!mounted) return;
    if (failure == null) {
      navigator.pop();
      KinosSnack.show('« ${server.serverName} » est relié à votre profil.');
      return;
    }
    setState(() {
      _busy = false;
      _error = failure.message;
    });
  }

  void _back() => setState(() {
        _server = null;
        _error = null;
        _password.clear();
      });

  @override
  Widget build(BuildContext context) {
    final server = _server;
    return KinosWindow(
      kind: server == null ? 'Serveurs' : 'Ajouter un serveur',
      title: server == null
          ? 'Ajouter un serveur'
          : server.serverName.isEmpty
              ? server.address
              : server.serverName,
      hints: const [KeyHint('Échap', 'fermer')],
      actions: [
        if (server == null)
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.localized.cancel),
          )
        else ...[
          OutlinedButton(
            onPressed: _busy ? null : _back,
            child: const Text('Retour'),
          ),
          FilledButton(
            onPressed: _busy ? null : _link,
            child: Text(_busy ? 'Connexion…' : 'Ajouter'),
          ),
        ],
      ],
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: server == null ? _serverStep() : _accountStep(server),
      ),
    );
  }

  Widget _serverStep() => LoginServerStep(
        showHeader: false,
        addLabel: 'Saisir une adresse',
        savedServers: ref.watch(knownServersProvider).valueOrNull ?? const [],
        discoveredServers: kIsWeb
            ? const AsyncData(<DiscoveryInfo>[])
            : ref.watch(serverDiscoveryProvider),
        allowDiscovery: !kIsWeb,
        onServerSelected: (server) => _find(server.address),
        onAddServer: _type,
        onPlex: ref.watch(plexVisibleProvider) ? _plex : null,
        onRetryDiscovery: () => ref.invalidate(serverDiscoveryProvider),
        onRequestPermission: () async {
          if (await requestLocalNetworkPermission() ==
              LocalNetworkPermissionStatus.denied) {
            await openLocalNetworkPermissionSettings();
          }
          if (mounted) ref.invalidate(serverDiscoveryProvider);
        },
        connectingAddress: _connecting,
        errorMessage: _error,
      );

  Widget _accountStep(FoundServer server) => AutofillGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Le compte que vous avez sur ce serveur. Votre journal et vos '
              'notes restent les mêmes.',
              style:
                  AppTypography.meta.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedTextField(
              controller: _name,
              autoFocus: true,
              autocorrect: false,
              autoFillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
              label: context.localized.userName,
              onSubmitted: (_) => FocusScope.of(context).nextFocus(),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedTextField(
              controller: _password,
              autocorrect: false,
              autoFillHints: const [AutofillHints.password],
              keyboardType: TextInputType.visiblePassword,
              textInputAction: TextInputAction.go,
              label: context.localized.password,
              onSubmitted: (_) => _link(),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: AppSpacing.md),
              LoginInlineError(error),
            ],
          ],
        ),
      );
}
