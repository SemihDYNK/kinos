import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/settings/client_settings_model.dart';
import 'package:kinos/profiles/servers/opening_server_view.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_selector.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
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

/// Le menu de la photo, en bas de la barre latérale : les serveurs du profil
/// s'il en a plusieurs, le changement de profil, et la largeur de la barre.
Future<void> showProfileMenu(BuildContext context, WidgetRef ref) async {
  final servers = ref.read(currentProfileProvider)?.servers ?? const [];
  final open = ref.read(openServerProvider);
  final settings = ref.read(clientSettingsProvider);
  final shortcut =
      settings.currentShortcuts[GlobalHotKeys.toggleSideBar]?.label ?? '';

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
    position: menuBeside(context),
    constraints: const BoxConstraints(
        minWidth: AppMenu.minWidth, maxWidth: AppMenu.maxWidth),
    items: [
      if (servers.length > 1) ...[
        const PopupMenuItem(
          enabled: false,
          height: AppSpacing.xl,
          child: Text('Serveurs', style: AppTypography.meta),
        ),
        for (final server in servers)
          line(server.label, () {
            if (server != open) openServer(context, ref, server);
          },
              selected: server == open,
              trailing: server == open
                  ? const Icon(AppIcons.watched,
                      size: AppSpacing.md, color: AppColors.textPrimary)
                  : null),
        const PopupMenuDivider(),
        line(
            'Gérer les serveurs',
            () => context.router
                .navigate(const SettingsRoute(children: [ServersRoute()]))),
      ],
      line(context.localized.switchUser, () => switchProfile(context, ref)),
      const PopupMenuDivider(),
      line(settings.expandSideBar ? 'Replier la barre' : 'Déplier la barre',
          () => ref.read(clientSettingsProvider.notifier).toggleSideBar(),
          trailing: shortcut.isEmpty
              ? null
              : Text(shortcut, style: AppTypography.meta)),
    ],
  );
  if (context.mounted) action?.call();
}
