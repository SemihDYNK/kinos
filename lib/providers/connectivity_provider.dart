import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_connection.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/services/local_network_permission.dart';

part 'connectivity_provider.g.dart';

enum ConnectionState {
  offline,
  mobile,
  wifi,
  ethernet,
  vpn;

  bool get homeInternet => switch (this) {
        ConnectionState.offline => false,
        ConnectionState.mobile => false,
        ConnectionState.wifi => true,
        ConnectionState.ethernet => true,
        ConnectionState.vpn => true,
      };
}

final offlineStateProvider = Provider<bool>((ref) {
  final isLoggedIn = ref.watch(userProvider.select((value) => value != null));
  return ref.watch(connectivityStatusProvider.select((value) => value == ConnectionState.offline)) && isLoggedIn;
});

final localConnectionAvailableProvider = StateProvider<bool>((ref) => false);

@Riverpod(keepAlive: true)
class ConnectivityStatus extends _$ConnectivityStatus {
  Timer? _debounceTimer;
  Timer? _retryTimer;
  static const _offlineRetry = Duration(seconds: 20);
  int _probeId = 0;

  /// La dernière fois que plex.tv a redonné les adresses du serveur : la
  /// sonde repasse toutes les 20 s hors ligne, pas lui.
  final Map<String, DateTime> _plexAsked = {};
  static const _plexAskAgain = Duration(minutes: 5);
  Completer<void>? _probeCompleter;

  @override
  ConnectionState build() {
    ref.listen(
      userProvider.select((value) => value?.credentials.localUrl),
      (previous, next) {
        if (previous != next) {
          checkConnectivity(immediate: true);
        }
      },
    );

    final subscription = Connectivity().onConnectivityChanged.listen((results) {
      _handleHardwareChange(results);
    });

    ref.onDispose(() {
      _debounceTimer?.cancel();
      _retryTimer?.cancel();
      subscription.cancel();
      _probeId++;
      _resolveProbe();
    });

    checkConnectivity(immediate: true);

    return ConnectionState.mobile;
  }

  Future<void> checkConnectivity({bool immediate = false}) async {
    final results = await Connectivity().checkConnectivity();
    _handleHardwareChange(results, immediate: immediate);
  }

  Future<void> waitForProbe() async => _probeCompleter?.future;

  void _handleHardwareChange(List<ConnectivityResult> results, {bool immediate = false}) {
    final hardwareState = _parseHardwareState(results);

    // Sur ordinateur, le système se déclare parfois sans réseau alors que le
    // serveur répond (Windows juge l'accès à Internet, pas au réseau
    // local) : c'est la sonde qui tranche.
    if (hardwareState == ConnectionState.offline && _isDesktop) {
      _queueProbe(ConnectionState.ethernet, immediate: immediate);
      return;
    }
    if (hardwareState == ConnectionState.offline) {
      _debounceTimer?.cancel();
      _probeId++;
      _resolveProbe();
      _updateState(ConnectionState.offline, isLocal: false);
      return;
    }

    _queueProbe(hardwareState, immediate: immediate);
  }

  void _queueProbe(ConnectionState candidateState, {bool immediate = false}) {
    _debounceTimer?.cancel();
    final id = ++_probeId;
    _probeCompleter ??= Completer<void>();

    if (immediate) {
      unawaited(_probeReachability(id, candidateState));
    } else {
      _debounceTimer = Timer(
        const Duration(milliseconds: 500),
        () => unawaited(_probeReachability(id, candidateState)),
      );
    }
  }

  Future<void> _probeReachability(int id, ConnectionState candidateState) async {
    try {
      final user = ref.read(userProvider);
      if (user == null) return;

      final plex = isPlexServer(user.credentials.serverId);
      final localUrl = user.credentials.localUrl;
      if (localUrl != null && localUrl.isNotEmpty) {
        final permission = await checkLocalNetworkPermission();
        if (permission == LocalNetworkPermissionStatus.granted) {
          final localConnection = await fetchSystemInfoDynamic(normalizeUrl(localUrl), plex: plex);

          if (_probeId != id) return;

          if (localConnection?.id == user.credentials.serverId) {
            _updateState(candidateState, isLocal: true);
            return;
          }
        }
      }

      if (_probeId != id) return;

      final remoteUrl = user.credentials.url;
      if (remoteUrl.isNotEmpty) {
        final checkServer = await fetchSystemInfoDynamic(normalizeUrl(remoteUrl), plex: plex);

        if (_probeId != id) return;

        if (checkServer != null && (!plex || checkServer.id == user.credentials.serverId)) {
          _updateState(candidateState, isLocal: false);
          return;
        }
      }

      final asked = _plexAsked[user.id];
      if (plex && (asked == null || DateTime.now().difference(asked) >= _plexAskAgain)) {
        try {
          final found = await ref.read(plexAddressRefreshProvider)(user);
          _plexAsked[user.id] = DateTime.now();
          if (_probeId != id) return;
          if (found != null) {
            _updateState(candidateState, isLocal: found.localUrl != null);
            return;
          }
        } catch (error) {
          // plex.tv ne répond pas non plus, ou refuse le jeton.
          log('Plex address not refreshed (${error.runtimeType})');
        }
      }

      if (_probeId == id) {
        _updateState(ConnectionState.offline, isLocal: false);
      }
    } finally {
      if (_probeId == id) {
        _resolveProbe();
      }
    }
  }

  void _updateState(ConnectionState newState, {required bool isLocal}) {
    ref.read(localConnectionAvailableProvider.notifier).state = isLocal;
    state = newState;
    // Hors ligne, plus aucune requête ne relance la sonde : sans ce rappel,
    // l'app restait hors ligne après le retour du serveur.
    _retryTimer?.cancel();
    if (newState == ConnectionState.offline) {
      _retryTimer = Timer(_offlineRetry, () => unawaited(checkConnectivity(immediate: true)));
    }
  }

  void _resolveProbe() {
    if (!(_probeCompleter?.isCompleted ?? true)) {
      _probeCompleter?.complete();
    }
    _probeCompleter = null;
  }

  static bool get _isDesktop =>
      !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  ConnectionState _parseHardwareState(List<ConnectivityResult> results) {
    if (results.contains(ConnectivityResult.vpn)) return ConnectionState.vpn;
    if (results.contains(ConnectivityResult.ethernet)) return ConnectionState.ethernet;
    if (results.contains(ConnectivityResult.wifi)) return ConnectionState.wifi;
    if (results.contains(ConnectivityResult.mobile)) return ConnectionState.mobile;
    return ConnectionState.offline;
  }
}

/// Le serveur derrière [baseUrl]. [plex] : c'est un Plex, qui se nomme ailleurs.
Future<PublicSystemInfo?> fetchSystemInfoDynamic(String baseUrl, {bool plex = false}) async {
  if (baseUrl.isEmpty) return null;
  if (plex) {
    final machineId = await plexIdentity(Uri.parse(baseUrl));
    return machineId == null ? null : PublicSystemInfo(id: plexServerId(machineId));
  }
  try {
    final uri = buildServerUriFromBase(baseUrl, pathSegments: const ['System', 'Info', 'Public']);
    if (uri == null) return null;

    // Assez long pour un serveur distant occupé à servir l'accueil.
    final response = await http.get(uri).timeout(const Duration(seconds: 6));

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return PublicSystemInfo.fromJson(jsonDecode(response.body));
    }
    return null;
  } catch (e) {
    log(e.toString());
    return null;
  }
}
