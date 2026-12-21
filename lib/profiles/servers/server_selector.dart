import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/theme/app_theme.dart';

/// Le serveur ouvert, avec le nom que lui donne le profil.
final openServerProvider = Provider<ProfileServer?>((ref) {
  final user = ref.watch(userProvider);
  final profile = ref.watch(currentProfileProvider);
  return user == null
      ? null
      : profile?.servers.where((s) => s.matches(user)).firstOrNull;
});

/// Un menu à droite de l'élément de [context], détaché de la capsule.
RelativeRect menuBeside(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final at =
      box.localToGlobal(box.size.topRight(Offset.zero), ancestor: overlay);
  return RelativeRect.fromLTRB(at.dx + AppSpacing.md, at.dy,
      overlay.size.width - at.dx, overlay.size.height - at.dy);
}
