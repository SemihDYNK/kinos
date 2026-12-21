import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/server_passage.dart';
import 'package:kinos/profiles/servers/server_switcher.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/theme/app_theme.dart';

/// Ouvre [server] : deux lames de verre se ferment sur la page, l'accueil
/// change de serveur derrière elles, puis elles s'ouvrent sur ses films. Faux si son compte n'est
/// plus utilisable sur cet appareil.
Future<bool> openServer(
    BuildContext context, WidgetRef ref, ProfileServer server) async {
  final router = context.router.root;
  // Lus avant l'attente : la page d'où l'on part peut disparaître.
  final switcher = ref.read(serverSwitcherProvider.notifier);
  final passage = ref.read(serverPassageProvider);
  await passage.close(server.label);
  passage.home = null;
  final opened = switcher.switchTo(server);
  router.replaceAll([const DashboardRoute()]);
  final ok = await opened;
  passage.open().ignore();
  if (ok) return true;
  KinosSnack.show('« ${server.label} » n\'est plus connecté sur cet appareil. '
      'Retirez-le puis ajoutez-le de nouveau.');
  return false;
}

/// L'accueil pendant le changement, derrière les lames de
/// [ServerPassageView] (ou seul, là où elles n'existent pas).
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
