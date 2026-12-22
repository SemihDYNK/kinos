import 'package:kinos/providers/incognito_mode_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/shared/media/external_urls.dart' as urls;
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';
import 'anilist_account.dart';
import 'anilist_client.dart';
import 'anilist_runtime.dart';
import 'anilist_ui_service.dart';

Future<void> showAnilistAccountDialog(BuildContext context) =>
    showKinosWindow<void>(context, builder: (_) => const _AccountDialog());

class _AccountDialog extends ConsumerWidget {
  const _AccountDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(
        userProvider.select(
            (u) => (u?.id, u?.credentials.serverId, u?.credentials.url)),
        (a, b) {
      if (a != b && context.mounted) Navigator.of(context).pop();
    });
    final l = context.localized;
    return KinosWindow(
        title: l.anilistAccount,
        scrolls: true,
        actions: [
          OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l.close))
        ],
        child: const AnilistAccountPanel());
  }
}

/// Le compte AniList (connexion, jeton, synchronisation), partagé par la
/// fenêtre des réglages et le tutoriel de premier démarrage.
class AnilistAccountPanel extends ConsumerStatefulWidget {
  const AnilistAccountPanel({super.key});
  @override
  ConsumerState<AnilistAccountPanel> createState() => _AccountPanelState();
}

class _AccountPanelState extends ConsumerState<AnilistAccountPanel> {
  final token = TextEditingController();
  bool busy = false;
  String? error;
  int? httpStatus;
  @override
  void dispose() {
    token.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      httpStatus = null;
    });
    try {
      await task();
      if (mounted) token.clear();
    } on AnilistUnauthorized {
      if (mounted) error = 'auth';
    } on AnilistAccountSaveFailed {
      if (mounted) error = 'storage';
    } on AnilistUnavailable catch (failure) {
      if (mounted) {
        error = 'connection';
        httpStatus = failure.statusCode;
      }
    } on Exception {
      if (mounted) error = 'connection';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final connection = ref.watch(anilistConnectionProvider);
    final status = ref.watch(anilistSyncStatusProvider);
    final actions = ref.watch(anilistUiServiceProvider);
    final l = context.localized;
    final incognito = ref.watch(incognitoProvider);
    String message(String? value) => switch (value) {
          'auth' => l.anilistAuthError,
          'mapping' => l.anilistMappingError,
          _ => l.anilistNetworkError
        };
    String connectionMessage() => switch (error) {
          'auth' => l.anilistTokenRejected,
          'storage' => l.anilistAccountSaveError,
          _ => l.anilistConnectFailed(
              httpStatus == null ? 'network' : 'HTTP $httpStatus')
        };
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          connection.when(
              loading: () => const LinearProgressIndicator(),
              error: (_, __) => Column(children: [
                    Text(l.anilistUnavailable),
                    TextButton(
                        onPressed: busy
                            ? null
                            : () => ref.invalidate(anilistConnectionProvider),
                        child: Text(l.anilistRetry))
                  ]),
              data: (account) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(account?.name ?? l.anilistDisconnected,
                            style: Theme.of(context).textTheme.titleMedium),
                        if (account != null) ...[
                          SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              title: Text(l.anilistSyncEnabled),
                              subtitle: Text(l.anilistSyncExplanation),
                              value: account.enabled,
                              onChanged: busy
                                  ? null
                                  : (value) =>
                                      run(() => actions.setEnabled(value))),
                          if (account.enabled)
                            Text(incognito
                                ? l.anilistIncognitoPaused
                                : status == null
                                    ? l.anilistSyncReady
                                    : message(status)),
                          Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => run(actions.disconnect),
                                  child: Text(l.anilistDisconnect))),
                        ],
                        if (account == null || status == 'auth') ...[
                          const SizedBox(height: AppSpacing.md),
                          Text(l.anilistAuthInstructions),
                          const SizedBox(height: AppSpacing.sm),
                          Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                  onPressed: busy
                                      ? null
                                      : () => run(() => urls.launchUrl(
                                          context,
                                          anilistAuthorizationUri()
                                              .toString())),
                                  icon: const Icon(Icons.open_in_new),
                                  label: Text(l.anilistConnectBrowser))),
                          const SizedBox(height: AppSpacing.sm),
                          WindowField(
                              label: l.anilistAccessToken,
                              builder: (decoration) => TextField(
                                  controller: token,
                                  obscureText: true,
                                  enableSuggestions: false,
                                  autocorrect: false,
                                  decoration: decoration,
                                  onSubmitted: busy
                                      ? null
                                      : (_) => run(
                                          () => actions.connect(token.text)))),
                          const SizedBox(height: AppSpacing.sm),
                          Align(
                              alignment: Alignment.centerLeft,
                              child: FilledButton(
                                  onPressed: busy
                                      ? null
                                      : () => run(
                                          () => actions.connect(token.text)),
                                  child: Text(l.anilistConnect))),
                        ],
                      ])),
          if (error != null)
            Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(connectionMessage())),
          if (busy) const LinearProgressIndicator(),
        ]);
  }
}
