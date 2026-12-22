import 'dart:math';

import 'package:logging/logging.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/plex/plex_call.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_items.dart';
import 'package:kinos/plex/plex_query.dart';

final _log = Logger('Plex');

const _segments = {
  'intro': MediaSegmentType.intro,
  'credits': MediaSegmentType.outro,
  'commercial': MediaSegmentType.commercial,
};

/// Les passages que l'on peut sauter. Vide si le serveur ne les a pas cherchés.
MediaSegmentDtoQueryResult plexSegments(PlexJson item) {
  final segments = [
    for (final marker in plexList(item, 'Marker'))
      if ((
        _segments[marker['type']],
        marker['startTimeOffset'],
        marker['endTimeOffset']
      )
          case (final MediaSegmentType type, final num start, final num end)
          when end > start)
        MediaSegmentDto(
            // Jellyfin en donne un ; rien ne s'en sert.
            itemId: '${item['ratingKey']}',
            type: type,
            startTicks: plexTicks(start),
            endTicks: plexTicks(end))
  ];
  return MediaSegmentDtoQueryResult(
      items: segments, totalRecordCount: segments.length, startIndex: 0);
}

/// La plus grande image utile à ce débit.
String plexResolution(int bitrate) => switch (bitrate) {
      >= 40000000 => '3840x2160',
      >= 8000000 => '1920x1080',
      >= 2000000 => '1280x720',
      >= 1000000 => '720x480',
      _ => '480x360',
    };

/// Ouvre un titre pour le lecteur : le fichier d'origine tant qu'il tient dans
/// le débit demandé, sinon la conversion de Plex.
///
/// Seules ses réponses portent le jeton, dans les adresses que lit mpv.
class PlexPlayback {
  PlexPlayback(this.library, this.reports,
      {this.newSession = _sessionId, this.onFileAccess});

  final PlexLibrary library;
  final PlexReports reports;
  final String Function() newSession;

  /// Faux si Plex refuse le fichier lui-même : à distance, sans Plex Pass.
  final void Function(bool allowed)? onFileAccess;

  static final _random = Random.secure();
  static String _sessionId() => [
        for (var i = 0; i < 16; i++)
          _random.nextInt(256).toRadixString(16).padLeft(2, '0')
      ].join();

  PlexClient get _plex => library.plex;

  late final List<PlexRoute> routes = [
    PlexRoute('POST', 'items/*/playbackinfo', _open, known: {
      'userid', 'enabledirectplay', 'enabledirectstream', //
      'enabletranscoding', 'autoopenlivestream', 'maxstreamingbitrate', //
      'starttimeticks', 'mediasourceid', 'audiostreamindex', //
      'subtitlestreamindex', //
    }),
    PlexRoute('GET', 'mediasegments/*', (call) async {
      final id = call.ids.first;
      final path = '/library/metadata/$id';
      final answer =
          await _plex.get(path, query: const {'includeMarkers': '1'});
      final item = plexList(answer, 'Metadata').firstOrNull;
      return item == null ? throw PlexFailure(path, 404) : plexSegments(item);
    }, known: {'includesegmenttypes'}),
  ];

  /// Plex refuse (400) de convertir pour une plateforme qu'il ne connaît pas,
  /// comme « linux ».
  static const _profile = {
    'X-Plex-Platform': 'Chrome',
    'X-Plex-Client-Profile-Name': 'generic',
  };

  static const _base = '/video/:/transcode/universal';

  /// La conversion en cours : une seule à la fois, sinon le serveur garde
  /// l'ancienne pour rien.
  String? _converting;

  Future<void> _stopConversion() async {
    final session = _converting;
    _converting = null;
    if (session != null) await stopConversion(_plex, session);
  }

  static Future<void> stopConversion(PlexClient plex, String session) async {
    try {
      await plex.send('$_base/stop', query: {'session': session});
    } on PlexFailure {
      // Déjà finie.
    } on PlexUnreachable {
      // Plex l'arrête seul au bout d'un moment.
    }
  }

