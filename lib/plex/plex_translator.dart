import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/plex/plex_access.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/plex/plex_browse.dart';
import 'package:kinos/plex/plex_call.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_editing.dart';
import 'package:kinos/plex/plex_images.dart';
import 'package:kinos/plex/plex_items.dart';
import 'package:kinos/plex/plex_playback.dart';
import 'package:kinos/plex/plex_query.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';

final _log = Logger('Plex');

/// Ce qui entoure chaque demande (serveur changé, sonde du réseau).
typedef PlexAround = Future<http.StreamedResponse> Function(
    Future<http.StreamedResponse> Function() send);

/// Répond aux requêtes de Jellyfin avec un serveur Plex : `JellyfinOpenApi`
/// l'utilise à la place du réseau.
///
/// Une demande ou un paramètre inconnu lève [PlexUnsupported]. Jamais une
/// réponse vide : elle passerait pour une bibliothèque vide.
class PlexTranslator extends http.BaseClient {
  PlexTranslator(
      {required this.plex,
      required this.account,
      required this.preferences,
      this.around,
      this.onFileAccess});

  final PlexClient plex;
  final AccountModel account;
  final SharedPreferences preferences;
  final PlexAround? around;
  final void Function(bool allowed)? onFileAccess;

  late final _library =
      PlexLibrary(plex, plexMachineId(account.credentials.serverId));

  late final _editing = PlexEditing(_library);
  late final _reports = PlexReports(_library);

  late final List<PlexRoute> _routes = [
    PlexRoute('GET', 'system/info/public', _serverInfo),
    PlexRoute('GET', 'users/me', _me),
    PlexRoute('GET', 'quickconnect/enabled', (_) async => false),
    PlexRoute(
        'GET', 'system/configuration', (_) async => const <String, Object?>{}),
    PlexRoute('POST', 'users/configuration', _saveConfiguration,
        known: {'userid'}),
    PlexRoute('GET', 'displaypreferences/*', _display,
        known: {'userid', 'client'}),
    PlexRoute('POST', 'displaypreferences/*', _saveDisplay,
        known: {'userid', 'client'}),
    // Le jeton est retiré par `PlexAuth.signOut`.
    PlexRoute('POST', 'sessions/logout', (_) async => null),
    PlexRoute('GET', 'userviews', _views,
        known: {'userid', 'includehidden', 'includeexternalcontent'}),
    PlexRoute('GET', 'users/*/items', _library.items,
        known: plexItemsParameters),
    ...PlexBrowse(_library).routes,
    ..._editing.routes,
    ..._reports.routes,
    ...PlexPlayback(_library, _reports, onFileAccess: onFileAccess).routes,
    // En dernier : `items/filters2` lui ressemble.
    PlexRoute('GET', 'items/*', (call) => _library.item(call.ids.first),
        known: {'userid'}),
  ];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    Future<http.StreamedResponse> answer() async => _answer(request);
    return around?.call(answer) ?? answer();
  }

  Future<http.StreamedResponse> _answer(http.BaseRequest request) async {
    final segments = [
      for (final segment in request.url.pathSegments)
        if (segment.isNotEmpty) segment
    ];
    final name = '${request.method} /${segments.join('/')}';
    final parameters = {
      for (final MapEntry(:key, :value)
          in request.url.queryParametersAll.entries)
        if (value.any((v) => v.isNotEmpty))
          key.toLowerCase(): [
            for (final v in value)
              if (v.isNotEmpty) v
          ]
    };
    for (final route in _routes) {
      final ids = route.match(request.method, segments);
      if (ids == null) continue;
      final unknown = parameters.keys.toSet().difference(route.known);
      if (unknown.isNotEmpty) throw _unsupported('$name ($unknown)');
      final text = request is http.Request ? request.body : '';
      // Jellyfin reçoit une image en base64, pas en JSON.
      final image =
          request.headers['content-type']?.startsWith('image/') ?? false;
      try {
        final result = await route.answer(PlexCall(
            request.method,
            ids,
            parameters,
            text.isEmpty
                ? null
                : image
                    ? text
                    : jsonDecode(text)));
        return _response(request, result == null ? 204 : 200, result);
      } on PlexUnsupported catch (error) {
        throw _unsupported('$name (${error.request})');
      } on PlexUnauthorized {
        return _response(request, 401, null);
      } on PlexFailure catch (error) {
        // Comme un refus de Jellyfin : c'est à l'appelant de le voir.
        _log.info('$error');
        return _response(request, error.statusCode, null);
      }
    }
    throw _unsupported(name);
  }

  PlexUnsupported _unsupported(String request) {
    final error = PlexUnsupported(request);
    _log.warning('$error');
    return error;
  }

  static http.StreamedResponse _response(
      http.BaseRequest request, int status, Object? body) {
    final bytes = body == null ? const <int>[] : utf8.encode(jsonEncode(body));
    return http.StreamedResponse(Stream.value(bytes), status,
        contentLength: bytes.length,
        request: request,
        headers: const {'content-type': 'application/json; charset=utf-8'});
  }

  Future<Object?> _serverInfo(PlexCall call) async {
    final identity = await plex.get('/identity');
    return PublicSystemInfo(
        id: plexServerId('${identity['machineIdentifier']}'),
        serverName: account.credentials.serverName,
        version: '${identity['version']}');
  }

  Future<Object?> _views(PlexCall call) async {
    final views = [
      for (final library in await _library.libraries(refresh: true))
        plexView(library, machineId: _library.machineId)
    ];
    return BaseItemDtoQueryResult(
        items: views, totalRecordCount: views.length, startIndex: 0);
  }

  /// La personne. Jamais administratrice, même propriétaire du serveur : ces
  /// écrans sont ceux de Jellyfin.
  Future<Object?> _me(PlexCall call) async {
    final saved = _saved['configuration'];
    final rights = await _editing.rights();
    return {
      'Name': account.name,
      'Id': account.id,
      'ServerId': account.credentials.serverId,
      'HasPassword': false,
      'HasConfiguredPassword': false,
      'Policy': {
        'IsAdministrator': false,
        'EnableContentDownloading': false,
        'EnableContentDeletion': rights.deletes,
        // Le propriétaire modifie les fiches et les collections.
        'EnableCollectionManagement': rights.edits,
        'EnableMediaPlayback': true,
        'EnableRemoteAccess': true,
        'EnableAllFolders': true,
        'AuthenticationProviderId': '',
        'PasswordResetProviderId': '',
      },
      'Configuration': saved ?? const {'SubtitleMode': 'Default'},
    };
  }

  // Langues et réglages de lecture : Jellyfin les garde sur le serveur, Plex
  // non. Rien de secret.
  String get _preferencesKey => 'plexPreferences:${account.id}';

  PlexJson get _saved {
    try {
      final saved = jsonDecode(preferences.getString(_preferencesKey) ?? '{}');
      return saved is PlexJson ? saved : {};
    } on FormatException {
      return {};
    }
  }

  Future<void> _save(String name, Object? value) => preferences.setString(
      _preferencesKey, jsonEncode({..._saved, name: value}));

  Future<Object?> _saveConfiguration(PlexCall call) async {
    await _save('configuration', call.body);
    return null;
  }

  Future<Object?> _display(PlexCall call) async =>
      _saved['display:${call.ids.first.toLowerCase()}'] ??
      {'Id': call.ids.first, 'CustomPrefs': const <String, Object?>{}};

  Future<Object?> _saveDisplay(PlexCall call) async {
    final body = call.body;
    if (body is! PlexJson) return null;
    await _save('display:${call.ids.first.toLowerCase()}', {
      ...body,
      // Jellyfin rend toutes ces valeurs en texte.
      'CustomPrefs': {
        if (body['CustomPrefs'] case final Map prefs)
          for (final MapEntry(:key, :value) in prefs.entries)
            if (value != null) '$key': '$value'
      },
    });
    return null;
  }
}

