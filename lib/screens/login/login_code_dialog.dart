import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'dart:async';

import 'package:async/async.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/auth_provider.dart';
import 'package:kinos/screens/shared/media/external_urls.dart' as ext;
import 'package:kinos/util/clipboard_helper.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:flutter/material.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/kinos_window.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> openLoginCodeDialog(
  BuildContext context, {
  required QuickConnectResult quickConnectInfo,
  required Function(BuildContext context, String secret) onAuthenticated,
}) {
  return showDialog(
    context: context,
    builder: (context) => LoginCodeDialog(
      quickConnectInfo: quickConnectInfo,
      onAuthenticated: onAuthenticated,
    ),
  );
}

class LoginCodeDialog extends ConsumerStatefulWidget {
  final QuickConnectResult quickConnectInfo;
  final Function(BuildContext context, String secret) onAuthenticated;
  const LoginCodeDialog({
    required this.quickConnectInfo,
    required this.onAuthenticated,
    super.key,
  });

  @override
  ConsumerState<LoginCodeDialog> createState() => _LoginCodeDialogState();
}

class _LoginCodeDialogState extends ConsumerState<LoginCodeDialog> {
  late QuickConnectResult quickConnectInfo = widget.quickConnectInfo;

  RestartableTimer? timer;

  @override
  void initState() {
    super.initState();
    createTimer();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  void createTimer() {
    timer?.cancel();
    timer = RestartableTimer(const Duration(seconds: 1), () async {
      final result = await ref.read(jellyApiProvider).quickConnectConnectGet(
            secret: quickConnectInfo.secret,
          );
      final newSecret = result.body?.secret;
      if (result.isSuccessful && result.body?.authenticated == true && newSecret != null) {
        widget.onAuthenticated.call(context, newSecret);
      } else {
        timer?.reset();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final code = quickConnectInfo.code;
    final serverName = ref.watch(authProvider.select((value) => value.serverLoginModel?.tempCredentials.serverName));
    return GlassDialog(
      child: KinosWindow(
        kind: serverName?.isNotEmpty == true
            ? "${context.localized.quickConnectTitle} · $serverName"
            : context.localized.quickConnectTitle,
        title: 'Saisissez ce code',
        hints: const [KeyHint('Échap', 'annuler')],
        actions: [
          OutlinedButton(
            onPressed: () async {
              final response = await ref.read(jellyApiProvider).quickConnectInitiate();
              if (response.isSuccessful && response.body != null) {
                setState(() {
                  quickConnectInfo = response.body!;
                });
                createTimer();
              }
            },
            child: const Text('Nouveau code'),
          ),
        ],
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.md,
            children: [
              if (code != null) ...[
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                    child: Text(code, style: AppTypography.heroEditorial, semanticsLabel: code),
                  ),
                ),
                Text(
                  context.localized.quickConnectEnterCodeDescription,
                  style: AppTypography.meta,
                  textAlign: TextAlign.center,
                ),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    OutlinedButton(
                      onPressed: () => context.copyToClipboard(code),
                      child: const Text('Copier le code'),
                    ),
                    FilledButton(
                      autofocus: true,
                      onPressed: () async {
                        final baseUrl = ref.read(serverUrlProvider);
                        if (baseUrl == null || baseUrl.isEmpty) return;
                        final url = buildServerUriFromBase(
                          baseUrl,
                          pathSegments: ['web'],
                          relativeUrl: '#/quickconnect',
                        )?.toString();
                        if (url != null && url.isNotEmpty) {
                          await ext.launchUrl(context, url);
                          timer?.reset();
                        }
                      },
                      child: Text(context.localized.openJellyfinQuickConnect),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
