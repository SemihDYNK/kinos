import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';

final _log = Logger('Profiles');

/// Les profils à plusieurs serveurs. Un compte seul n'y figure pas : son
/// profil se déduit de lui (cf. [KinosProfile.single]).
///
/// Dans SharedPreferences, à côté des comptes, et non dans la base : la
/// lecture doit être immédiate. Un profil connu trop tard enverrait les
/// données d'un instant au mauvais endroit.
final profilesProvider = NotifierProvider<ProfilesNotifier, List<KinosProfile>>(
    ProfilesNotifier.new);

class ProfilesNotifier extends Notifier<List<KinosProfile>> {
  static const storageKey = 'kinosProfiles';

  @override
  List<KinosProfile> build() {
    final String? raw;
    try {
      raw = ref.watch(sharedPreferencesProvider).getString(storageKey);
    } on UnimplementedError {
      // Aucune préférence branchée (tests d'un écran isolé).
      return const [];
    }
    if (raw == null) return const [];
    try {
      return [
        for (final json in jsonDecode(raw) as List)
          if (KinosProfile.fromJson(json) case final profile?) profile
      ];
    } catch (error) {
      _log.warning('Profils illisibles : $error');
      return const [];
    }
  }

  /// Le profil enregistré de [account]. Un compte d'origine retiré de son
  /// profil lui appartient toujours.
  KinosProfile? ownerOf(AccountModel account) {
    final id = KinosProfile.single(account).id;
    return state.where((p) => p.owns(account)).firstOrNull ??
        state.where((p) => p.id == id).firstOrNull;
  }

  Future<void> save(KinosProfile profile) => _write([
        for (final p in state)
          if (p.id != profile.id) p,
        profile,
      ]);

  Future<void> remove(String id) => _write([
        for (final p in state)
          if (p.id != id) p
      ]);

  Future<void> _write(List<KinosProfile> profiles) async {
    final saved = await ref.read(sharedPreferencesProvider).setString(
        storageKey, jsonEncode([for (final p in profiles) p.toJson()]));
    if (!saved) throw StateError('Profils non enregistrés');
    state = profiles;
  }
}

/// Le profil de la personne connectée, quel que soit le serveur ouvert.
final currentProfileProvider = Provider<KinosProfile?>((ref) {
  ref.watch(userProvider.select((u) => (
        u?.id,
        u?.credentials.serverId,
        u?.credentials.url,
        u?.credentials.serverName,
        u?.name,
        u?.avatar
      )));
  ref.watch(profilesProvider);
  final account = ref.read(userProvider);
  if (account == null || account.id.isEmpty) return null;
  return ref.read(profilesProvider.notifier).ownerOf(account) ??
      KinosProfile.single(account);
});

/// La clé du serveur ouvert dans les données du profil : vide pour celui
/// d'origine.
final activeServerKeyProvider = Provider<String>((ref) {
  final profile = ref.watch(currentProfileProvider);
  final server = ref.watch(userProvider.select((u) => u == null
      ? null
      : serverNameFor(
          serverId: u.credentials.serverId, url: u.credentials.url)));
  return profile == null || server == null ? '' : profile.serverKey(server);
});
