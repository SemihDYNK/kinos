import 'package:flutter/material.dart';

import 'package:chopper/chopper.dart';
import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/api_result.dart';
import 'package:kinos/models/credentials_model.dart';
import 'package:kinos/models/login_screen_model.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/plex/plex_connection.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/profile_tiles.dart';
import 'package:kinos/profiles/servers/server_linker.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/dashboard_provider.dart';
import 'package:kinos/providers/favourites_provider.dart';
import 'package:kinos/providers/image_provider.dart';
import 'package:kinos/providers/library_screen_provider.dart';
import 'package:kinos/providers/music_dashboard_provider.dart';
import 'package:kinos/providers/seerr_dashboard_provider.dart';
import 'package:kinos/providers/service_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/views_provider.dart';
import 'package:kinos/screens/login/lock_screen.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/services/local_network_permission.dart';
import 'package:kinos/util/kinos_config.dart';
import 'package:kinos/util/list_extensions.dart';
import 'package:kinos/util/localization_helper.dart';

final authProvider = StateNotifierProvider<AuthNotifier, LoginScreenModel>((ref) {
  return AuthNotifier(ref);
});

class AuthNotifier extends StateNotifier<LoginScreenModel> {
  AuthNotifier(this.ref) : super(LoginScreenModel());

  final Ref ref;

  late final JellyService api = ref.read(jellyApiProvider);

  BuildContext? get localContext => ref.read(localizationContextProvider);

  Future<void> initModel() async {
    ref.read(userProvider.notifier).clear();
    final currentAccounts = await ref.read(authProvider.notifier).getSavedAccounts();
    ref.read(lockScreenActiveProvider.notifier).update((state) => true);
    if (KinosConfig.baseUrl != null) {
      final url = KinosConfig.baseUrl;
      state = state.copyWith(
        hasBaseUrl: true,
      );
      if (url != null) {
        await setServer(url);
      }
    }
    state = state.copyWith(
      accounts: currentAccounts,
      screen: currentAccounts.isEmpty ? LoginScreenType.login : LoginScreenType.users,
    );
  }

  Future<void> _fetchServerInfo(String url) async {
    try {
      final newCredentials = CredentialsModel.createNewCredentials().copyWith(url: url);
      final newLoginModel = ServerLoginModel(tempCredentials: newCredentials);
      state = state.copyWith(
        serverLoginModel: newLoginModel,
        loading: true,
      );
      final publicUsers = (await getPublicUsers())?.body ?? [];
      final quickConnectStatus = (await api.quickConnectEnabled()).body ?? false;
      final branding = await api.getBranding();
      final serverResponse = await api.systemInfoPublicGet();
      final serverId = serverResponse.body?.id ?? "";
      state = state.copyWith(
        errorMessage: null,
        screen: quickConnectStatus ? LoginScreenType.code : LoginScreenType.login,
        serverLoginModel: newLoginModel.copyWith(
          tempCredentials: newCredentials.copyWith(
            serverName: serverResponse.body?.serverName ?? "",
            serverId: serverId,
          ),
          accounts: publicUsers,
          hasQuickConnect: quickConnectStatus,
          serverMessage: branding.body?.loginDisclaimer,
        ),
        loading: false,
      );

      final seerrUrl = _findSeerrUrlForServer(serverId);
      setTempSeerrUrl(seerrUrl);
    } catch (e) {
      state = state.copyWith(
        errorMessage: localContext?.localized.invalidUrl,
        loading: false,
      );
      KinosSnack.show(localContext?.localized.unableToConnectHost ?? "");
    }
  }

  Future<Response<List<AccountModel>>?> getPublicUsers() async {
    try {
      state = state.copyWith(loading: true);
      final credentials = state.serverLoginModel?.tempCredentials;
      if (credentials == null) return null;
      var response = await api.usersPublicGet(credentials);
      if (response.isSuccessful && response.body != null) {
        var models = response.body ?? [];
        return response.copyWith(body: models.toList());
      }
      state = state.copyWith(
        serverLoginModel: state.serverLoginModel?.copyWith(
          accounts: response.body ?? [],
        ),
      );
      return response.copyWith(body: []);
    } catch (e) {
      return null;
    } finally {
      state = state.copyWith(loading: false);
    }
  }

