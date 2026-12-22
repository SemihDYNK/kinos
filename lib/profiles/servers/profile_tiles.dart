import 'package:kinos/models/account_model.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';

/// Une personne sur l'écran des profils : le compte qui s'ouvre, tous ses
/// comptes, et de quoi la montrer.
class ProfileTile {
  const ProfileTile(
      {required this.account, required this.shown, required this.accounts});

  /// Le dernier compte utilisé : celui qui s'ouvre.
  final AccountModel account;

  /// Le même, avec le nom et la photo du profil.
  final AccountModel shown;
  final List<AccountModel> accounts;
}

/// Une vignette par profil, dans l'ordre des comptes enregistrés.
List<ProfileTile> profileTiles(
    List<AccountModel> accounts, List<KinosProfile> profiles,
    [Map<String, String> names = const {}]) {
  final groups = <String, List<AccountModel>>{};
  final owners = <String, KinosProfile>{};
  for (final account in accounts) {
    final single = KinosProfile.single(account);
    // Le compte d'origine retrouve son profil même s'il en a été retiré.
    final profile = profiles
            .where((p) => p.id == single.id || p.owns(account))
            .firstOrNull ??
        single;
    owners[profile.id] = profile;
    (groups[profile.id] ??= []).add(account);
  }
  return [
    for (final MapEntry(key: id, value: linked) in groups.entries)
      () {
        final last =
            linked.reduce((a, b) => b.lastUsed.isAfter(a.lastUsed) ? b : a);
        final origin =
            linked.where((a) => KinosProfile.single(a).id == id).firstOrNull;
        return ProfileTile(
            account: last,
            shown: last.copyWith(
                name: names[id] ?? origin?.name ?? owners[id]!.name,
                avatar: origin?.avatar ?? owners[id]!.avatar),
            accounts: linked);
      }()
  ];
}
