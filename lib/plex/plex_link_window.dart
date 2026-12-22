import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart' as launcher;

import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/credentials_model.dart';
import 'package:kinos/plex/plex_access.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_linker.dart';
import 'package:kinos/providers/auth_provider.dart';
import 'package:kinos/providers/discovery_provider.dart';
import 'package:kinos/screens/login/widgets/login_server_step.dart';
import 'package:kinos/screens/login/widgets/login_step_parts.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/clipboard_helper.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';

/// Ouvre une page dans le navigateur. Faux si rien ne s'est ouvert.
final plexPageOpenerProvider =
    Provider<Future<bool> Function(Uri)>((ref) => (page) async {
          try {
            return await launcher.launchUrl(page,
                mode: launcher.LaunchMode.externalApplication);
          } catch (_) {
            return false;
          }
        });

/// Relie un serveur Plex au profil ouvert ou, à la [firstLogin], ouvre un
/// profil avec lui. Vrai si c'est fait.
Future<bool> showPlexLinkWindow(BuildContext context,
        {required bool firstLogin}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) =>
          GlassDialog(child: PlexLinkWindow(firstLogin: firstLogin)),
    ) ??
    false;

/// Redonne à Kinos l'accès au serveur Plex de [account], que Plex a retiré.
/// Vrai si c'est fait.
Future<bool> showPlexReconnectWindow(
        BuildContext context, AccountModel account) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => GlassDialog(
          child: PlexLinkWindow(firstLogin: false, reconnect: account)),
    ) ??
    false;

/// L'accord de la personne dans son navigateur, puis le choix du serveur s'il
/// y en a plusieurs.
class PlexLinkWindow extends ConsumerStatefulWidget {
  const PlexLinkWindow({required this.firstLogin, this.reconnect, super.key});
  final bool firstLogin;

  /// Le compte à reconnecter, plutôt qu'un serveur à ajouter.
  final AccountModel? reconnect;

  @override
  ConsumerState<PlexLinkWindow> createState() => _PlexLinkWindowState();
}

class _PlexLinkWindowState extends ConsumerState<PlexLinkWindow> {
  late String _deviceId;
  late PlexAuth _auth;

  /// L'accord reçu, tant qu'aucun serveur ne s'en sert.
  String? _token;
  PlexPin? _pin;
  bool _opened = true;
  PlexAccount? _owner;
  List<PlexServer> _servers = const [];
  String? _linking;

  /// Ce qui a échoué, et ce que « Réessayer » recommence.
  ({String message, VoidCallback retry})? _problem;

  @override
  void initState() {
    super.initState();
    _begin();
  }

  @override
  void dispose() {
    _giveBack();
    super.dispose();
  }

  /// Un accord qui ne sert à rien ne reste pas dans les appareils du compte.
  void _giveBack() {
    final token = _token;
    _token = null;
    if (token != null) unawaited(_auth.signOut(token).catchError((_) {}));
  }

  Set<String> get _linked => widget.firstLogin
      ? const {}
      : {...?ref.read(currentProfileProvider)?.servers.map((s) => s.serverId)};

  void _start() {
    _giveBack();
    setState(() {
      _pin = null;
      _opened = true;
      _owner = null;
      _servers = const [];
      _problem = null;
    });
    _begin();
  }

  Future<void> _begin() async {
    // Un appareil par ajout : retirer un serveur ne coupe pas les autres.
    _deviceId = CredentialsModel.createNewCredentials().deviceId;
    final auth = _auth = ref.read(plexAuthProvider)(_deviceId);
    try {
      final pin = await auth.start();
      if (!mounted) return;
      setState(() => _pin = pin);
      unawaited(ref.read(plexPageOpenerProvider)(pin.page).then((opened) {
        if (mounted) setState(() => _opened = opened);
      }));
      final token = await auth.waitForApproval(pin, cancelled: () => !mounted);
      if (!mounted) return;
      if (token == null) return _fail('La demande a expiré.', _start);
      _token = token;
      await _list();
    } on Exception {
      _fail('Plex ne répond pas.', _start);
    }
  }

  Future<void> _list() async {
    final token = _token;
    if (token == null) return _start();
    setState(() => _problem = null);
    try {
      final owner = await _auth.account(token);
      final servers = await _auth.servers(token);
      if (!mounted) return;
      if (widget.reconnect case final account?) {
        return await _reconnect(account, owner, servers);
      }
      if (servers.isEmpty) {
        return _fail(
            "Aucun serveur sur ce compte. Acceptez d'abord l'invitation reçue "
            'de Plex, puis réessayez.',
            _list);
      }
      setState(() {
        _owner = owner;
        _servers = servers;
      });
      if (servers.length == 1 && !_isLinked(servers.single)) {
        await _link(servers.single);
      }
    } on PlexUnauthorized {
      _fail('La demande a expiré.', _start);
    } on Exception {
      _fail('Plex ne répond pas.', _list);
    }
  }

