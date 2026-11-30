import 'dart:async';
import 'dart:io';

import 'package:chopper/chopper.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Relevé des requêtes envoyées au serveur Jellyfin, pour mesurer la charge
/// d'un démarrage : `KINOS_TRACE_REQUESTS=1 kinos`.
///
/// Chaque requête s'écrit sur la sortie standard (heure depuis le
/// lancement, type, méthode, chemin, durée, requêtes en vol), puis un bilan
/// tombe à 20 s et à 60 s : totaux, pic de requêtes simultanées, chemins
/// les plus demandés. Seul le chemin est écrit, les identifiants remplacés
/// par `{id}` : jamais la requête ni les en-têtes, qui portent le jeton.
abstract final class RequestTrace {
  static final enabled =
      !kIsWeb && Platform.environment['KINOS_TRACE_REQUESTS'] == '1';

  static final _clock = Stopwatch()..start();
  static final _counts = <String, int>{};
  static final _durations = <String, Duration>{};
  static int _api = 0, _images = 0, _failed = 0, _inFlight = 0, _peak = 0;
  static bool _scheduled = false;

  static final _id = RegExp(r'^[0-9a-fA-F-]{16,}$');

  /// Le chemin, sans identifiant ni paramètre.
  static String shape(Uri url) =>
      '/${url.pathSegments.where((s) => s.isNotEmpty).map((s) => _id.hasMatch(s) ? '{id}' : s).join('/')}';

  static Future<T> track<T>(
      {required String kind,
      required String method,
      required Uri url,
      required Future<T> Function() send,
      bool Function(T)? failed}) async {
    _schedule();
    final path = shape(url);
    final key = '$kind $method $path';
    final start = _clock.elapsed;
    _inFlight++;
    if (_inFlight > _peak) _peak = _inFlight;
    kind == 'img' ? _images++ : _api++;
    _counts[key] = (_counts[key] ?? 0) + 1;
    var ok = true;
    try {
      final result = await send();
      if (failed?.call(result) ?? false) ok = false;
      return result;
    } catch (_) {
      ok = false;
      rethrow;
    } finally {
      _inFlight--;
      if (!ok) _failed++;
      final took = _clock.elapsed - start;
      _durations[key] = (_durations[key] ?? Duration.zero) + took;
      _write('${_seconds(start)} $key ${took.inMilliseconds} ms'
          '${ok ? '' : ' ÉCHEC'} (en vol : ${_inFlight + 1})');
    }
  }

  static void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    Timer(const Duration(seconds: 20), () => _summary('20 s'));
    Timer(const Duration(seconds: 60), () => _summary('60 s'));
  }

  static void _summary(String at) {
    final top = _counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final lines = [
      '── Bilan à $at : ${_api + _images} requêtes ($_api API, $_images images), '
          '$_failed échecs, pic de $_peak simultanées',
      for (final entry in top.take(25))
        '   ${entry.value.toString().padLeft(4)} × ${entry.key}'
            ' (moy. ${(_durations[entry.key]!.inMilliseconds / entry.value).round()} ms)',
    ];
    lines.forEach(_write);
  }

  static String _seconds(Duration at) =>
      '+${(at.inMilliseconds / 1000).toStringAsFixed(2)}s';

  static void _write(String line) => stdout.writeln('[requêtes] $line');
}

/// Les appels d'API Jellyfin, après le choix du serveur et des en-têtes :
/// chaque nouvel essai compte.
class RequestTraceInterceptor implements Interceptor {
  const RequestTraceInterceptor();

  @override
  FutureOr<Response<BodyType>> intercept<BodyType>(Chain<BodyType> chain) {
    final request = chain.request;
    return RequestTrace.track(
        kind: 'api',
        method: request.method,
        url: request.url,
        send: () async => chain.proceed(request),
        failed: (response) => !response.isSuccessful);
  }
}

/// Les téléchargements d'images du cache (jaquettes, bandeaux) : seuls
/// ceux qui partent vraiment sur le réseau.
class TracedFileService extends FileService {
  TracedFileService(this._inner);
  final FileService _inner;

  @override
  int get concurrentFetches => _inner.concurrentFetches;

  @override
  Future<FileServiceResponse> get(String url, {Map<String, String>? headers}) =>
      RequestTrace.track(
          kind: 'img',
          method: 'GET',
          url: Uri.parse(url),
          send: () => _inner.get(url, headers: headers),
          failed: (response) =>
              response.statusCode < 200 || response.statusCode >= 300);
}
