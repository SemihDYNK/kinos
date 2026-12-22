import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/models/credentials_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/plex/plex_account.dart' show isPlexServer;
import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_link_window.dart' show plexPageOpenerProvider;
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/seerr_api_provider.dart';
import 'package:kinos/providers/seerr_service_provider.dart' show SeerrLocalAuthFailure, SeerrPlexAuthFailure;
import 'package:kinos/providers/seerr_dashboard_provider.dart';
import 'package:kinos/providers/seerr_user_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/settings/widgets/settings_message_box.dart';
import 'package:kinos/screens/shared/adaptive_dialog.dart';
import 'package:kinos/screens/shared/animated_fade_size.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/screens/shared/focused_outlined_text_field.dart';
import 'package:kinos/screens/shared/outlined_text_field.dart';
import 'package:kinos/seerr/seerr_models.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/clipboard_helper.dart';
import 'package:kinos/util/kinos_config.dart';
import 'package:kinos/util/localization_helper.dart';

final _stackTracePattern = RegExp(r'\n#\d');
String _sanitizeErrorMessage(Object error) {
  var str = error.toString();
  final match = _stackTracePattern.firstMatch(str);
  if (match != null) str = str.substring(0, match.start).trim();
  // Une page HTML à la place d'une réponse de l'API : l'adresse ne mène
  // pas à Seerr. Inutile d'afficher la page.
  final html = RegExp(r'<!doctype|<html', caseSensitive: false).firstMatch(str);
  if (html != null) {
    str = '${str.substring(0, html.start).trim()}\n'
        'Le serveur a répondu par une page web : vérifiez que l\'adresse est '
        'celle de Seerr, sans chemin après le domaine.';
  }
  return str;
}

Future<void> showSeerrConnectionDialog(BuildContext context) {
  return showDialogAdaptive(
    context: context,
    builder: (context) => const SeerrConnectionDialog(),
  );
}

enum SeerrAuthTab {
  plex,
  jellyfin,
  local,
  apiKey;

  String label(BuildContext context) => switch (this) {
        SeerrAuthTab.plex => 'Plex',
        SeerrAuthTab.apiKey => context.localized.seerrAuthApiKey,
        SeerrAuthTab.local => context.localized.seerrAuthLocal,
        SeerrAuthTab.jellyfin => context.localized.seerrAuthJellyfin,
      };
}

class SeerrConnectionDialog extends StatelessWidget {
  const SeerrConnectionDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 640,
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.localized.seerr,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(IconsaxPlusBold.close_circle),
                ),
              ],
            ),
            // Un message d'erreur ou des en-têtes peuvent dépasser la fenêtre.
            const Flexible(child: SingleChildScrollView(child: SeerrConnectionForm())),
          ],
        ),
      ),
    );
  }
}

