import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/credentials_model.dart';
import 'package:kinos/onboarding/onboarding_store.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/plex/plex_connection.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_switcher.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/auth_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/seerr_api_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/stats/other_servers_backfill.dart';

final _log = Logger('Profiles');

/// Pourquoi un serveur n'a pas pu être ajouté.
enum LinkFailure {
  unreachable('Ce serveur ne répond pas.'),
  badCredentials('Nom ou mot de passe refusé par le serveur.'),
  alreadyLinked('Ce serveur est déjà dans votre profil.'),
  ownProfile('Ce compte a déjà son propre profil sur cet appareil.'),
  notSaved("Kinos n'a pas pu enregistrer ce serveur. Vérifiez que le "
      'trousseau du système est déverrouillé.');

  const LinkFailure(this.message);
  final String message;
}

/// L'adresse complète d'un serveur, trouvée à partir de ce qui est tapé.
final serverAddressProvider = Provider<Future<String> Function(String)>((ref) =>
    (typed) async =>
        (await probeAndNormalizeUrl(typed.trim(), probeJellyfinUrl)).url);

/// Un serveur trouvé, ou pourquoi il ne peut pas être ajouté.
typedef FoundServer = ({
  String address,
  String serverId,
  String serverName,
  LinkFailure? failure
});

final serverLinkerProvider = Provider(ServerLinker.new);

/// Ajoute des serveurs au profil de la personne connectée, et les retire.
class ServerLinker {
  ServerLinker(this.ref);
  final Ref ref;

  static const _limit = Duration(seconds: 15);

  SharedUtility get _accounts => ref.read(sharedUtilityProvider);

  /// Le serveur derrière l'adresse [url], avant de demander un mot de passe.
  Future<FoundServer> find(String url) async {
    FoundServer failed(LinkFailure failure) =>
        (address: url, serverId: '', serverName: '', failure: failure);
    try {
      final address = await ref.read(serverAddressProvider)(url);
      // Un client à lui, sans jeton : `jellyApiProvider` enverrait au nouveau
      // serveur celui du serveur ouvert.
      final response = await ref
          .read(accountApiProvider)(AccountModel(
              name: '',
              id: '',
              avatar: '',
              lastUsed: DateTime.now(),
              credentials: CredentialsModel.createNewCredentials()
                  .copyWith(url: address)))
          .systemInfoPublicGet()
          .timeout(_limit);
      final info = response.body;
      final id = info?.id ?? '';
      if (!response.isSuccessful || id.isEmpty) {
        return failed(LinkFailure.unreachable);
      }
      final known = ref.read(currentProfileProvider)?.servers ?? const [];
      if (known.any((s) => s.serverId == id)) {
        return failed(LinkFailure.alreadyLinked);
      }
      return (
        address: address,
        serverId: id,
        serverName: info?.serverName ?? '',
        failure: null
      );
    } catch (error) {
      _log.info('Serveur à ajouter injoignable (${error.runtimeType})');
      return failed(LinkFailure.unreachable);
    }
  }

  /// Relie le compte [userName] du serveur [url] au profil ouvert. Null si
  /// c'est fait. Le serveur ouvert ne change pas.
  Future<LinkFailure?> link(
      {required String url,
      required String userName,
      required String password}) async {
    final active = ref.read(userProvider);
    final profile = ref.read(currentProfileProvider);
    if (active == null || profile == null) return LinkFailure.notSaved;

    final found = await find(url);
    if (found.failure case final failure?) return failure;
    final (:address, :serverId, :serverName, failure: _) = found;
    var credentials =
        CredentialsModel.createNewCredentials().copyWith(url: address);
    JellyfinOpenApi client(CredentialsModel credentials) =>
        ref.read(accountApiProvider)(
            active.copyWith(credentials: credentials, seerrCredentials: null));

    final AuthenticationResult session;
    try {
      final response = await client(credentials)
          .usersAuthenticateByNamePost(
              body: AuthenticateUserByName(username: userName, pw: password))
          .timeout(_limit);
      final body = response.body;
      if (!response.isSuccessful ||
          (body?.accessToken ?? '').isEmpty ||
          (body?.user?.id ?? '').isEmpty) {
        return response.statusCode >= 500
            ? LinkFailure.unreachable
            : LinkFailure.badCredentials;
      }
      session = body!;
    } catch (error) {
      _log.info('Connexion au serveur à ajouter (${error.runtimeType})');
      return LinkFailure.unreachable;
    }

    credentials = credentials.copyWith(
        token: session.accessToken!,
        serverId: serverId,
        serverName: serverName);
    final userId = session.user!.id!;
    final account = AccountModel(
        name: session.user!.name ?? userName,
        id: userId,
        avatar: buildServerUriFromBase(address,
                    pathSegments: ['Users', userId, 'Images', 'Primary'])
                ?.toString() ??
            '',
        credentials: credentials,
        // Le même verrouillage que le reste du profil, et jamais plus récent
        // que le compte ouvert : c'est lui qui revient au démarrage.
        authMethod: active.authMethod,
        localPin: active.localPin,
        askForAuthOnLaunch: active.askForAuthOnLaunch,
        lastUsed: active.lastUsed.subtract(const Duration(days: 1)));
    return _linkAccount(account, profile, close: () async {
      await client(credentials).sessionsLogoutPost();
    });
  }

