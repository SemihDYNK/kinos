import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/profiles/servers/opening_server_view.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_selector.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

/// Quitte le profil ouvert pour l'écran des profils. Son compte reste
/// connecté sur cet appareil.
Future<void> switchProfile(BuildContext context, WidgetRef ref) async {
  // La page d'où l'on part peut disparaître avant la fin.
  final router = context.router;
  await ref.read(userProvider.notifier).logoutUser();
  await router.replaceAll([LoginRoute()]);
}

/// Le menu de la bulle du profil : ses serveurs s'il en a plusieurs, et le
/// changement de profil.
Future<void> showProfileMenu(BuildContext context, WidgetRef ref) async {
  final servers = ref.read(currentProfileProvider)?.servers ?? const [];
  final open = ref.read(openServerProvider);
  final name = ref.read(profileUserProvider)?.name ?? '';

  PopupMenuItem<VoidCallback> line(String label, VoidCallback action,
          {Widget? trailing, bool selected = false}) =>
      PopupMenuItem(
        value: action,
        child: Semantics(
          selected: selected,
          child: Row(children: [
            Expanded(
                child:
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
            if (trailing != null) ...[
              const SizedBox(width: AppSpacing.sm),
              trailing,
            ],
          ]),
        ),
      );

  final action = await showGlassMenu<VoidCallback>(
    context: context,
    position: menuBelow(context),
    constraints: const BoxConstraints(
        minWidth: AppMenu.minWidth, maxWidth: AppMenu.maxWidth),
    items: [
      PopupMenuItem(
        enabled: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.cardTitle),
            if (servers.length > 1 && open != null)
              Text(open.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.meta),
          ],
        ),
      ),
      const PopupMenuDivider(),
      if (servers.length > 1) ...[
        for (final server in servers)
          line(server.label, () {
            if (server != open) openServer(context, ref, server);
          },
              selected: server == open,
              trailing: server == open
                  ? const Icon(AppIcons.watched, size: AppSpacing.md)
                  : null),
        const PopupMenuDivider(),
      ],
      // Même avec un seul serveur : c'est là qu'on en relie un autre.
      line(
          'Gérer les serveurs',
          () => context.router
              .navigate(const SettingsRoute(children: [ServersRoute()]))),
      line(context.localized.switchUser, () => switchProfile(context, ref)),
    ],
  );
  if (context.mounted) action?.call();
}