/// La connexion à Seerr (champs, état, déconnexion), partagée par la fenêtre
/// des réglages et le tutoriel de premier démarrage.
class SeerrConnectionForm extends ConsumerStatefulWidget {
  const SeerrConnectionForm({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() => _SeerrConnectionFormState();
}

class _SeerrConnectionFormState extends ConsumerState<SeerrConnectionForm> {
  late final TextEditingController apiKeyController;
  late final TextEditingController serverController;
  late final TextEditingController localEmailController;
  late final TextEditingController localPasswordController;
  late final TextEditingController jfUsernameController;
  late final TextEditingController jfPasswordController;
  late final TextEditingController headerKeyController;
  late final TextEditingController headerValueController;

  /// Le compte à donner à Seerr est celui du serveur ouvert : Plex ou
  /// Jellyfin, jamais les deux.
  late final SeerrAuthTab _serverTab;
  late SeerrAuthTab selectedTab;

  /// L'accord attendu sur plex.tv, et si le navigateur s'est ouvert.
  PlexPin? _plexPin;
  bool _plexOpened = true;
  int _plexAttempt = 0;

  SeerrUserModel? seerrUser;
  bool loading = true;
  bool processing = false;
  String? error;
  String? warning;

  bool get _hasPresetSeerrBaseUrl => KinosConfig.seerrBaseUrl?.isNotEmpty == true;

  @override
  void initState() {
    super.initState();
    final account = ref.read(userProvider);
    final creds = account?.seerrCredentials;
    _serverTab = isPlexServer(account?.credentials.serverId ?? '') ? SeerrAuthTab.plex : SeerrAuthTab.jellyfin;
    selectedTab = _serverTab;
    apiKeyController = TextEditingController(text: creds?.apiKey ?? '');
    serverController = TextEditingController(text: KinosConfig.seerrBaseUrl ?? creds?.serverUrl ?? '');
    localEmailController = TextEditingController();
    localPasswordController = TextEditingController();
    jfUsernameController = TextEditingController();
    jfPasswordController = TextEditingController();
    headerKeyController = TextEditingController();
    headerValueController = TextEditingController();
    customHeaders.addAll(creds?.customHeaders ?? {});
    Future.microtask(_refreshSession);
  }

  @override
  void dispose() {
    apiKeyController.dispose();
    serverController.dispose();
    localEmailController.dispose();
    localPasswordController.dispose();
    jfUsernameController.dispose();
    jfPasswordController.dispose();
    headerKeyController.dispose();
    headerValueController.dispose();
    super.dispose();
  }

  final Map<String, String> customHeaders = {};

  void _addHeader() {
    final key = headerKeyController.text.trim();
    final value = headerValueController.text.trim();
    if (key.isEmpty) return;
    setState(() {
      customHeaders[key] = value;
      headerKeyController.text = '';
      headerValueController.text = '';
    });
    ref.read(userProvider.notifier).setSeerrCustomHeaders(customHeaders);
  }

  void _removeHeader(String key) {
    setState(() {
      customHeaders.remove(key);
    });
    ref.read(userProvider.notifier).setSeerrCustomHeaders(customHeaders);
  }

  Future<void> _refreshSession() async {
    final serverUrl = (KinosConfig.seerrBaseUrl?.trim().isNotEmpty == true)
        ? KinosConfig.seerrBaseUrl?.trim()
        : (serverController.text.trim().isNotEmpty
            ? serverController.text.trim()
            : ref.read(userProvider)?.seerrCredentials?.serverUrl.trim());
    if (serverUrl != null && serverUrl.isNotEmpty) {
      if (!_hasPresetSeerrBaseUrl) {
        ref.read(userProvider.notifier).setSeerrServerUrl(serverUrl);
      }
      serverController.text = serverUrl;
    }

    final creds = ref.read(userProvider)?.seerrCredentials;
    final hasApiKey = creds?.apiKey.isNotEmpty == true;
    final hasSessionCookie = creds?.sessionCookie.isNotEmpty == true;

    if (!hasApiKey && !hasSessionCookie) {
      if (!mounted) return;
      setState(() {
        seerrUser = null;
        error = null;
        loading = false;
      });
      return;
    }

    setState(() {
      loading = true;
      error = null;
    });

    try {
      final user = await ref.read(seerrUserProvider.notifier).refreshUser();
      if (!mounted) return;

      seerrUser = user;
      error = user == null ? context.localized.seerrUserFetchFailed : null;
    } catch (e) {
      if (!mounted) return;
      seerrUser = null;
      error = e.toString();
    } finally {
      if (mounted) {
        loading = false;
        setState(() {});
      }
    }
  }

  Future<bool> _applyServerUrl() async {
    warning = null;
    error = null;
    final rawUrl = serverController.text.trim();
    if (rawUrl.isEmpty) {
      if (mounted) {
        setState(() {
          error = context.localized.seerrEnterServerUrlFirst;
        });
      }
      return false;
    }

    final probed = await probeAndNormalizeUrl(rawUrl, probeSeerrUrl);
    final result = (url: await seerrRootUrl(probed.url), probed: probed.probed);

    if (!mounted) return false;

    if (!result.probed) {
      warning = context.localized.seerrUrlSchemeWarning;
    }

    if (result.url != rawUrl) {
      serverController.text = result.url;
    }
    ref.read(userProvider.notifier).setSeerrServerUrl(result.url);
    if (mounted) setState(() {});
    return true;
  }

  Future<bool> _beginProcessing() async {
    setState(() {
      processing = true;
      error = null;
      warning = null;
    });
    if (!await _applyServerUrl()) {
      if (mounted) setState(() => processing = false);
      return false;
    }
    return true;
  }

  Future<void> _useApiKey() async {
    if (!await _beginProcessing()) return;

    final apiKey = apiKeyController.text.trim();
    ref.read(userProvider.notifier).setSeerrApiKey(apiKey);
    if (apiKey.isNotEmpty) {
      ref.read(userProvider.notifier).setSeerrSessionCookie('');
    }

    await _refreshSession();

    if (mounted) {
      KinosSnack.show(context.localized.seerrApiKeySaved, context: context);
    }

    if (mounted) {
      setState(() {
        processing = false;
      });
      ref.read(seerrDashboardProvider.notifier).clear();
    }
  }

  Future<void> _loginLocal() async {
    // Lus avant tout : Seerr refuse un champ vide par une erreur 500 peu
    // parlante.
    final email = localEmailController.text.trim();
    final password = localPasswordController.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => error = email.isEmpty
          ? 'Saisissez l\'e-mail du compte Seerr.'
          : 'Saisissez le mot de passe du compte Seerr.');
      return;
    }
    if (!await _beginProcessing()) return;

    try {
      final cookie = await ref.read(seerrApiProvider).authenticateLocal(
            email: email,
            password: password,
            headers: customHeaders.isEmpty ? null : customHeaders,
          );
      ref.read(userProvider.notifier).setSeerrSessionCookie(cookie);
      ref.read(userProvider.notifier).setSeerrApiKey('');
      await _refreshSession();
      if (mounted) {
        KinosSnack.show(context.localized.seerrLoggedIn, context: context);
      }
    } catch (e) {
      if (mounted) {
        final message = _localAuthMessage(e);
        error = message;
        KinosSnack.show(message, context: context);
      }
    } finally {
      if (mounted) {
        setState(() {
          processing = false;
        });
        ref.read(seerrDashboardProvider.notifier).clear();
      }
    }
  }