  /// Relie le compte Plex [owner] sur [server] au profil ouvert, comme
  /// [link]. [deviceId] est l'appareil autorisé sur plex.tv.
  Future<LinkFailure?> linkPlex(PlexAccount owner, PlexServer server,
      {required String deviceId}) async {
    final active = ref.read(userProvider);
    final profile = ref.read(currentProfileProvider);
    if (active == null || profile == null) return LinkFailure.notSaved;
    Future<void> close() =>
        ref.read(plexAuthProvider)(deviceId).signOut(owner.token);
    if (profile.servers
        .any((s) => s.serverId == plexServerId(server.machineId))) {
      return _refuse(LinkFailure.alreadyLinked, close);
    }
    final routes = await choosePlexAddress(server,
        identityOf: ref.read(plexIdentityProvider));
    if (routes == null) return _refuse(LinkFailure.unreachable, close);
    return _linkAccount(
        plexAccountModel(
                owner: owner,
                server: server,
                routes: routes,
                deviceId: deviceId)
            .copyWith(
                authMethod: active.authMethod,
                localPin: active.localPin,
                askForAuthOnLaunch: active.askForAuthOnLaunch,
                lastUsed: active.lastUsed.subtract(const Duration(days: 1))),
        profile,
        plexToken: owner.token,
        close: close);
  }

  /// La session ouverte pour rien ne reste pas sur le serveur.
  Future<LinkFailure> _refuse(
      LinkFailure failure, Future<void> Function() close) async {
    try {
      await close().timeout(_limit);
    } catch (_) {}
    return failure;
  }

  /// Enregistre [account] et l'ajoute à [profile]. [close] ferme sa session
  /// s'il est refusé.
  Future<LinkFailure?> _linkAccount(AccountModel account, KinosProfile profile,
      {required Future<void> Function() close, String? plexToken}) async {
    final AccountModel(id: userId, credentials: CredentialsModel(:serverId)) =
        account;
    Future<LinkFailure> refuse(LinkFailure failure) => _refuse(failure, close);

    final owner = ref.read(profilesProvider.notifier).ownerOf(account);
    final known = (await _accounts.getAccounts()).any(account.sameIdentity);
    if ((owner != null && owner.id != profile.id) ||
        (known && owner?.id != profile.id)) {
      return refuse(LinkFailure.ownProfile);
    }

    // Le profil a pu changer pendant la connexion (nom, autre ajout).
    final current = ref.read(currentProfileProvider);
    if (current?.id != profile.id) return refuse(LinkFailure.notSaved);
    if (current!.servers.any((s) => s.serverId == serverId)) {
      return refuse(LinkFailure.alreadyLinked);
    }
    try {
      if (plexToken != null) {
        await _accounts.secureCredentials
            .savePlexAccountToken(serverId, userId, plexToken);
      }
      await _accounts.updateAccounts((saved) => [
            for (final other in saved)
              if (!other.sameIdentity(account)) other,
            account,
          ]);
      await ref.read(profilesProvider.notifier).save(current
          .copyWith(servers: [...current.servers, ProfileServer.of(account)]));
    } catch (error) {
      _log.warning('Serveur non enregistré (${error.runtimeType})');
      await _accounts
          .removeAccount(account)
          .then<void>((_) {}, onError: (_) {});
      return LinkFailure.notSaved;
    }
    // La même personne : le tutoriel ne se rejoue pas chez elle.
    await OnboardingStore(ref.read(sharedPreferencesProvider))
        .markSeen(serverId, userId);
    // Ses séances rejoignent le journal sans attendre.
    unawaited(ref.read(otherServersBackfillProvider).run().catchError((_) {}));
    return null;
  }

