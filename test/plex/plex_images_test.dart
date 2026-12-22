import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/credentials_model.dart';
import 'package:kinos/models/items/chapters_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_images.dart';
import 'package:kinos/plex/plex_items.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/image_provider.dart';
import 'package:kinos/providers/user_provider.dart';

import 'plex_support.dart';

class _User extends User {
  _User(this.account);
  final AccountModel account;
  @override
  AccountModel? build() => account;
}

final jellyfin = AccountModel(
    name: 'Léa',
    id: 'u',
    avatar: '',
    lastUsed: DateTime(2026),
    credentials: CredentialsModel.internal(
        serverId: 'srv', url: 'https://jelly.test', token: 'autre-jeton'));

const film = <String, dynamic>{
  'ratingKey': '48',
  'type': 'movie',
  'title': 'Le Phare',
  'thumb': '/library/metadata/48/thumb/1',
  'art': '/library/metadata/48/art/1',
  'Image': [
    {'type': 'clearLogo', 'url': '/library/metadata/48/clearLogo/1'}
  ],
  'Role': [
    {'tag': 'Jo', 'tagKey': 'aaa', 'thumb': 'https://portraits.test/jo.jpg'}
  ],
  'Chapter': [
    {'startTimeOffset': 0, 'thumb': '/library/media/5/chapterImages/1'},
    {'startTimeOffset': 5000},
  ],
};