/// Le client de Kinos, branché sur [translator].
JellyfinOpenApi createPlexApi(PlexTranslator translator) =>
    JellyfinOpenApi.create(
        httpClient: translator, baseUrl: Uri.parse('https://plex.invalid'));

/// Un `ref` qui survit au changement de serveur : une requête en cours doit
/// encore pouvoir lire quel serveur est ouvert.
final _lastingRefProvider = Provider<Ref>((ref) => ref);

/// Le traducteur du serveur ouvert, ou null si ce n'est pas un Plex.
final openPlexApiProvider = Provider<JellyfinOpenApi?>((ref) {
  final session = ref.watch(serverSessionProvider);
  if (session == null || !isPlexServer(session.serverId)) return null;
  ref.watch(userProvider
      .select((user) => (user?.name, user?.credentials.serverName)));
  return _openPlexApi(ref.read(_lastingRefProvider), session);
});

JellyfinOpenApi _openPlexApi(Ref ref, ServerSession session) {
  final account = ref.read(userProvider)!;
  PlexImageAccess.rememberAccount(account);

  void recheck() => unawaited(ref
      .read(connectivityStatusProvider.notifier)
      .checkConnectivity(immediate: true));

  // Relu à chaque fois : le jeton du compte peut être renouvelé.
  AccountModel current() {
    final user = ref.read(userProvider);
    return user != null && user.sameIdentity(account) ? user : account;
  }

  final access = ref.read(plexAccessCheckProvider);
  final plex = PlexClient(
      server: () => (
            url: ref.read(serverUrlProvider) ?? account.credentials.url,
            token: ref.read(userProvider)?.credentials.token ??
                account.credentials.token
          ),
      deviceId: account.credentials.deviceId,
      device: ref.read(plexDeviceProvider),
      gate: ref.read(plexGateProvider(session.serverId)),
      check: () {
        final now = ref.read(serverSessionProvider);
        if (now != null && now != session) throw const ServerChangedException();
      },
      onStalled: recheck,
      onAccess: (accepted) => access.answered(current(), accepted));
  return createPlexApi(PlexTranslator(
      plex: plex,
      account: account,
      preferences: ref.read(sharedPreferencesProvider),
      onFileAccess: (allowed) => access.file(account, allowed),
      around: (send) async {
        // Les mêmes gardes que `JellyRequest`.
        final guard = ServerGuard(ref)..check();
        await ref.read(connectivityStatusProvider.notifier).waitForProbe();
        guard.check();
        final response = await send();
        guard.check();
        if (ref.read(connectivityStatusProvider) == ConnectionState.offline) {
          recheck();
        }
        return response;
      }));
}

/// Le client d'un compte Plex, ouvert ou non, avec son jeton à lui.
JellyfinOpenApi plexApiForAccount(Ref ref, AccountModel account) {
  PlexImageAccess.rememberAccount(account);
  return createPlexApi(PlexTranslator(
      plex: PlexClient(
          server: () =>
              (url: account.credentials.url, token: account.credentials.token),
          deviceId: account.credentials.deviceId,
          device: ref.read(plexDeviceProvider),
          gate: ref.read(plexGateProvider(account.credentials.serverId)),
          onAccess: (accepted) =>
              ref.read(plexAccessCheckProvider).answered(account, accepted)),
      account: account,
      preferences: ref.read(sharedPreferencesProvider)));
}