  /// La raison d'un échec de connexion locale, d'après la réponse de Seerr.
  /// Seerr ne cherche un compte local que par e-mail (en minuscules), et un
  /// compte créé sans mot de passe ne peut pas se connecter.
  static String _localAuthMessage(Object error) => switch (error) {
        SeerrLocalAuthFailure(status: 403) =>
          'Seerr refuse ces identifiants. Utilisez l\'e-mail du compte local '
              '(pas son nom) et son mot de passe Seerr ; un compte créé sans '
              'mot de passe doit en recevoir un dans Seerr (Utilisateurs → '
              'le compte → Mot de passe).',
        SeerrLocalAuthFailure(status: 500, :final message?)
            when message.contains('provide both') =>
          'Seerr n\'a reçu qu\'un champ sur deux (e-mail ou mot de passe '
              'vide à l\'arrivée). Ressaisissez-les puis réessayez.',
        SeerrLocalAuthFailure(status: 500, :final message?)
            when message.contains('disabled') =>
          'La connexion par mot de passe est désactivée dans Seerr.',
        SeerrLocalAuthFailure(:final status, :final message) =>
          'Seerr a refusé la connexion ($status${message == null ? '' : ' : $message'}).',
        _ => _sanitizeErrorMessage(error),
      };

  Future<void> _loginJellyfin() async {
    if (!await _beginProcessing()) return;

    try {
      final cookie = await ref.read(seerrApiProvider).authenticateJellyfin(
            username: jfUsernameController.text.trim(),
            password: jfPasswordController.text,
            headers: customHeaders.isEmpty ? null : customHeaders,
          );
      ref.read(userProvider.notifier).setSeerrSessionCookie(cookie);
      ref.read(userProvider.notifier).setSeerrApiKey('');
      await _refreshSession();
      if (mounted) {
        KinosSnack.show(context.localized.seerrLoggedIn, context: context);
      }
    } catch (e) {
      if (mounted) {
        final message = _sanitizeErrorMessage(e);
        error = message;
        KinosSnack.show(message, context: context);
      }
    } finally {
      if (mounted) {
        setState(() {
          processing = false;
        });
        ref.read(seerrDashboardProvider.notifier).clear();
      }
    }
  }