  Future<void> _reconnect(
      AccountModel account, PlexAccount owner, List<PlexServer> servers) async {
    if (owner.id != plexAccountIdOf(account)) {
      return _fail(
          'Ce compte Plex est celui de ${owner.name}. Reconnectez '
          '${account.name}.',
          _start);
    }
    final machineId = plexMachineId(account.credentials.serverId);
    final server = servers.where((s) => s.machineId == machineId).firstOrNull;
    if (server == null) return _fail(PlexAccess.removed.message, _list);
    setState(() {
      _servers = [server];
      _linking = machineId;
    });
    final done = await ref.read(plexReconnectProvider)(account,
        owner: owner, server: server, deviceId: _deviceId);
    if (done) _token = null;
    if (!mounted) return;
    setState(() => _linking = null);
    if (!done) return _fail(LinkFailure.unreachable.message, _list);
    Navigator.of(context).pop(true);
    KinosSnack.show('« ${server.name} » est reconnecté.');
  }

  bool _isLinked(PlexServer server) =>
      _linked.contains(plexServerId(server.machineId));

  Future<void> _link(PlexServer server) async {
    final owner = _owner;
    if (owner == null || _linking != null) return;
    setState(() => _linking = server.machineId);
    // À partir d'ici, c'est le compte enregistré qui répond du jeton.
    _token = null;
    final failure = widget.firstLogin
        ? await ref
            .read(authProvider.notifier)
            .openPlex(owner, server, deviceId: _deviceId)
        : await ref
            .read(serverLinkerProvider)
            .linkPlex(owner, server, deviceId: _deviceId);
    if (!mounted) return;
    setState(() => _linking = null);
    if (failure != null) return _fail(failure.message, _start);
    Navigator.of(context).pop(true);
    if (!widget.firstLogin) {
      KinosSnack.show('« ${server.name} » est relié à votre profil.');
    }
  }

  void _fail(String message, VoidCallback retry) {
    if (!mounted) return;
    setState(() {
      _servers = const [];
      _problem = (message: message, retry: retry);
    });
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    final page = _pin?.page;
    final waiting = problem == null && _token == null && _owner == null;
    return PopScope(
      canPop: _linking == null,
      child: KinosWindow(
        kind: 'Serveurs',
        title: widget.reconnect == null
            ? 'Se connecter avec Plex'
            : 'Reconnecter Plex',
        hints: const [KeyHint('Échap', 'fermer')],
        actions: [
          OutlinedButton(
            onPressed:
                _linking == null ? () => Navigator.of(context).pop() : null,
            child: Text(context.localized.cancel),
          ),
          if (problem != null)
            FilledButton(
              key: const ValueKey('plex.retry'),
              autofocus: true,
              onPressed: problem.retry,
              child: const Text('Réessayer'),
            )
          else if (waiting)
            FilledButton(
              key: const ValueKey('plex.copy'),
              autofocus: true,
              onPressed: page == null
                  ? null
                  : () => context.copyToClipboard('$page',
                      customMessage: 'Lien copié'),
              child: const Text('Copier le lien'),
            ),
        ],
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: problem != null
              ? LoginInlineError(problem.message)
              : widget.reconnect == null &&
                      (_servers.length > 1 || _servers.any(_isLinked))
                  ? _choice()
                  : LoginStatusBlock(
                      showProgress: true,
                      title: waiting
                          ? _opened
                              ? 'Autorisez Kinos sur la page Plex ouverte '
                                  'dans votre navigateur.'
                              : "Le navigateur ne s'est pas ouvert. Copiez le "
                                  'lien, puis autorisez Kinos sur la page Plex.'
                          : _servers.isEmpty
                              ? 'Lecture de vos serveurs…'
                              : 'Connexion à ${_servers.first.name}…',
                      description: waiting
                          ? 'Kinos ne voit jamais votre mot de passe.'
                          : null,
                    ),
        ),
      ),
    );
  }

  Widget _choice() {
    final first = _servers.where((server) => !_isLinked(server)).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, server) in _servers.indexed) ...[
          if (index > 0) const SizedBox(height: AppSpacing.xs),
          LoginServerRow(
            key: ValueKey(server.machineId),
            server: DiscoveryInfo(
                id: server.machineId,
                name: server.name,
                address: '',
                endPointAddress: null),
            detail: _isLinked(server)
                ? 'Déjà dans votre profil'
                : server.owned
                    ? 'Votre serveur'
                    : 'Partagé avec vous',
            autofocus: server == first,
            selected: _isLinked(server),
            connecting: _linking == server.machineId,
            disabled: _isLinked(server) || _linking != null,
            onTap: () => _link(server),
          ),
        ],
      ],
    );
  }
}
