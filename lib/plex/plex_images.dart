import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:http/http.dart' as http;

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_items.dart';

/// Les serveurs Plex dont on montre des images, et ce qu'ils exigent en
/// en-tête. En mémoire seulement : une adresse d'image ne porte jamais de
/// jeton, on la retrouve dans le cache et les journaux.
///
/// Le cache d'images est unique dans l'application et ne connaît pas
/// Riverpod : ce registre aussi.
class PlexImageAccess {
  PlexImageAccess._();

  static final _headers = <String, Map<String, String>>{};

  static String? _host(Uri uri) => uri.hasAuthority ? uri.origin : null;

  /// Les images à l'adresse [url] pourront être lues.
  static void remember(String url, {required String token, String? deviceId}) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.isScheme('http') && !uri.isScheme('https')) return;
    final host = _host(uri);
    if (host == null || token.isEmpty) return;
    _headers[host] = {
      'X-Plex-Token': token,
      if (deviceId != null) 'X-Plex-Client-Identifier': deviceId,
    };
  }

  /// Les images des serveurs de [account], s'il est un compte Plex.
  static void rememberAccount(AccountModel account) {
    final credentials = account.credentials;
    if (!isPlexServer(credentials.serverId)) return;
    for (final url in [credentials.url, credentials.localUrl ?? '']) {
      remember(url, token: credentials.token, deviceId: credentials.deviceId);
    }
  }

  /// Ce qu'il faut joindre à la demande de [uri] ; vide hors de Plex.
  static Map<String, String> headersFor(Uri uri) =>
      _headers[_host(uri)] ?? const {};
}

/// Télécharge les images en joignant à celles de Plex leur en-tête.
class PlexImageFileService extends FileService {
  PlexImageFileService(this.inner, {http.Client? client})
      : _client = client ?? http.Client();

  final FileService inner;
  final http.Client _client;

  @override
  int get concurrentFetches => inner.concurrentFetches;

  @override
  Future<FileServiceResponse> get(String url,
      {Map<String, String>? headers}) async {
    final uri = Uri.parse(url);
    final access = PlexImageAccess.headersFor(uri);
    if (access.isEmpty) return inner.get(url, headers: headers);
    if (uri.path.endsWith('/clearLogos')) return _anyLogo(uri, access);
    // Une redirection emporterait le jeton ailleurs.
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers.addAll({...?headers, ...access});
    return HttpGetResponse(await _client.send(request));
  }

  /// Les logos essayés avant de s'en tenir au titre écrit.
  static const _tried = 6;

  Future<http.Response> _read(Uri uri, Map<String, String> headers) async =>
      http.Response.fromStream(await _client.send(http.Request('GET', uri)
        ..followRedirects = false
        ..headers.addAll(headers)));

  /// Plex connaît des logos pour ce titre et n'en a choisi aucun : le premier
  /// qui se lit sur un fond sombre. Aucun : 404, et le titre s'écrit.
  ///
  /// Rien n'est changé sur le serveur.
  Future<FileServiceResponse> _anyLogo(
      Uri list, Map<String, String> access) async {
    final none =
        HttpGetResponse(http.StreamedResponse(const Stream.empty(), 404));
    final response = await _read(list.replace(queryParameters: const {}),
        {...access, 'Accept': 'application/json'});
    if (response.statusCode != 200) return none;
    final Object? body;
    try {
      body = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      return none;
    }
    final keys = [
      if (body case {'MediaContainer': {'Metadata': final List logos}}) ...[
        for (final logo in logos)
          if (logo case {'key': final String key, 'selected': true}) key,
        for (final logo in logos)
          if (logo case {'key': final String key}) key,
      ]
    ];
    final at = list.path.indexOf('/library/metadata/');
    final address = list.replace(path: list.path.substring(0, at)).toString();
    String sized(String key, int width, int height) =>
        plexImageUrl(address.split('?').first, '',
            type: ImageType.logo, tag: ':$key', width: width, height: height);
    int size(String name, int fallback) =>
        int.tryParse(list.queryParameters[name] ?? '') ?? fallback;
    for (final key in {...keys}.take(_tried)) {
      final small = await _read(Uri.parse(sized(key, 160, 64)), access);
      if (small.statusCode != 200 || !await readsOnDark(small.bodyBytes)) {
        continue;
      }
      final request = http.Request(
          'GET', Uri.parse(sized(key, size('width', 800), size('height', 310))))
        ..followRedirects = false
        ..headers.addAll(access);
      return HttpGetResponse(await _client.send(request));
    }
    return none;
  }
}

