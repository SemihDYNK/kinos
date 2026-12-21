import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/providers/user_provider.dart';

/// Le serveur ouvert a changé pendant une tâche : ce qui restait à faire
/// visait l'ancien. Ni une panne, ni une erreur à montrer.
class ServerChangedException implements Exception {
  const ServerChangedException();
  @override
  String toString() => 'Le serveur ouvert a changé';
}

/// Le compte ouvert, sur son serveur. Un profil garde la même portée d'un
/// serveur à l'autre : c'est ceci qui dit qu'on a changé.
typedef ServerSession = ({String userId, String serverId});

final serverSessionProvider = Provider<ServerSession?>((ref) =>
    ref.watch(userProvider.select((user) => user == null || user.id.isEmpty
        ? null
        : (
            userId: user.id,
            serverId: serverNameFor(
                serverId: user.credentials.serverId, url: user.credentials.url)
          ))));

class _Binding {
  _Binding(this.session);
  final ServerSession session;

  /// La tâche est finie : ce qu'elle a laissé derrière elle (un minuteur, un
  /// provider créé pendant) garde sa Zone mais n'est plus lié au serveur.
  bool done = false;
}

const _zoneKey = #kinosServerSession;

_Binding? get _binding => switch (Zone.current[_zoneKey]) {
      final _Binding binding when !binding.done => binding,
      _ => null,
    };

/// Lie [task] au serveur ouvert. Si on en change, ses requêtes suivantes
/// lèvent [ServerChangedException] sans partir (cf. [ServerGuard]) ; elle
/// appelle `check` avant d'écrire dans la base.
Future<T> onThisServer<T>(
    Ref ref, Future<T> Function(void Function() check) task) async {
  // Au sein d'une autre tâche, toujours le serveur de celle-ci.
  final session = _binding?.session ?? ref.read(serverSessionProvider);
  if (session == null) return task(() {});
  void check() {
    if (ref.read(serverSessionProvider) != session) {
      throw const ServerChangedException();
    }
  }

  check();
  final binding = _Binding(session);
  try {
    return await runZoned(() => task(check), zoneValues: {_zoneKey: binding});
  } finally {
    binding.done = true;
  }
}

/// Le serveur d'une requête, retenu à son départ : elle ne part pas, ou sa
/// réponse est jetée, si un autre est ouvert entre-temps.
class ServerGuard {
  ServerGuard(this.ref)
      : _bound = _binding,
        _started = ref.read(serverSessionProvider);

  final Ref ref;
  final _Binding? _bound;
  final ServerSession? _started;

  bool get changed {
    final now = ref.read(serverSessionProvider);
    if (_bound case final bound?) return now != bound.session;
    // Hors d'une tâche liée : ni la connexion (sans compte au départ), ni la
    // déconnexion (sans compte à l'arrivée) ne sont un changement.
    return _started != null && now != null && now != _started;
  }

  void check() {
    if (changed) throw const ServerChangedException();
  }
}