  /// Le nom d'un serveur dans Kinos ; vide, il reprend le sien.
  Future<void> rename(ProfileServer server, String label) async {
    final profile = ref.read(currentProfileProvider);
    if (profile == null || !profile.servers.any(server.same)) return;
    var name = label.trim();
    if (name.isEmpty) {
      final account =
          (await _accounts.getAccounts()).where(server.matches).firstOrNull;
      name = account?.credentials.serverName ?? server.label;
    }
    await ref.read(profilesProvider.notifier).save(profile.copyWith(servers: [
          for (final s in profile.servers)
            s.same(server)
                ? ProfileServer(
                    serverId: s.serverId, userId: s.userId, label: name)
                : s
        ]));
  }

  /// Oublie [server] et son compte. Les séances restent au journal. Faux si
  /// c'est le dernier (c'est « Se déconnecter ») ou si aucun autre ne s'ouvre.
  Future<bool> unlink(ProfileServer server) async {
    final profile = ref.read(currentProfileProvider);
    if (profile == null ||
        profile.servers.length < 2 ||
        !profile.servers.any(server.same)) {
      return false;
    }
    final accounts = await _accounts.getAccounts();
    final active = ref.read(userProvider);
    if (active != null && server.matches(active)) {
      final others = [
        for (final account in accounts)
          if (!server.matches(account) && profile.owns(account)) account
      ]..sort((a, b) => b.lastUsed.compareTo(a.lastUsed));
      var opened = false;
      for (final other in others) {
        opened = await ref
            .read(serverSwitcherProvider.notifier)
            .switchTo(ProfileServer.of(other));
        if (opened) break;
      }
      if (!opened) return false;
    }
    final current = ref.read(currentProfileProvider);
    if (current == null || current.id != profile.id) return false;
    await ref.read(profilesProvider.notifier).save(current.copyWith(servers: [
          for (final s in current.servers)
            if (!s.same(server)) s
        ]));
    final account = accounts.where(server.matches).firstOrNull;
    if (account != null) {
      await _accounts.removeAccount(account);
      await _clearData(account);
    }
    return true;
  }

  /// Le verrouillage est celui du profil : [locked] le donne à ses autres
  /// comptes.
  Future<void> setLock(AccountModel locked) async {
    ref.read(userProvider.notifier).updateUser(locked);
    final profile = ref.read(currentProfileProvider);
    if (profile == null || profile.servers.length < 2) return;
    await _accounts.updateAccounts((saved) => [
          for (final account in saved)
            profile.owns(account)
                ? account.copyWith(
                    authMethod: locked.authMethod,
                    localPin: locked.localPin,
                    askForAuthOnLaunch: locked.askForAuthOnLaunch)
                : account
        ]);
  }

  /// Déconnecte la personne de tous ses serveurs. Ses données locales
  /// restent, comme pour un compte seul.
  Future<void> signOutProfile() async {
    final account = ref.read(userProvider);
    if (account == null) return;
    await leaveServer(ref);
    try {
      await ref.read(seerrApiProvider).logout().timeout(_limit);
    } catch (_) {
      // Sans Seerr, ou injoignable : rien à fermer.
    }
    await forget(account);
    ref.read(authProvider.notifier).signedOut();
  }

  /// Retire de l'appareil tous les comptes de la personne à qui est
  /// [account].
  Future<void> forget(AccountModel account) async {
    final profiles = ref.read(profilesProvider.notifier);
    final profile = profiles.ownerOf(account);
    final linked = profile == null
        ? [account]
        : [
            for (final other in await _accounts.getAccounts())
              if (profile.owns(other) || other.sameIdentity(account)) other
          ];
    for (final other in linked) {
      await _accounts.removeAccount(other);
    }
    // Le serveur d'origine n'est plus là pour redonner son identifiant au
    // profil : on le garde, pour retrouver le journal à la reconnexion.
    if (profile != null && profile.hasOrigin) await profiles.remove(profile.id);
  }

  Future<void> _clearData(AccountModel account) async {
    try {
      final db = ref.read(appDatabaseProvider);
      await (db.delete(db.playbackQueue)
            ..where((t) => t.userId.equals(account.id)))
          .go();
      await (db.delete(db.recommendationCacheEntries)
            ..where((t) => t.userId.equals(account.id)))
          .go();
      await (db.delete(db.discoveryCacheEntries)
            ..where((t) => t.scope.contains(account.id)))
          .go();
    } catch (error) {
      _log.warning('Caches du serveur retiré (${error.runtimeType})');
    }
  }
}
