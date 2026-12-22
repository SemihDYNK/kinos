import 'dart:convert';

import 'package:kinos/models/account_model.dart';

/// Le serveur tel que Kinos le nomme dans ses clés : son identifiant
/// Jellyfin, ou à défaut son adresse, sans identifiants, requête ni
/// fragment.
String serverNameFor({required String serverId, required String url}) =>
    serverId.isNotEmpty
        ? serverId
        : Uri.tryParse(url)
                ?.replace(userInfo: '', query: '', fragment: '')
                .toString() ??
            '';

/// L'identifiant d'un profil : le serveur et l'utilisateur de son premier
/// compte. C'est la fin des portées déjà enregistrées (`letterboxd:v1:…`,
/// `kinos:v1:…`, `anilist:v1:…`) : ne jamais en changer l'écriture.
String profileIdFor(
        {required String serverId,
        required String url,
        required String userId}) =>
    jsonEncode([serverNameFor(serverId: serverId, url: url), userId]);

/// L'identité d'un titre qui n'a pas d'identifiant externe. Un identifiant
/// Jellyfin ne vaut que sur son serveur ; celui d'origine ([serverKey] vide)
/// garde l'écriture d'avant les profils à plusieurs serveurs.
String localIdentity(String serverKey, String itemId) =>
    serverKey.isEmpty ? 'jellyfin:$itemId' : 'jellyfin:$serverKey:$itemId';

/// Un compte Jellyfin d'un profil. Les jetons n'y sont jamais : ils restent
/// dans le coffre, avec le compte.
class ProfileServer {
  const ProfileServer(
      {required this.serverId, required this.userId, required this.label});

  factory ProfileServer.of(AccountModel account) => ProfileServer(
      serverId: serverNameFor(
          serverId: account.credentials.serverId, url: account.credentials.url),
      userId: account.id,
      label: account.credentials.serverName);

  /// Cf. [serverNameFor].
  final String serverId;
  final String userId;

  /// Le nom affiché, que l'utilisateur peut changer.
  final String label;

  bool matches(AccountModel account) {
    final other = ProfileServer.of(account);
    return other.serverId == serverId && other.userId == userId;
  }

  /// Le même compte, quel que soit le nom affiché.
  bool same(ProfileServer other) =>
      other.serverId == serverId && other.userId == userId;

  Map<String, Object?> toJson() => {'s': serverId, 'u': userId, 'n': label};

  static ProfileServer? fromJson(Object? json) => switch (json) {
        {'s': final String server, 'u': final String user} => ProfileServer(
            serverId: server,
            userId: user,
            label: json['n'] is String ? json['n'] as String : ''),
        _ => null,
      };

  @override
  bool operator ==(Object other) =>
      other is ProfileServer &&
      other.serverId == serverId &&
      other.userId == userId &&
      other.label == label;

  @override
  int get hashCode => Object.hash(serverId, userId, label);
}

/// Une personne dans Kinos : son journal, ses notes, Letterboxd, AniList et
/// TMDB, et les serveurs Jellyfin où elle a un compte.
class KinosProfile {
  const KinosProfile(
      {required this.id,
      required this.name,
      required this.avatar,
      required this.servers});

  /// Le profil d'un compte qui n'en a pas d'enregistré.
  factory KinosProfile.single(AccountModel account) => KinosProfile(
      id: profileIdFor(
          serverId: account.credentials.serverId,
          url: account.credentials.url,
          userId: account.id),
      name: account.name,
      avatar: account.avatar,
      servers: [ProfileServer.of(account)]);

  /// Cf. [profileIdFor]. Reste le même si le premier serveur est retiré.
  final String id;
  final String name;
  final String avatar;
  final List<ProfileServer> servers;

  /// La clé d'un serveur dans les données du profil : vide pour celui
  /// d'origine, dont les données existantes ne portent aucune marque.
  String serverKey(String serverId) => serverId == _origin ? '' : serverId;

  /// L'inverse de [serverKey].
  String serverId(String serverKey) => serverKey.isEmpty ? _origin : serverKey;

  String get _origin => (jsonDecode(id) as List).first as String;

  /// Le premier serveur est toujours relié.
  bool get hasOrigin => servers.any((s) =>
      profileIdFor(serverId: s.serverId, url: '', userId: s.userId) == id);

  bool owns(AccountModel account) => servers.any((s) => s.matches(account));

  KinosProfile copyWith(
          {String? name, String? avatar, List<ProfileServer>? servers}) =>
      KinosProfile(
          id: id,
          name: name ?? this.name,
          avatar: avatar ?? this.avatar,
          servers: servers ?? this.servers);

  Map<String, Object?> toJson() => {
        'id': id,
        'n': name,
        'a': avatar,
        's': [for (final s in servers) s.toJson()],
      };

  static KinosProfile? fromJson(Object? json) {
    if (json is! Map || json['id'] is! String || json['s'] is! List) {
      return null;
    }
    final id = json['id'] as String;
    try {
      if (jsonDecode(id) case [String _, String _]) {
        return KinosProfile(
            id: id,
            name: json['n'] is String ? json['n'] as String : '',
            avatar: json['a'] is String ? json['a'] as String : '',
            servers: [
              for (final s in json['s'] as List)
                if (ProfileServer.fromJson(s) case final server?) server
            ]);
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}