  Future<PlaybackInfoResponse> _open(PlexCall call) async {
    final item = await library.title(call.ids.first);
    reports.remember(item);
    await _stopConversion();

    final media = plexList(item, 'Media');
    final wanted = call.one('mediaSourceId');
    final chosen = media.where((m) => '${m['id']}' == wanted).firstOrNull ??
        media.firstOrNull;
    if (chosen == null) {
      return const PlaybackInfoResponse(
          mediaSources: [], errorCode: PlaybackErrorCode.nocompatiblestream);
    }
    final source = plexSource(chosen);
    final parts = plexList(chosen, 'Part');
    final file = parts.firstOrNull?['key'];
    if (file is! String || !await _allowed(file)) {
      return const PlaybackInfoResponse(
          mediaSources: [], errorCode: PlaybackErrorCode.notallowed);
    }
    final limit = call.number('maxStreamingBitrate') ?? 0;
    final convert = call.flag('enableDirectPlay') == false ||
        limit > 0 && (source.bitrate ?? 0) > limit ||
        // Plex réunit les parties d'un film coupé en deux ; le fichier, non.
        parts.length > 1;

    final session = newSession();
    if (convert) {
      final converted = await _convert(call.ids.first,
          media: media.indexOf(chosen),
          parts: parts,
          source: source,
          session: session,
          bitrate: limit > 0 ? limit : source.bitrate ?? 20000000,
          audio: call.number('audioStreamIndex'),
          subtitle: call.number('subtitleStreamIndex'));
      if (converted != null) {
        _converting = session;
        return PlaybackInfoResponse(
            mediaSources: [converted], playSessionId: session);
      }
      // Conversion refusée : mieux vaut le fichier d'origine que rien.
    }
    return PlaybackInfoResponse(mediaSources: [
      _withSubtitles(source, parts).copyWith(path: _address(file))
    ], playSessionId: session);
  }

  /// Demandé avant d'ouvrir : le lecteur, refusé, ne dirait pas pourquoi. Un
  /// contournement de cette règle de Plex est exclu.
  Future<bool> _allowed(String file) async {
    try {
      await _plex.send(file, method: 'HEAD');
    } on PlexFailure catch (error) {
      if (error.statusCode == 402 || error.statusCode == 403) {
        _log.warning('fichier refusé (${error.statusCode})');
        onFileAccess?.call(false);
        return false;
      }
      // Autre refus : la lecture dira ce qu'il en est.
      return true;
    }
    onFileAccess?.call(true);
    return true;
  }

  String _address(String path) {
    final (:url, :token) = _plex.server();
    final base = Uri.parse(url);
    final target = Uri.parse(path);
    return base.replace(
        path: '${base.path.replaceFirst(RegExp(r'/$'), '')}${target.path}',
        queryParameters: {
          ...target.queryParameters,
          'X-Plex-Token': token
        }).toString();
  }

  /// Un sous-titre posé à côté du film se lit à son adresse.
  MediaSourceInfo _withSubtitles(
          MediaSourceInfo source, List<PlexJson> parts) =>
      source.copyWith(mediaStreams: [
        for (final (index, stream) in (source.mediaStreams ?? const []).indexed)
          if (stream.isExternal == true && _raw(parts, index)?['key'] is String)
            stream.copyWith(
                supportsExternalStream: true,
                deliveryUrl: _address('${_raw(parts, index)!['key']}'))
          else
            stream
      ]);

  static PlexJson? _raw(List<PlexJson> parts, int index) =>
      parts.isEmpty ? null : plexStreams(parts.first).elementAtOrNull(index);

  Future<MediaSourceInfo?> _convert(
    String id, {
    required int media,
    required List<PlexJson> parts,
    required MediaSourceInfo source,
    required String session,
    required int bitrate,
    int? audio,
    int? subtitle,
  }) async {
    final streams = source.mediaStreams ?? const [];
    String? key(MediaStreamType type, int? index) {
      final at = streams.indexWhere((stream) =>
          stream.type == type &&
          stream.index == index &&
          stream.isExternal != true);
      final id = at < 0 ? null : _raw(parts, at)?['id'];
      return id == null ? null : '$id';
    }

    final sound = key(MediaStreamType.audio, audio);
    // Un sous-titre du fichier est dessiné dans l'image. Ceux d'à côté restent
    // au lecteur, comme pour le fichier d'origine.
    final text = key(MediaStreamType.subtitle, subtitle);
    final query = {
      'path': '/library/metadata/$id',
      'mediaIndex': '$media',
      'partIndex': parts.length > 1 ? '-1' : '0',
      'protocol': 'hls',
      'directPlay': '0',
      'directStream': '1',
      'directStreamAudio': '1',
      'hasMDE': '1',
      'location': 'wan',
      'videoBitrate': '${bitrate ~/ 1000}',
      'videoResolution': plexResolution(bitrate),
      'subtitles': text == null ? 'none' : 'burn',
      'session': session,
      'X-Plex-Session-Identifier': session,
      ..._profile,
    };
    try {
      // Plex convertit les pistes choisies pour ce titre, pas celles de la
      // demande.
      for (final part in parts) {
        await _plex.send('/library/parts/${part['id']}', method: 'PUT', query: {
          if (sound != null) 'audioStreamID': sound,
          'subtitleStreamID': text ?? '0',
        });
      }
      final decision = await _plex.get('$_base/decision',
          query: query,
          // L'en-tête du client l'emporte sur l'adresse.
          headers: _profile);
      final code = decision['generalDecisionCode'];
      if (code is num && code >= 2000) {
        _log.warning('conversion refusée ($code)');
        return null;
      }
    } on PlexFailure catch (error) {
      _log.warning('conversion refusée : $error');
      return null;
    }
    final target = Uri(path: '$_base/start.m3u8', queryParameters: {
      ...query,
      'X-Plex-Client-Identifier': _plex.deviceId,
    });
    return _withSubtitles(source, parts).copyWith(
        supportsDirectPlay: false,
        supportsDirectStream: false,
        supportsTranscoding: true,
        transcodingSubProtocol: MediaStreamProtocol.hls,
        transcodingUrl: _address('$target'));
  }
}