  /// L'accord de la personne dans son navigateur, puis la session Seerr.
  Future<void> _loginPlex() async {
    if (!await _beginProcessing()) return;
    final attempt = ++_plexAttempt;
    bool cancelled() => !mounted || attempt != _plexAttempt;
    // Un appareil Plex pour Seerr seul : il garde cet accord, que retirer le
    // serveur de Kinos ne doit pas couper.
    final auth = ref.read(plexAuthProvider)(CredentialsModel.createNewCredentials().deviceId);
    void giveBack(String token) => unawaited(auth.signOut(token).catchError((_) {}));

    try {
      final pin = await auth.start();
      if (cancelled()) return;
      setState(() {
        _plexPin = pin;
        _plexOpened = true;
      });
      unawaited(ref.read(plexPageOpenerProvider)(pin.page).then((opened) {
        if (!cancelled()) setState(() => _plexOpened = opened);
      }));
      final token = await auth.waitForApproval(pin, cancelled: cancelled);
      if (cancelled()) {
        if (token != null) giveBack(token);
        return;
      }
      if (token == null) {
        error = 'La demande a expiré. Réessayez.';
        return;
      }
      setState(() => _plexPin = null);
      final String cookie;
      try {
        cookie = await ref.read(seerrApiProvider).authenticatePlex(token);
      } on SeerrPlexAuthFailure catch (failure) {
        // Dans le doute (coupure, erreur de Seerr), il a pu garder l'accord :
        // le retirer lui couperait Plex.
        if (failure.refused) giveBack(token);
        rethrow;
      }
      if (cancelled()) return;
      ref.read(userProvider.notifier).setSeerrSessionCookie(cookie);
      ref.read(userProvider.notifier).setSeerrApiKey('');
      await _refreshSession();
      if (mounted) {
        KinosSnack.show(context.localized.seerrLoggedIn, context: context);
      }
    } catch (e) {
      if (!cancelled()) error = _plexAuthMessage(e);
    } finally {
      if (!cancelled()) {
        setState(() {
          processing = false;
          _plexPin = null;
        });
        ref.read(seerrDashboardProvider.notifier).clear();
      }
    }
  }

  void _cancelPlex() {
    if (_plexPin == null) return;
    _plexAttempt++;
    setState(() {
      _plexPin = null;
      processing = false;
    });
  }

  static String _plexAuthMessage(Object error) => switch (error) {
        SeerrPlexAuthFailure(disabled: true) =>
          'Ce Seerr n\'accepte pas les comptes Plex. Utilisez un compte local '
              'ou une clé API.',
        SeerrPlexAuthFailure(status: 403) =>
          'Seerr refuse ce compte Plex. Son administrateur doit l\'importer '
              '(Utilisateurs → Importer depuis Plex) ou autoriser les '
              'nouvelles connexions Plex.',
        SeerrPlexAuthFailure(:final status, :final message) =>
          'Seerr a refusé la connexion ($status${message == null ? '' : ' : $message'}).',
        PlexUnreachable() || PlexFailure() || PlexUnauthorized() => 'Plex ne répond pas.',
        _ => _sanitizeErrorMessage(error),
      };

  Future<void> _logout() async {
    final serverUrl = serverController.text.trim();
    if (serverUrl.isNotEmpty) {
      ref.read(userProvider.notifier).setSeerrServerUrl(serverUrl);
    }
    setState(() {
      processing = true;
      error = null;
      warning = null;
    });

    try {
      await ref.read(seerrApiProvider).logout();
    } catch (e) {
      if (mounted) {
        final message = _sanitizeErrorMessage(e);
        error = message;
        KinosSnack.show(message, context: context);
      }
    } finally {
      ref.read(userProvider.notifier).logoutSeerr();
      await _refreshSession();
      if (mounted) {
        setState(() {
          processing = false;
        });
      }
    }
  }