  Future<ApiResult<AccountModel>> authenticateUsingSecret(String secret) async {
    clearAllProviders();
    var response = await api.quickConnectAuthenticate(secret);
    return _createAccountModel(response).apiResult;
  }

  Future<Response<AccountModel>?> authenticateByName(String userName, String password) async {
    clearAllProviders();
    var response = await api.usersAuthenticateByNamePost(userName: userName, password: password);
    return _createAccountModel(response);
  }

  Future<Response<AccountModel>> _createAccountModel(Response<AuthenticationResult> response) async {
    CredentialsModel? credentials = state.serverLoginModel?.tempCredentials;
    if (credentials == null) return Response(response.base, null);
    if (response.isSuccessful && (response.body?.accessToken?.isNotEmpty ?? false)) {
      var serverResponse = await api.systemInfoPublicGet();
      credentials = credentials.copyWith(
        token: response.body?.accessToken ?? "",
        serverId: response.body?.serverId ?? "",
        serverName: serverResponse.body?.serverName ?? "",
      );
      var imageUrl = ref.read(imageUtilityProvider).getUserImageUrl(response.body?.user?.id ?? "");
      AccountModel newUser = AccountModel(
        name: response.body?.user?.name ?? "",
        id: response.body?.user?.id ?? "",
        avatar: imageUrl,
        credentials: credentials,
        lastUsed: DateTime.now(),
      );
      await _openAccount(newUser);

      return Response(response.base, newUser);
    }
    return Response(response.base, null);
  }

  Future<void> _openAccount(AccountModel newUser) async {
    final shared = ref.read(sharedUtilityProvider);
    // Kinos : un compte déjà enregistré garde ce que son serveur ignore (PIN,
    // Seerr, filtres, adresse locale). Ouvert tel que la connexion le décrit,
    // il les perdait. Les adresses d'un serveur Plex viennent de plex.tv.
    final saved = (await shared.getAccounts()).firstWhereOrNull((e) => e.sameIdentity(newUser));
    final credentials = newUser.credentials;
    final account = saved == null
        ? newUser
        : saved.copyWith(
            name: newUser.name,
            avatar: newUser.avatar,
            credentials: isPlexServer(credentials.serverId)
                ? credentials
                : credentials.copyWith(localUrl: credentials.localUrl ?? saved.credentials.localUrl),
          );
    await shared.addAccount(account);
    ref.read(userProvider.notifier).userState = account;
    final currentAccounts = await ref.read(authProvider.notifier).getSavedAccounts();

    state = state.copyWith(
      accounts: currentAccounts,
    );
  }

  /// Connecte la personne à son serveur Plex. Null si c'est fait. [deviceId]
  /// est l'appareil autorisé sur plex.tv.
  Future<LinkFailure?> openPlex(PlexAccount owner, PlexServer server, {required String deviceId}) async {
    final routes = await choosePlexAddress(server, identityOf: ref.read(plexIdentityProvider));
    Future<LinkFailure> refuse(LinkFailure failure) async {
      // L'accord donné pour rien ne reste pas sur plex.tv.
      try {
        await ref.read(plexAuthProvider)(deviceId).signOut(owner.token).timeout(const Duration(seconds: 5));
      } catch (_) {}
      return failure;
    }

    if (routes == null) return refuse(LinkFailure.unreachable);
    final account = plexAccountModel(owner: owner, server: server, routes: routes, deviceId: deviceId);
    clearAllProviders();
    try {
      await ref
          .read(sharedUtilityProvider)
          .secureCredentials
          .savePlexAccountToken(account.credentials.serverId, account.id, owner.token);
      await _openAccount(account);
    } catch (_) {
      ref.read(userProvider.notifier).clear();
      return refuse(LinkFailure.notSaved);
    }
    return null;
  }