/// La position et l'état « vu », rendus au serveur.
class PlexReports {
  PlexReports(this.library);

  final PlexLibrary library;
  PlexClient get _plex => library.plex;

  final _durations = <String, int>{};

  /// Plex veut la durée avec chaque position.
  void remember(PlexJson item) {
    if (item['duration'] case final num duration) {
      _durations['${item['ratingKey']}'] = duration.toInt();
    }
  }

  late final List<PlexRoute> routes = [
    PlexRoute('POST', 'sessions/playing', (call) => _report(call, 'playing')),
    PlexRoute(
        'POST',
        'sessions/playing/progress',
        (call) => _report(
            call, _body(call)['IsPaused'] == true ? 'paused' : 'playing')),
    PlexRoute(
        'POST', 'sessions/playing/stopped', (call) => _report(call, 'stopped')),
    // Plex note la date du jour ; celle choisie à la main reste dans Kinos.
    PlexRoute('POST', 'userplayeditems/*', (call) => _mark(call, true),
        known: {'userid', 'dateplayed'}),
    PlexRoute('DELETE', 'userplayeditems/*', (call) => _mark(call, false),
        known: {'userid'}),
  ];

  static PlexJson _body(PlexCall call) =>
      call.body is PlexJson ? call.body as PlexJson : const {};

  Future<Object?> _report(PlexCall call, String state) async {
    final body = _body(call);
    final ticks = body['PositionTicks'] ?? body['PlaybackStartTimeTicks'];
    await report('${body['ItemId']}',
        state: state,
        positionTicks: ticks is num ? ticks.toInt() : 0,
        session: body['PlaySessionId'] as String?);
    return null;
  }

  static final _ratingKey = RegExp(r'^\d+$');

  static String _path(String id) => _ratingKey.hasMatch(id)
      ? '/library/metadata/$id'
      : throw PlexFailure('/library/metadata/$id', 400);

  Future<void> report(String itemId,
      {required String state,
      required int positionTicks,
      String? session}) async {
    final path = _path(itemId);
    // Un rapport resté en file après un redémarrage n'a plus de lecture.
    if (!_durations.containsKey(itemId)) {
      remember(await library.title(itemId));
    }
    final duration = _durations[itemId] ?? 0;
    final time = plexMilliseconds(positionTicks);
    await _plex.send('/:/timeline', query: {
      'ratingKey': itemId,
      'key': path,
      'state': state,
      'time': '$time',
      'duration': '$duration',
    }, headers: {
      if (session != null) 'X-Plex-Session-Identifier': session,
    });
    if (state != 'stopped') return;
    if (session != null) await PlexPlayback.stopConversion(_plex, session);
    if (duration <= 0 || time < duration * 0.9) return;
    // Le seuil de « vu » se règle chez Plex : le serveur a pu ne rien noter.
    final item = await library.title(itemId);
    final offset = item['viewOffset'];
    if ((item['viewCount'] ?? 0) == 0 || offset is num && offset > 0) {
      await setWatched(itemId, true);
    }
  }

  /// Une saison ou une série se marque d'un seul appel.
  Future<void> setWatched(String itemId, bool watched) {
    _path(itemId);
    return _plex.send(watched ? '/:/scrobble' : '/:/unscrobble', query: {
      'identifier': 'com.plexapp.plugins.library',
      'key': itemId,
    });
  }

  Future<Object?> _mark(PlexCall call, bool watched) async {
    final id = call.ids.first;
    await setWatched(id, watched);
    return library.dto(await library.title(id)).userData;
  }
}