/// Vrai si le logo [bytes] se voit sur un fond sombre : une bonne part de ce
/// qu'il dessine est claire ou colorée. Un logo noir n'est pas rare.
Future<bool> readsOnDark(List<int> bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(Uint8List.fromList(bytes));
    final image = (await codec.getNextFrame()).image;
    final data =
        await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    image.dispose();
    codec.dispose();
    if (data == null) return false;
    var drawn = 0, bright = 0;
    for (var i = 0; i + 3 < data.lengthInBytes; i += 4) {
      if (data.getUint8(i + 3) < 128) continue;
      drawn++;
      if ([0, 1, 2].any((c) => data.getUint8(i + c) >= 110)) bright++;
    }
    return drawn > 0 && bright / drawn >= .25;
  } catch (_) {
    return false;
  }
}

const _paths = {
  ImageType.primary: 'thumb',
  ImageType.backdrop: 'art',
  ImageType.logo: 'clearLogo',
};

/// Plex rend sinon des PNG, quatre fois plus lourds. Un logo garde sa
/// transparence.
const _jpegQuality = 90;

/// L'adresse d'une image du serveur Plex à [address]. [tag] est l'étiquette de
/// [plexTag] ; sans elle, l'image actuelle du titre [itemId]. Sans taille,
/// l'original. Vide si Plex n'a pas ce genre d'image.
String plexImageUrl(String address, String itemId,
    {ImageType type = ImageType.primary,
    String? tag,
    int? width,
    int? height}) {
  final kind = _paths[type];
  final path = tag != null
      ? plexTagPath(tag)
      : kind == null
          ? ''
          : '/library/metadata/$itemId/$kind';
  // Un portrait est public, sur les serveurs de Plex, mais souvent en
  // 2000 × 2000 : le serveur le réduit comme le reste.
  final public = path.startsWith('https://');
  if (path.isEmpty || public && (width == null || height == null)) return path;
  final base = Uri.tryParse(address);
  if (base == null || !base.hasAuthority) return public ? path : '';
  if (!public && !path.startsWith('/')) return '';
  // Pas une image : la liste où en prendre une.
  if (path.endsWith('/clearLogos')) {
    return base.replace(
        path: '${base.path.replaceFirst(RegExp(r'/$'), '')}$path',
        queryParameters: {
          if (width != null) 'width': '$width',
          if (height != null) 'height': '$height',
        }).toString();
  }
  final prefix = base.path.endsWith('/')
      ? base.path.substring(0, base.path.length - 1)
      : base.path;
  if (width == null || height == null) {
    return base.resolve('$prefix$path').toString();
  }
  final logo = type == ImageType.logo;
  return base.replace(path: '$prefix/photo/:/transcode', queryParameters: {
    'url': path,
    'width': '$width',
    'height': '$height',
    // 1 : remplit la taille demandée ; 0 : tient dedans.
    'minSize': logo ? '0' : '1',
    'upscale': '0',
    if (!logo) ...{'format': 'jpeg', 'quality': '$_jpegQuality'},
  }).toString();
}

typedef PlexImage = ({String url, String provider});

/// Les autres images du titre [itemId] : de quoi choisir au partage d'un
/// ticket, ou en modifiant la fiche. Vide si Plex n'a pas ce genre d'image.
Future<List<PlexImage>> plexOtherImages(
    PlexClient plex, String itemId, ImageType type,
    {int? limit}) async {
  final (list, width, height) = switch (type) {
    ImageType.primary => ('posters', 780, 1170),
    ImageType.backdrop => ('arts', 1280, 720),
    ImageType.logo => ('clearLogos', 800, 310),
    _ => ('', 0, 0),
  };
  if (list.isEmpty) return const [];
  final answer =
      await plex.get('/library/metadata/$itemId/$list', start: 0, size: limit);
  final address = plex.server().url;
  return [
    if (answer['Metadata'] case final List images)
      for (final image in images)
        if (image case {'key': final String key})
          // Une affiche publique garde son adresse : un ticket la retient, et
          // doit la retrouver sans ce serveur.
          (
            url: key.startsWith('https://')
                ? key
                : plexImageUrl(address, itemId,
                    type: type, tag: ':$key', width: width, height: height),
            provider:
                image['provider'] is String ? image['provider'] as String : ''
          )
  ];
}
