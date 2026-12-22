import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/items/media_segments_model.dart' as segments_model;
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/playback/direct_playback_model.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/models/playback/transcode_playback_model.dart';
import 'package:kinos/models/settings/video_player_settings.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/models/syncing/sync_item.dart';
import 'package:kinos/models/syncing/sync_settings_model.dart';
import 'package:kinos/plex/plex_translator.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/incognito_mode_provider.dart';
import 'package:kinos/providers/playback_report_queue_provider.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/sync_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/util/bitrate_helper.dart';

import 'plex_support.dart';

class _User extends User {
  @override
  AccountModel? build() => plexAccount();
}

/// Rien n'est téléchargé.
class _Sync extends StateNotifier<SyncSettingsModel> implements SyncNotifier {
  _Sync() : super(SyncSettingsModel());
  @override
  Future<SyncedItem?> getSyncedItem(String? id) async => null;
  @override
  Future<void> updatePlaybackPosition(
      {String? itemId, required Duration position}) async {}
  @override
  Future<void> updatePlayedItem(String? itemId,
      {DateTime? datePlayed,
      required bool played,
      bool responseSuccessful = false}) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Online extends ConnectivityStatus {
  @override
  ConnectionState build() => ConnectionState.ethernet;
  @override
  Future<void> checkConnectivity({bool immediate = false}) async {}
}

Map<String, Object> _version(int id, String part, int kbps) => {
      'id': id,
      'bitrate': kbps,
      'container': 'mkv',
      'videoCodec': 'hevc',
      'Part': [
        {
          'id': id * 10,
          'key': '/library/parts/$part/file.mkv',
          'file': '/films/$part.mkv',
          'Stream': [
            {
              'id': 1,
              'streamType': 1,
              'index': 0,
              'codec': 'hevc',
              'bitrate': kbps
            },
            {
              'id': 2,
              'streamType': 2,
              'index': 1,
              'codec': 'ac3',
              'languageCode': 'fra'
            },
            {
              'id': 3,
              'streamType': 2,
              'index': 2,
              'codec': 'aac',
              'languageCode': 'eng'
            },
            {
              'id': 4,
              'streamType': 3,
              'index': 3,
              'codec': 'srt',
              'languageCode': 'eng'
            },
            {
              'id': 5,
              'streamType': 3,
              'codec': 'srt',
              'key': '/library/streams/5',
              'languageCode': 'fra'
            },
          ]
        }
      ]
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<http.Request> sent;
  late Map<String, Object?> film;
  late ProviderContainer container;

  Future<void> start([Map<String, Object> more = const {}]) async {
    plugIn();
    SharedPreferences.setMockInitialValues({});
    sent = [];
    final api = await plexApi({
      '/library/metadata/10': (Uri _) => {
            'Metadata': [film]
          },
      '/:/timeline': {},
      '/:/scrobble': {},
      '/:/unscrobble': {},
      '/library/parts/70': {},
      '/video/:/transcode/universal/decision': {'generalDecisionCode': 1001},
      '/video/:/transcode/universal/stop': {},
      ...more,
    }, sent);
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(overrides: [
      userProvider.overrideWith(_User.new),
      sharedPreferencesProvider.overrideWithValue(prefs),
      appDatabaseProvider
          .overrideWith((ref) => AppDatabase(ref, NativeDatabase.memory())),
      connectivityStatusProvider.overrideWith(_Online.new),
      incognitoProvider.overrideWithValue(false),
      syncProvider.overrideWith((ref) => _Sync()),
      videoPlayerProvider.overrideWith((ref) => VideoPlayerNotifier(ref)),
      openPlexApiProvider.overrideWithValue(api),
    ]);
    addTearDown(container.dispose);
  }

  setUp(() => film = {
        'ratingKey': '10',
        'type': 'movie',
        'title': 'Le Phare',
        'duration': 6000000,
        'librarySectionID': 6,
        'Media': [_version(7, 'un', 5000)],
      });

  Future<MovieModel> open() async => (await container
          .read(jellyApiProvider)
          .usersUserIdItemsItemIdGet(itemId: '10'))
      .body! as MovieModel;
  Future<PlaybackModel?> play(MovieModel item) =>
      container.read(playbackModelHelper).createPlaybackModel(null, item);
  Iterable<Uri> to(String path) =>
      sent.map((request) => request.url).where((url) => url.path == path);

  group('ouvrir', () {
    test('le fichier d’origine, à son adresse Plex', () async {
      await start();
      final model = await play(await open());
      expect(model, isA<DirectPlaybackModel>());
      final url = Uri.parse(model!.media!.url);
      expect(url.host, 'loin.test');
      expect(url.path, '/library/parts/un/file.mkv');
      expect(url.queryParameters, {'X-Plex-Token': 'jeton-serveur'});
      // Sans choix de la personne : la première piste, aucun sous-titre.
      expect(model.mediaStreams!.currentAudioStream!.index, 1);
      expect(model.mediaStreams!.currentSubStream!.index, -1);
      expect(to('/video/:/transcode/universal/decision'), isEmpty);
    });

    test('la fiche ne porte aucun jeton', () async {
      await start();
      final response = await container
          .read(jellyApiProvider)
          .api
          .itemsItemIdGet(itemId: '10');
      expect(response.bodyString, isNot(contains('jeton')));
    });

    test('un sous-titre posé à côté du film garde son adresse', () async {
      await start();
      final model = await play(await open());
      final outside =
          model!.mediaStreams!.subStreams.where((sub) => sub.isExternal);
      final url = Uri.parse(outside.single.url!);
      expect(url.path, '/library/streams/5');
      expect(url.queryParameters, {'X-Plex-Token': 'jeton-serveur'});
    });

    test('deux versions : celle demandée est lue', () async {
      film['Media'] = [_version(7, 'un', 5000), _version(8, 'deux', 9000)];
      await start();
      final item = await open();
      final second = item.copyWith(
          mediaStreams: item.mediaStreams.copyWith(versionStreamIndex: 1));
      final model = await play(second);
      expect(Uri.parse(model!.media!.url).path, '/library/parts/deux/file.mkv');
      expect(model.mediaStreams!.currentVersionStream!.id, '8');
    });
  });

  group('convertir', () {
    Future<void> limit(Bitrate bitrate) async {
      container.read(videoPlayerSettingsProvider.notifier).state =
          VideoPlayerSettingsModel(
              maxHomeBitrate: bitrate, maxInternetBitrate: bitrate);
    }

    test('un débit plus bas passe par la conversion, avec les pistes choisies',
        () async {
      await start();
      await limit(Bitrate.b3Mbps);
      final item = await open();
      final model = await play(item.copyWith(
          mediaStreams: item.mediaStreams
              .copyWith(defaultAudioStreamIndex: 2, defaultSubStreamIndex: 3)));
      expect(model, isA<TranscodePlaybackModel>());
      final parts = sent.singleWhere((r) => r.url.path == '/library/parts/70');
      expect(parts.method, 'PUT');
      expect(parts.url.queryParameters,
          {'audioStreamID': '3', 'subtitleStreamID': '4'});
      final url = Uri.parse(model!.media!.url);
      expect(url.path, '/video/:/transcode/universal/start.m3u8');
      final query = url.queryParameters;
      expect(query['videoBitrate'], '3000');
      expect(query['videoResolution'], '1280x720');
      expect(query['subtitles'], 'burn');
      expect(query['X-Plex-Token'], 'jeton-serveur');
      expect(query['session'], model.playbackInfo!.playSessionId);
      final decision = sent.singleWhere(
          (r) => r.url.path == '/video/:/transcode/universal/decision');
      expect(decision.headers['X-Plex-Platform'], 'Chrome');
    });

    test('un débit plus haut que le fichier le lit tel quel', () async {
      await start();
      await limit(Bitrate.b20Mbps);
      expect(await play(await open()), isA<DirectPlaybackModel>());
    });

    test('conversion refusée : le fichier d’origine, pas un écran vide',
        () async {
      await start({'/video/:/transcode/universal/decision': 400});
      await limit(Bitrate.b3Mbps);
      expect(await play(await open()), isA<DirectPlaybackModel>());
    });

    test('un film en deux parties est réuni par Plex', () async {
      final version = _version(7, 'un', 5000);
      film['Media'] = [
        {
          ...version,
          'Part': [
            ...version['Part'] as List,
            {'id': 70, 'key': '/library/parts/bis/file.mkv'}
          ]
        }
      ];
      await start();
      final model = await play(await open());
      expect(Uri.parse(model!.media!.url).queryParameters['partIndex'], '-1');
    });

    test('changer de qualité arrête la conversion précédente', () async {
      await start();
      await limit(Bitrate.b3Mbps);
      final first = await play(await open());
      await play(await open());
      expect(
          to('/video/:/transcode/universal/stop')
              .single
              .queryParameters['session'],
          first!.playbackInfo!.playSessionId);
    });
  });

  test('repères : intro et générique ; aucun repère, liste vide', () async {
    await start();
    final api = container.read(jellyApiProvider);
    expect((await api.mediaSegmentsGet(id: '10'))!.body!.segments, isEmpty);
    film['Marker'] = [
      {'type': 'intro', 'startTimeOffset': 1000, 'endTimeOffset': 61000},
      {'type': 'credits', 'startTimeOffset': 5700000, 'endTimeOffset': 6000000},
      {'type': 'credits', 'startTimeOffset': 5, 'endTimeOffset': 5},
      {'type': 'inconnu', 'startTimeOffset': 5, 'endTimeOffset': 50},
    ];
    final segments = (await api.mediaSegmentsGet(id: '10'))!.body!.segments;
    expect([
      for (final s in segments) (s.type, s.start, s.end)
    ], [
      (
        segments_model.MediaSegmentType.intro,
        const Duration(seconds: 1),
        const Duration(seconds: 61)
      ),
      (
        segments_model.MediaSegmentType.outro,
        const Duration(seconds: 5700),
        const Duration(seconds: 6000)
      ),
    ]);
  });

  group('rapports', () {
    PlaybackStopInfo stop(int ticks) =>
        PlaybackStopInfo(itemId: '10', positionTicks: ticks);
    Future<void> stopAt(int seconds) => container
        .read(jellyApiProvider)
        .sessionsPlayingStoppedPost(body: stop(seconds * 10000000));
    Future<int> waiting() async => (await container
            .read(appDatabaseProvider)
            .getPendingPlaybackEvents
            .get())
        .length;

    test('la position part en millisecondes, avec la durée de la fiche',
        () async {
      await start();
      await container.read(jellyApiProvider).sessionsPlayingProgressPost(
          body: const PlaybackProgressInfo(
              itemId: '10',
              positionTicks: 1250000000,
              isPaused: true,
              playSessionId: 's1'));
      final request = sent.singleWhere((r) => r.url.path == '/:/timeline');
      expect(request.url.queryParameters, {
        'ratingKey': '10',
        'key': '/library/metadata/10',
        'state': 'paused',
        'time': '125000',
        'duration': '6000000',
      });
      expect(request.headers['X-Plex-Session-Identifier'], 's1');
      expect(await waiting(), 0);
    });

    test('arrêt à 95 % : marqué vu si Plex ne l’a pas fait', () async {
      await start();
      await stopAt(5700);
      expect(to('/:/scrobble').single.queryParameters['key'], '10');

      sent.clear();
      film['viewCount'] = 1;
      await stopAt(5700);
      expect(to('/:/scrobble'), isEmpty);

      // Revu : Plex a gardé une reprise au lieu de finir la séance.
      film['viewOffset'] = 5700000;
      await stopAt(5700);
      expect(to('/:/scrobble'), hasLength(1));
    });

    test('arrêt à 40 % : jamais marqué vu', () async {
      await start();
      await stopAt(2400);
      expect(to('/:/timeline').single.queryParameters['state'], 'stopped');
      expect(to('/:/scrobble'), isEmpty);
    });

    test('Plex refuse : le rapport reste en file, puis repart', () async {
      final answers = <String, Object>{'/:/timeline': 500};
      var broken = true;
      await start({
        ...answers,
        '/:/timeline': (Uri _) => broken ? 500 : <String, Object>{},
      });
      await stopAt(2400);
      expect(await waiting(), 1);
      broken = false;
      sent.clear();
      container.listen(playbackReportQueueWorkerProvider, (_, __) {});
      await container
          .read(playbackReportQueueWorkerProvider.notifier)
          .drainQueue();
      expect(await waiting(), 0);
      expect(to('/:/timeline').single.queryParameters['time'], '2400000');
    });

    test('vu, puis non vu, par l’identifiant du titre ou de la série',
        () async {
      await start();
      final api = container.read(jellyApiProvider);
      final seen = await api.usersUserIdPlayedItemsItemIdPost(
          itemId: '10', datePlayed: DateTime(2020));
      expect(seen.isSuccessful, isTrue);
      expect(to('/:/scrobble').single.queryParameters,
          {'identifier': 'com.plexapp.plugins.library', 'key': '10'});
      await api.usersUserIdPlayedItemsItemIdDelete(itemId: '10');
      expect(to('/:/unscrobble'), hasLength(1));
    });
  });
}
