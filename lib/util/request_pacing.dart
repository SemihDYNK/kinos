import 'dart:async';
import 'dart:collection';
import 'dart:developer';
import 'dart:io';

/// Étale les requêtes envoyées au serveur Jellyfin.
///
/// Un serveur saturé continue de traiter une requête que Kinos a déjà
/// abandonnée : la renvoyer aussitôt en ajoute une deuxième au pire moment.
/// D'où trois garde-fous : peu de listes demandées à la fois
/// ([RequestGate]), des renvois espacés, et jamais sans avoir vérifié que
/// le serveur répond ([sendPaced]).

/// Au-delà, une requête sans réponse est abandonnée : sans délai, une
/// connexion à demi morte laissait un chargement tourner indéfiniment.
const requestTimeout = Duration(seconds: 30);

/// Attentes avant de renvoyer une lecture restée sans réponse.
const stalledRetryDelays = [Duration(seconds: 15), Duration(seconds: 60)];

/// Attentes après une coupure franche (connexion refusée, réseau perdu) :
/// la requête n'occupe en général pas le serveur, on réessaie vite.
const _brokenRetryDelays = [
  Duration(milliseconds: 200),
  Duration(milliseconds: 400),
  Duration(milliseconds: 600),
];

/// Patience des rangées de l'accueil : le temps des renvois espacés, sans
/// quoi leur réponse arriverait après que la rangée a renoncé.
const homeRequestPatience = Duration(minutes: 4);

/// Laisse passer [maxConcurrent] envois à la fois, les suivants attendent
/// leur tour dans l'ordre d'arrivée.
class RequestGate {
  RequestGate(this.maxConcurrent);

  final int maxConcurrent;
  final _waiting = Queue<Completer<void>>();
  int _running = 0;

  Future<T> run<T>(Future<T> Function() action) async {
    if (_running < maxConcurrent) {
      _running++;
    } else {
      final turn = Completer<void>();
      _waiting.add(turn);
      // La place est transmise telle quelle par celui qui sort.
      await turn.future;
    }
    try {
      return await action();
    } finally {
      if (_waiting.isEmpty) {
        _running--;
      } else {
        _waiting.removeFirst().complete();
      }
    }
  }
}

/// Commun à toute l'app : le client Jellyfin peut être recréé.
final jellyfinGate = RequestGate(6);

final _id = RegExp(r'^[0-9a-fA-F-]{32,36}$');

/// Une liste (rangées d'accueil, bibliothèque) attend son tour. Passent
/// tout de suite : les actions, la recherche, et ce qui vise un titre
/// précis (fiche, épisodes, lecture), que l'utilisateur vient d'ouvrir.
bool waitsItsTurn(String method, Uri url, {bool search = false}) {
  if (method != 'GET' || search) return false;
  final segments = url.pathSegments;
  for (var i = 0; i < segments.length; i++) {
    final isUser = i > 0 && segments[i - 1].toLowerCase() == 'users';
    if (!isUser && _id.hasMatch(segments[i])) return false;
  }
  return true;
}

/// Envoie une requête, et la renvoie au besoin.
///
/// [repeatable] : seules les lectures sont rejouées, un POST (rapport de
/// lecture, marquer vu) a pu être reçu avant la coupure.
/// [serverAnswers] : petite requête de test, faite avant de renvoyer une
/// lecture restée sans réponse. [onStalled] prévient que le test a échoué.
Future<T> sendPaced<T>(
  Future<T> Function() send, {
  required bool repeatable,
  required Future<bool> Function() serverAnswers,
  void Function()? onStalled,
  RequestGate? gate,
  Duration timeout = requestTimeout,
  Future<void> Function(Duration) wait = Future<void>.delayed,
}) async {
  var broken = 0;
  var stalled = 0;
  while (true) {
    try {
      // Le délai ne court qu'une fois le tour venu, et la place est rendue
      // pendant les attentes.
      Future<T> attempt() => send().timeout(timeout);
      return await (gate == null ? attempt() : gate.run(attempt));
    } on TimeoutException {
      if (!repeatable) rethrow;
      var answers = false;
      while (!answers) {
        if (stalled == stalledRetryDelays.length) rethrow;
        final delay = stalledRetryDelays[stalled++];
        log('No answer, next try in ${delay.inSeconds}s');
        await wait(delay);
        answers = await serverAnswers();
        if (!answers) onStalled?.call();
      }
    } on IOException catch (e) {
      if (!repeatable || broken == _brokenRetryDelays.length) rethrow;
      final delay = _brokenRetryDelays[broken++];
      log('Connection failed ($broken/${_brokenRetryDelays.length}), '
          'retrying in ${delay.inMilliseconds}ms: $e');
      await wait(delay);
    }
  }
}
