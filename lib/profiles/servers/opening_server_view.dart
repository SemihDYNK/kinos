import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/server_switcher.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/theme/app_theme.dart';

/// Ouvre [server] : l'accueil d'abord, qui s'efface pendant le changement,
/// puis reparaît avec les films de l'autre serveur. Faux si son compte n'est
/// plus utilisable sur cet appareil.
Future<bool> openServer(
    BuildContext context, WidgetRef ref, ProfileServer server) async {
  final router = context.router.root;
  final opened = ref.read(serverSwitcherProvider.notifier).switchTo(server);
  router.replaceAll([const DashboardRoute()]);
  if (await opened) return true;
  KinosSnack.show('« ${server.label} » n\'est plus connecté sur cet appareil. '
      'Retirez-le puis ajoutez-le de nouveau.');
  return false;
}

/// L'accueil pendant le passage d'un serveur à l'autre.
class OpeningServerView extends StatelessWidget {
  const OpeningServerView({required this.server, super.key});
  final ProfileServer server;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: AppColors.background,
        child: Center(
          child: Semantics(
            liveRegion: true,
            child: Text('Ouverture de ${server.label}…',
                style: AppTypography.cardTitle
                    .copyWith(color: AppColors.textSecondary)),
          ),
        ),
      );
}
