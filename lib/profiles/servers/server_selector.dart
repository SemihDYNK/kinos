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

/// Un menu sous l'élément de [context], aligné sur son bord droit.
RelativeRect menuBelow(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final corner =
      box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay);
  return RelativeRect.fromLTRB(
      corner.dx, corner.dy + AppSpacing.sm, overlay.size.width - corner.dx, 0);
}