void main() {
  /// Ce que [read] tire du compte [account] ouvert.
  T open<T>(AccountModel account, T Function(Ref ref) read) {
    final container = ProviderContainer(overrides: [
      userProvider.overrideWith(() => _User(account)),
      serverUrlProvider.overrideWith((ref) => account.credentials.url),
    ]);
    addTearDown(container.dispose);
    return container.read(Provider<T>(read));
  }

  ImagesData images(PlexJson json, {String machineId = 'abc'}) => open(
      plexAccount(machineId: machineId),
      (ref) =>
          ImagesData.fromBaseItem(plexItem(json, machineId: machineId), ref))!;

  test('affiche, fond et logo : redimensionnés par Plex, sans jeton', () {
    final all = images(film);
    final poster = Uri.parse(all.primary!.path);
    expect(poster.host, 'loin.test');
    expect(poster.path, '/photo/:/transcode');
    expect(poster.queryParameters['url'], '/library/metadata/48/thumb/1');
    expect(poster.queryParameters['format'], 'jpeg');
    expect(Uri.parse(all.backDrop!.single.path).queryParameters,
        containsPair('url', '/library/metadata/48/art/1'));
    final logo = Uri.parse(all.logo!.path).queryParameters;
    expect(logo['url'], '/library/metadata/48/clearLogo/1');
    expect(logo['minSize'], '0');
    // Un JPEG perdrait la transparence.
    expect(logo.containsKey('format'), isFalse);
    for (final image in [all.primary!, all.logo!, ...all.backDrop!]) {
      expect('${image.path} ${image.key}', isNot(contains('jeton')));
    }
  });

  test('un film sans logo choisi : la liste des siens, sans jeton', () {
    final logo =
        images({'ratingKey': '1', 'type': 'movie', 'title': 'X'}).logo!;
    final url = Uri.parse(logo.path);
    expect(url.origin, 'https://loin.test:32400');
    expect(url.path, '/library/metadata/1/clearLogos');
    expect(int.parse(url.queryParameters['width']!), greaterThan(0));
    expect('${logo.path} ${logo.key}', isNot(contains('jeton')));
    expect(
        Uri.parse(plexImageUrl('https://loin.test:32400', '1',
                type: ImageType.logo, tag: ':${plexAutoLogoPath('1')}'))
            .path,
        '/library/metadata/1/clearLogos');
  });

  test('un titre sans affiche : rien à demander', () {
    final all = images({'ratingKey': '1', 'type': 'movie', 'title': 'X'});
    expect(all.primary, isNull);
    expect(all.backDrop, isEmpty);
  });

  test('un épisode montre l’affiche, le fond et le logo de sa série', () {
    final dto = plexItem({
      'ratingKey': '50',
      'type': 'episode',
      'grandparentRatingKey': '40',
      'grandparentThumb': '/library/metadata/40/thumb/2',
      'art': '/library/metadata/40/art/2',
      'Image': [
        {'type': 'clearLogo', 'url': '/library/metadata/40/clearLogo/2'}
      ],
    }, machineId: 'abc');
    final parent =
        open(plexAccount(), (ref) => ImagesData.fromBaseItemParent(dto, ref))!;
    String path(ImageData? image) =>
        Uri.parse(image!.path).queryParameters['url']!;
    expect(path(parent.primary), '/library/metadata/40/thumb/2');
    expect(path(parent.logo), '/library/metadata/40/clearLogo/2');
    expect(path(parent.backDrop!.single), '/library/metadata/40/art/2');
  });

  test('un épisode sans logo : ceux de sa série', () {
    final dto = plexItem({
      'ratingKey': '50',
      'type': 'episode',
      'grandparentRatingKey': '40',
    }, machineId: 'abc');
    final parent =
        open(plexAccount(), (ref) => ImagesData.fromBaseItemParent(dto, ref))!;
    expect(
        Uri.parse(parent.logo!.path).path, '/library/metadata/40/clearLogos');
  });

  test('deux serveurs Plex, même titre 48 : deux clés de cache', () {
    expect(images(film).primary!.key,
        isNot(images(film, machineId: 'def').primary!.key));
  });

  test('affiche changée : la clé change', () {
    expect(
        images(film).primary!.key,
        isNot(images({...film, 'thumb': '/library/metadata/48/thumb/2'})
            .primary!
            .key));
  });

  test('un portrait public est réduit par le serveur', () {
    final person = open(
        plexAccount(),
        (ref) => Person.fromBasePerson(
            plexItem(film, machineId: 'abc').people!.single, ref));
    final url = Uri.parse(person.image!.path);
    expect(url.path, '/photo/:/transcode');
    expect(url.queryParameters['url'], 'https://portraits.test/jo.jpg');
    expect(url.queryParameters['width'], '500');
    // Sans taille, l'original, sans jeton.
    const original = 'https://portraits.test/jo.jpg';
    expect(plexImageUrl('https://plex.test', 'person-aaa', tag: ':$original'),
        original);
    expect(PlexImageAccess.headersFor(Uri.parse(original)), isEmpty);
  });

  test('un chapitre sans image n’en demande pas', () {
    final dto = plexItem(film, machineId: 'abc');
    final chapters = open(plexAccount(),
        (ref) => Chapter.chaptersFromInfo('48', dto.chapters!, ref));
    expect(Uri.parse(chapters.first.imageUrl).queryParameters['url'],
        '/library/media/5/chapterImages/1');
    expect(chapters.last.imageUrl, isEmpty);
  });

  test('sans étiquette : l’image actuelle du titre', () {
    final url = open(plexAccount(),
        (ref) => ref.read(imageUtilityProvider).getItemsImageUrl('48'));
    expect(Uri.parse(url).queryParameters['url'], '/library/metadata/48/thumb');
    expect(
        Uri.parse(itemImageUrl('https://loin.test:32400', '48',
                backdrop: true, plex: true))
            .queryParameters['url'],
        '/library/metadata/48/art');
  });

  test('compte Jellyfin : les adresses de toujours', () {
    final all = open(
        jellyfin,
        (ref) => ImagesData.fromBaseItem(
            const BaseItemDto(
                id: '9', imageTags: {'Primary': 'p'}, backdropImageTags: ['b']),
            ref))!;
    expect(
        all.primary!.path,
        'https://jelly.test/Items/9/Images/Primary'
        '?fillHeight=600&fillWidth=600&quality=90');
    expect(
        all.backDrop!.single.path,
        'https://jelly.test/Items/9/Images/Backdrop/0'
        '?tag=b&fillHeight=2000&fillWidth=2000&quality=90');
    expect(
        all.logo!.path, startsWith('https://jelly.test/Items/9/Images/Logo'));
  });

  group('le jeton', () {
    late List<http.BaseRequest> sent;
    late PlexImageFileService service;
    setUp(() {
      sent = [];
      final client = MockClient((request) async {
        sent.add(request);
        return http.Response('', 200);
      });
      service = PlexImageFileService(HttpFileService(httpClient: client),
          client: client);
      PlexImageAccess.rememberAccount(plexAccount());
    });

    test('part en en-tête vers son serveur, et vers aucun autre', () async {
      await service.get('https://loin.test:32400/photo/:/transcode?url=x');
      expect(sent.single.headers['X-Plex-Token'], 'jeton-serveur');
      // Une redirection l'emporterait ailleurs.
      expect(sent.single.followRedirects, isFalse);
      for (final other in [
        'https://jelly.test/Items/1/Images/Primary',
        'https://loin.test/photo/:/transcode',
        'http://loin.test:32400/photo/:/transcode',
        'https://portraits.test/jo.jpg'
      ]) {
        await service.get(other);
        expect(sent.last.headers.containsKey('X-Plex-Token'), isFalse,
            reason: other);
      }
    });

    test('un compte Jellyfin n’y met rien', () {
      PlexImageAccess.rememberAccount(jellyfin);
      expect(PlexImageAccess.headersFor(Uri.parse('https://jelly.test/x')),
          isEmpty);
    });
  });

  group('aucun logo choisi', () {
    late List<http.BaseRequest> sent;

    Future<List<int>> logo(ui.Color color) async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawRect(
          const ui.Rect.fromLTWH(4, 4, 24, 8), ui.Paint()..color = color);
      final image = await recorder.endRecording().toImage(32, 16);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      return png!.buffer.asUint8List();
    }

    /// Ce que rend Kinos quand Plex propose [logos].
    Future<FileServiceResponse> ask(Map<String, List<int>> logos,
        {int status = 200, String? selected}) {
      sent = [];
      final client = MockClient((request) async {
        sent.add(request);
        if (request.url.path.endsWith('/clearLogos')) {
          return http.Response(
              jsonEncode({
                'MediaContainer': {
                  'size': logos.length,
                  if (logos.isNotEmpty)
                    'Metadata': [
                      for (final key in logos.keys)
                        {'key': key, 'selected': key == selected}
                    ]
                }
              }),
              status);
        }
        return http.Response.bytes(
            logos[request.url.queryParameters['url']]!, 200);
      });
      PlexImageAccess.rememberAccount(plexAccount());
      return PlexImageFileService(HttpFileService(httpClient: client),
              client: client)
          .get(
              'https://loin.test:32400/library/metadata/1/clearLogos'
              '?width=500&height=200',
              headers: {'If-None-Match': 'vieux'});
    }

    test('le premier qui se lit sur un fond sombre', () async {
      final black = await logo(const ui.Color(0xFF000000));
      final white = await logo(const ui.Color(0xFFFFFFFF));
      final red = await logo(const ui.Color(0xFFC01020));
      final got = await ask({'/a': black, '/b': white, '/c': red});
      expect(got.statusCode, 200);
      final last = sent.last.url.queryParameters;
      expect(sent.last.url.path, '/photo/:/transcode');
      expect(
          (last['url'], last['width'], last['height']), ('/b', '500', '200'));
      expect(sent.first.headers['Accept'], 'application/json');
      expect(sent.first.headers.containsKey('If-None-Match'), isFalse);
      for (final request in sent) {
        expect(request.method, 'GET');
        expect(request.headers['X-Plex-Token'], 'jeton-serveur');
        expect('${request.url}', isNot(contains('jeton')));
      }
      expect(await readsOnDark(red), isTrue);
      await ask({'/a': white, '/b': white}, selected: '/b');
      expect(sent.last.url.queryParameters['url'], '/b');
    });

    test('aucun, tous noirs, ou refusé : le titre s’écrira', () async {
      final black = await logo(const ui.Color(0xFF101010));
      expect((await ask({})).statusCode, 404);
      expect((await ask({'/a': black})).statusCode, 404);
      expect((await ask({}, status: 403)).statusCode, 404);
      expect(await readsOnDark([1, 2, 3]), isFalse);
    });
  });

  test('les autres affiches d’un film, pour un ticket', () async {
    SharedPreferences.setMockInitialValues({});
    final sent = <http.Request>[];
    final api = await plexApi({
      '/library/metadata/48/posters': {
        'Metadata': [
          {'key': '/library/metadata/48/file?url=metadata%3A%2F%2Fposters%2Fa'},
          {'key': 'https://affiches.test/b.jpg'},
        ]
      }
    }, sent);
    final images = (await api.itemsItemIdRemoteImagesGet(
            itemId: '48', type: ItemsItemIdRemoteImagesGetType.primary))
        .body!
        .images!;
    expect(Uri.parse(images.first.url!).queryParameters['url'],
        '/library/metadata/48/file?url=metadata%3A%2F%2Fposters%2Fa');
    expect(images.last.url, 'https://affiches.test/b.jpg');
    // Une personne n'a pas d'autres portraits chez Plex.
    final person = await api.itemsItemIdRemoteImagesGet(
        itemId: 'person-a', type: ItemsItemIdRemoteImagesGetType.primary);
    expect(person.body!.images, isEmpty);
  });
}
