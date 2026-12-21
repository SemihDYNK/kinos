import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import 'package:kinos/models/account_model.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/auth_provider.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/playback_report_queue_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/recommendations/library_index/library_index_provider.dart';
import 'package:kinos/recommendations/providers/recommendation_providers.dart';
import 'package:kinos/stats/viewing_recorder.dart';

final _log = Logger('Profiles');

/// Le temps laissé au serveur qu'on quitte pour recevoir la position et
/// noter la séance. Au-delà, le rapport attend dans `playback_queue`.
const leaveServerLimit = Duration(seconds: 5);

/// Le temps pour l'accueil de s'effacer.
const serverSwitchPause = Duration(milliseconds: 160);

/// L'arrêt du lecteur, avec son dernier rapport ; remplacé dans les tests.
final playerStopProvider = Provider<Future<void> Function()>(
    (ref) => () => ref.read(videoPlayerProvider).stop());

/// Quitte proprement le serveur ouvert : lecture arrêtée, position envoyée
/// et séance notée chez lui. Ne lève rien et n'attend jamais plus de [limit].
Future<void> leaveServer(Ref ref, {Duration limit = leaveServerLimit}) async {
  if (ref.read(serverSessionProvider) == null) return;
  final playing = ref.read(playBackModel) != null;
  try {
    await onThisServer(ref, (_) async {
      await ref.read(playerStopProvider)();
      await ref.read(viewingRecorderProvider).settled(limit: limit);
      if (playing) {
        await ref.read(playbackReportQueueWorkerProvider.notifier).drainQueue();
      }
    }).timeout(limit);
  } catch (error) {
    _log.warning('Serveur quitté sans attendre (${error.runtimeType})');
  }
  ref.read(playBackModel.notifier).update((_) => null);
}

/// Le serveur qu'on est en train d'ouvrir, ou null.
final serverSwitcherProvider =
    NotifierProvider<ServerSwitcher, ProfileServer?>(ServerSwitcher.new);

/// Change de serveur sous le même profil : `userProvider` passe d'un compte
/// à l'autre sans jamais être vide, et le journal reste affichable.
class ServerSwitcher extends Notifier<ProfileServer?> {
  Future<bool>? _running;

  @override
  ProfileServer? build() => null;

  /// Ouvre [server]. Un deuxième choix pendant l'attente remplace le
  /// premier. Faux si son compte n'est plus utilisable sur cet appareil : le
  /// serveur ouvert le reste.
  Future<bool> switchTo(ProfileServer server) {
    if (_running == null && _isOpen(server)) return Future.value(true);
    state = server;
    return _running ??= _run();
  }

  bool _isOpen(ProfileServer server) {
    final user = ref.read(userProvider);
    return user != null && server.matches(user);
  }

  Future<bool> _run() async {
    try {
      // L'accueil se vide avant le départ : ce qu'il montrait de l'ancien
      // serveur ne doit pas reparaître sous le nouveau.
      await Future<void>.delayed(serverSwitchPause);
      await _rememberOwner();
      await leaveServer(ref);
      while (true) {
        final target = state!;
        if (_isOpen(target)) return true;
        final accounts = await ref.read(sharedUtilityProvider).getAccounts();
        if (state != target) continue;
        final account = accounts.where(target.matches).firstOrNull;
        if (account == null || account.credentials.token.isEmpty) return false;
        _open(account);
        return true;
      }
    } finally {
      // Dans le même élan que la réponse : un choix fait juste après
      // commence un nouveau changement.
      _running = null;
      state = null;
    }
  }

  void _open(AccountModel account) {
    ref.read(authProvider.notifier).clearServerProviders();
    ref.read(libraryPlayedOverridesProvider.notifier).state = const {};
    ref.read(unwatchedLibraryFirstPageProvider.notifier).state = null;
    ref.invalidate(recommendationResultProvider);
    ref.read(localConnectionAvailableProvider.notifier).state = false;
    ref.read(userProvider.notifier).updateUser(account);
    // L'état du réseau était celui de l'autre serveur.
    ref
        .read(connectivityStatusProvider.notifier)
        .checkConnectivity(immediate: true)
        .ignore();
  }

  /// Le nom et la photo du profil sont ceux du compte d'origine : retenus en
  /// le quittant, pour les autres serveurs.
  Future<void> _rememberOwner() async {
    final profile = ref.read(currentProfileProvider);
    if (profile == null || ref.read(activeServerKeyProvider).isNotEmpty) return;
    final saved =
        ref.read(profilesProvider).where((p) => p.id == profile.id).firstOrNull;
    if (saved == null ||
        (saved.name == profile.name && saved.avatar == profile.avatar)) {
      return;
    }
    try {
      await ref.read(profilesProvider.notifier).save(profile);
    } catch (error) {
      _log.warning('Profil non mis à jour (${error.runtimeType})');
    }
  }
}
