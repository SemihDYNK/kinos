import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/account_model.dart';

/// Montre l'entrée « Plex ». Cachée dans une version publiée tant qu'on ne
/// peut pas y lire un film (`--dart-define=KINOS_PLEX=true` la montre).
const plexVisible = bool.fromEnvironment('KINOS_PLEX');

/// [plexVisible], remplaçable dans les tests.
final plexVisibleProvider = Provider<bool>((ref) => plexVisible);

const _prefix = 'plex-';

/// La seule façon de savoir qu'un serveur est un Plex.
bool isPlexServer(String? serverId) => serverId?.startsWith(_prefix) ?? false;

String plexServerId(String machineIdentifier) => '$_prefix$machineIdentifier';

/// Le `machineIdentifier` d'un [serverId] Plex.
String plexMachineId(String serverId) => serverId.substring(_prefix.length);

/// Le compte plex.tv est le même sur tous ses serveurs. La file de lecture et
/// des caches ne regardent que l'utilisateur : il porte donc aussi le serveur.
String plexUserId(String plexAccountId, String machineIdentifier) =>
    '$plexAccountId-$machineIdentifier';

/// L'identifiant plex.tv de la personne.
String plexAccountIdOf(AccountModel account) => account.id.split('-').first;