  Future<void> switchUser() async => clearAllProviders();

  /// Après « Se déconnecter » : l'écran des profils, sans serveur choisi.
  void signedOut() {
    state = state.copyWith(serverLoginModel: null);
    clearAllProviders();
  }

  void clearAllProviders() {
    clearServerProviders();
    ref.read(userProvider.notifier).clear();
  }

  /// Ce que l'app garde du serveur ouvert, sans déconnecter la personne.
  void clearServerProviders() {
    ref.read(dashboardProvider.notifier).clear();
    ref.read(viewsProvider.notifier).clear();
    ref.read(favouritesProvider.notifier).clear();
    ref.read(libraryScreenProvider.notifier).clear();
    ref.read(seerrDashboardProvider.notifier).clear();
    ref.read(musicDashboardProvider.notifier).clear();
  }

  Future<void> setServer(String server) async {
    if (state.hasBaseUrl) {
      if (!await _hasLocalNetworkPermission(KinosConfig.baseUrl!)) return;
      await _fetchServerInfo(KinosConfig.baseUrl!);
      return;
    }
    final trimmed = server.trim();
    if (trimmed.isEmpty) return;
    if (!await _hasLocalNetworkPermission(trimmed)) return;
    final result = await probeAndNormalizeUrl(trimmed, probeJellyfinUrl);
    await _fetchServerInfo(result.url);
  }

  Future<bool> _hasLocalNetworkPermission(String url) async {
    return ensureLocalNetworkPermission(url, localContext);
  }

  Future<List<AccountModel>> getSavedAccounts() async {
    state = state.copyWith(accounts: await ref.read(sharedUtilityProvider).getAccounts());
    return state.accounts;
  }

  void reOrderUsers(int oldIndex, int newIndex) {
    // Les vignettes sont des profils : les comptes d'une personne se suivent.
    final tiles = profileTiles(state.accounts, ref.read(profilesProvider));
    tiles.reorderInPlace(oldIndex, newIndex);
    final accounts = [for (final tile in tiles) ...tile.accounts];
    state = state.copyWith(accounts: accounts);
    final order = [for (final account in accounts) account.credentials.serverId + account.id];
    ref.read(sharedUtilityProvider).updateAccounts((saved) => saved.sorted((a, b) =>
        order.indexOf(a.credentials.serverId + a.id).compareTo(order.indexOf(b.credentials.serverId + b.id))));
  }

  void addNewUser() {
    state = state.copyWith(
      screen: LoginScreenType.login,
    );
  }

  void goUserSelect() {
    state = state.copyWith(
      serverLoginModel: state.hasBaseUrl ? state.serverLoginModel : null,
      screen: LoginScreenType.users,
    );
  }

  String? _findSeerrUrlForServer(String? serverId) {
    if (KinosConfig.seerrBaseUrl?.isNotEmpty == true) {
      return KinosConfig.seerrBaseUrl;
    }
    if (serverId == null || serverId.isEmpty) return null;
    final matches = state.accounts.where(
      (account) =>
          account.credentials.serverId == serverId && (account.seerrCredentials?.serverUrl.isNotEmpty ?? false),
    );

    if (matches.isEmpty) return null;

    final sorted = matches.toList()..sort((a, b) => b.lastUsed.compareTo(a.lastUsed));

    return sorted.first.seerrCredentials?.serverUrl;
  }

  void setTempSeerrUrl(String? url) {
    state = state.copyWith(tempSeerrUrl: url?.trim().isEmpty == true ? null : url?.trim());
  }

  void setTempSeerrSessionCookie(String? cookie) {
    state = state.copyWith(tempSeerrSessionCookie: cookie?.trim().isEmpty == true ? null : cookie?.trim());
  }
}
