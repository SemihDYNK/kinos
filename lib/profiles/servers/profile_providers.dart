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

/// Le nom choisi pour chaque profil (identifiant du profil → nom), à part des
/// comptes : celui de Jellyfin ou de Plex ne change jamais, et une
/// déconnexion ne le fait pas oublier.
final profileNamesProvider =
    NotifierProvider<ProfileNames, Map<String, String>>(ProfileNames.new);

class ProfileNames extends Notifier<Map<String, String>> {
  static const storageKey = 'kinosProfileNames';

  @override
  Map<String, String> build() {
    try {
      final raw = ref.watch(sharedPreferencesProvider).getString(storageKey);
      if (raw == null) return const {};
      return {
        for (final MapEntry(:key, :value) in (jsonDecode(raw) as Map).entries)
          if (value is String && value.isNotEmpty) '$key': value
      };
    } on UnimplementedError {
      return const {};
    } catch (error) {
      _log.warning('Noms des profils illisibles : $error');
      return const {};
    }
  }

  /// Vide, le profil reprend le nom de son compte.
  Future<void> rename(String profileId, String name) async {
    final chosen = name.trim();
    final next = {...state}..remove(profileId);
    if (chosen.isNotEmpty) next[profileId] = chosen;
    final saved = await ref
        .read(sharedPreferencesProvider)
        .setString(storageKey, jsonEncode(next));
    if (!saved) throw StateError('Nom non enregistré');
    state = next;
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
  final single = KinosProfile.single(account);
  final owner = ref.read(profilesProvider.notifier).ownerOf(account);
  if (owner == null) return single;
  // Le nom et la photo sont ceux du compte d'origine ; il est là, on les lit
  // sur lui. Retiré puis reconnecté, il retrouve sa place dans le profil.
  return owner.copyWith(
      name: owner.id == single.id ? single.name : null,
      avatar: owner.id == single.id ? single.avatar : null,
      servers:
          owner.owns(account) ? null : [...single.servers, ...owner.servers]);
});

/// La personne telle qu'on la montre : son compte ouvert, avec le nom et la
/// photo de son profil, les mêmes sur tous ses serveurs.
final profileUserProvider = Provider<AccountModel?>((ref) {
  final account = ref.watch(userProvider);
  final profile = ref.watch(currentProfileProvider);
  return account == null || profile == null
      ? account
      : account.copyWith(
          name: ref.watch(profileNamesProvider)[profile.id] ?? profile.name,
          avatar: profile.avatar);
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
