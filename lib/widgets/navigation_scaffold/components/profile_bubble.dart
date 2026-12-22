import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_selector.dart';
import 'package:kinos/profiles/servers/server_switcher.dart';
import 'package:kinos/screens/shared/user_icon.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/navigation_scaffold/components/profile_menu.dart';
import 'package:kinos/widgets/navigation_scaffold/components/side_navigation_bar.dart';
import 'package:kinos/widgets/shared/scroll_glass.dart';

/// Le profil, en haut à droite, dans sa bulle de verre : la hauteur de la
/// capsule du haut, et la photo presque au bord. Son menu réunit les
/// serveurs et le changement de profil.
class ProfileBubble extends ConsumerWidget {
  const ProfileBubble({this.glass = true, super.key});

  /// La page a défilé : la bulle se pose sur du verre, comme la barre du haut.
  final bool glass;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(profileUserProvider);
    final several = ref.watch(currentProfileProvider
        .select((profile) => (profile?.servers.length ?? 1) > 1));
    final server =
        ref.watch(serverSwitcherProvider) ?? ref.watch(openServerProvider);
    const size = AppTopNavigation.capsuleHeight;
    const round = BorderRadius.all(Radius.circular(size / 2));
    return RailHint(
      message: [
        user?.name ?? '',
        if (several && server != null) server.label,
      ].join(' · '),
      child: SizedBox.square(
        dimension: size,
        child: ScrollGlass(
          visible: glass,
          borderRadius: round,
          child: Builder(
            builder: (context) => FocusRing(
              borderRadius: round,
              onActivate: () => showProfileMenu(context, ref),
              child: UserIcon(user: user, cornerRadius: size / 2),
            ),
          ),
        ),
      ),
    );
  }
}
