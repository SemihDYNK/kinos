import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/opening_server_view.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

/// Le serveur ouvert, avec le nom que lui donne le profil.
final openServerProvider = Provider<ProfileServer?>((ref) {
  final user = ref.watch(userProvider);
  final profile = ref.watch(currentProfileProvider);
  return user == null
      ? null
      : profile?.servers.where((s) => s.matches(user)).firstOrNull;
});

/// Un menu à droite de l'élément de [context].
RelativeRect menuBeside(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final at =
      box.localToGlobal(box.size.topRight(Offset.zero), ancestor: overlay);
  return RelativeRect.fromLTRB(at.dx + AppSpacing.xs, at.dy,
      overlay.size.width - at.dx, overlay.size.height - at.dy);
}

/// Les serveurs du profil, celui qui est ouvert coché ; en choisir un autre
/// l'ouvre.
Future<void> showServerMenu(BuildContext context, WidgetRef ref) async {
  final servers = ref.read(currentProfileProvider)?.servers ?? const [];
  final open = ref.read(openServerProvider);
  final chosen = await showGlassMenu<ProfileServer>(
    context: context,
    position: menuBeside(context),
    constraints: const BoxConstraints(
        minWidth: AppMenu.minWidth, maxWidth: AppMenu.maxWidth),
    items: [
      for (final server in servers)
        PopupMenuItem(
          value: server,
          child: Semantics(
            selected: server == open,
            child: Row(children: [
              Expanded(
                  child: Text(server.label,
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: AppSpacing.sm),
              Icon(AppIcons.watched,
                  size: AppSpacing.md,
                  color: server == open
                      ? AppColors.textPrimary
                      : Colors.transparent),
            ]),
          ),
        ),
    ],
  );
  if (chosen == null || chosen == open || !context.mounted) return;
  await openServer(context, ref, chosen);
}