  Widget _errorBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(IconsaxPlusLinear.warning_2, color: Theme.of(context).colorScheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              error!,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _loggedInContent() {
    final serverUrl = ref.read(userProvider)?.seerrCredentials?.serverUrl ?? '';
    final displayName =
        seerrUser?.displayName ?? seerrUser?.username ?? seerrUser?.email ?? context.localized.seerrUnknownUser;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        if (error != null) _errorBanner(),
        if (warning != null) SettingsMessageBox(warning!, messageType: MessageType.warning),
        if (serverUrl.isNotEmpty)
          Flexible(
            child: Text(
              context.localized.seerrConnectedToServer(serverUrl),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        Row(
          spacing: 8,
          children: [
            seerrUser?.avatar != null && seerrUser!.avatar!.isNotEmpty
                ? CircleAvatar(backgroundImage: NetworkImage(seerrUser!.avatar!))
                : CircleAvatar(child: Icon(KinosItemType.person.icon)),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(displayName),
                Text(seerrUser?.email ?? seerrUser?.username ?? ''),
              ],
            )
          ],
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            FilledButton(
              onPressed: processing ? null : _logout,
              child: Text(context.localized.logout),
            ),
          ],
        ),
      ],
    );
  }

  Widget _authContent() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        if (error != null) _errorBanner(),
        if (warning != null) SettingsMessageBox(warning!, messageType: MessageType.warning),
        FocusedOutlinedTextField(
          label: context.localized.seerrServer,
          controller: serverController,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.next,
          enabled: !_hasPresetSeerrBaseUrl,
          onSubmitted: (_) async {
            await _applyServerUrl();
            await _refreshSession();
          },
        ),
        const SizedBox(height: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                context.localized.seerrCustomHeaders,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: OutlinedTextField(
                    label: context.localized.seerrHeader,
                    controller: headerKeyController,
                    textInputAction: TextInputAction.next,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: OutlinedTextField(
                    label: context.localized.seerrHeaderValue,
                    controller: headerValueController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) {
                      _addHeader();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: _addHeader,
                  icon: const Icon(IconsaxPlusBold.add_circle),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (customHeaders.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: customHeaders.entries
                    .map(
                      (e) => InputChip(
                        label: Text('${e.key}: ${e.value}'),
                        onDeleted: () => _removeHeader(e.key),
                      ),
                    )
                    .toList(),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: SegmentedButton<SeerrAuthTab>(
            segments: [_serverTab, SeerrAuthTab.local, SeerrAuthTab.apiKey]
                .map(
                  (tab) => ButtonSegment(
                    value: tab,
                    label: Text(tab.label(context)),
                  ),
                )
                .toList(),
            selected: {selectedTab},
            onSelectionChanged: (value) {
              _cancelPlex();
              setState(() {
                selectedTab = value.first;
              });
            },
            showSelectedIcon: false,
          ),
        ),
        AnimatedFadeSize(child: _authForm()),
      ],
    );
  }

  Widget _authForm() {
    switch (selectedTab) {
      case SeerrAuthTab.plex:
        final pin = _plexPin;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            Text(
              pin == null
                  ? 'Utilisez le compte Plex que Seerr connaît. La page de Plex '
                      's\'ouvre dans votre navigateur ; Kinos ne voit jamais '
                      'votre mot de passe.'
                  : _plexOpened
                      ? 'Autorisez Kinos sur la page Plex ouverte dans votre navigateur.'
                      : 'Le navigateur ne s\'est pas ouvert. Copiez le lien, puis '
                          'autorisez Kinos sur la page Plex.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: AppSpacing.sm,
              children: [
                if (pin != null) ...[
                  OutlinedButton(
                    onPressed: _cancelPlex,
                    child: Text(context.localized.cancel),
                  ),
                  FilledButton(
                    autofocus: true,
                    onPressed: () => context.copyToClipboard('${pin.page}', customMessage: 'Lien copié'),
                    child: const Text('Copier le lien'),
                  ),
                ] else
                  FilledButton(
                    onPressed: processing ? null : _loginPlex,
                    child: processing
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator())
                        : const Text('Se connecter avec Plex'),
                  ),
              ],
            ),
          ],
        );
      case SeerrAuthTab.apiKey:
        return Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            FocusedOutlinedTextField(
              label: context.localized.seerrAuthApiKey,
              controller: apiKeyController,
              keyboardType: TextInputType.visiblePassword,
              onSubmitted: (_) => _useApiKey(),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                FilledButton(
                  onPressed: processing ? null : _useApiKey,
                  child: processing
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator())
                      : Text(context.localized.save),
                ),
              ],
            ),
          ],
        );
      case SeerrAuthTab.local:
        return Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            AutofillGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 12,
                children: [
                  OutlinedTextField(
                    // Seerr ne connaît un compte local que par son e-mail.
                    label: context.localized.email,
                    controller: localEmailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                  ),
                  OutlinedTextField(
                    controller: localPasswordController,
                    textInputAction: TextInputAction.done,
                    keyboardType: TextInputType.visiblePassword,
                    label: context.localized.password,
                    onSubmitted: (_) => _loginLocal(),
                  ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                FilledButton(
                  onPressed: processing ? null : _loginLocal,
                  child: processing
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator())
                      : Text(context.localized.login),
                ),
              ],
            ),
          ],
        );
      case SeerrAuthTab.jellyfin:
        return Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            AutofillGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 12,
                children: [
                  OutlinedTextField(
                    label: context.localized.username,
                    controller: jfUsernameController,
                    textInputAction: TextInputAction.next,
                  ),
                  OutlinedTextField(
                    controller: jfPasswordController,
                    textInputAction: TextInputAction.done,
                    keyboardType: TextInputType.visiblePassword,
                    label: context.localized.password,
                    onSubmitted: (_) => _loginJellyfin(),
                  ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                FilledButton(
                  onPressed: processing ? null : _loginJellyfin,
                  child: processing
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator())
                      : Text(context.localized.login),
                ),
              ],
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: CircularProgressIndicator(strokeCap: StrokeCap.round),
      );
    }
    return AnimatedFadeSize(child: seerrUser != null ? _loggedInContent() : _authContent());
  }
}
