import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

import 'package:kinos/bootstrap/close_playback.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/models/items/overview_model.dart';
import 'package:kinos/models/media_playback_model.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/models/playback/playback_queue_source.dart';
import 'package:kinos/models/playback/playback_queue_state.dart';
import 'package:kinos/models/video_stream_model.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';

import '../support/fake_base_player.dart';

class _NoopWakelockPlatform extends WakelockPlusPlatformInterface {
  @override
  Future<void> toggle({required bool enable}) async {}
  @override
  Future<bool> get enabled async => false;
}

/// Un titre sans réseau, qui note les arrêts rapportés au serveur.
class _Title extends PlaybackModel {
  _Title(String id, this.reports, {this.reportGate})
      : super(
          item: _movie(id),
          media: Media(url: id),
          playbackInfo: null,
        );

  final List<String> reports;

  /// Retient le rapport d'arrêt, comme un serveur lent.
  final Completer<void>? reportGate;

  @override
  List<SubStreamModel>? get subStreams => const [];

  @override
  PlaybackModel updatePlaybackQueue(PlaybackQueueState newQueue) => this;

  @override
  Future<PlaybackModel?> playbackStarted(Duration position, Ref ref) async => null;

  @override
  Future<PlaybackModel?> updatePlaybackPosition(Duration position, bool isPlaying, Ref ref) async => null;

  @override
  Future<PlaybackModel?> playbackStopped(Duration position, Duration? totalDuration, Ref ref) async {
    reports.add(item.id);
    await reportGate?.future;
    return null;
  }
}

ItemBaseModel _movie(String id) => ItemBaseModel(
      name: id,
      id: id,
      overview: const OverviewModel(genres: [], summary: ''),
      parentId: null,
      playlistId: null,
      images: null,
      childCount: null,
      primaryRatio: null,
      userData: const UserData(),
      canDownload: null,
      canDelete: null,
      jellyType: null,
    );

/// La préparation du titre suivant, retenue comme par un serveur lent.
class _SlowHelper extends PlaybackModelHelper {
  const _SlowHelper({required super.ref, required this.answer});

  final Future<PlaybackModel?> answer;

  @override
  Future<PlaybackModel?> createPlaybackModel(
    BuildContext? context,
    ItemBaseModel? item, {
    PlaybackModel? oldModel,
    List<ItemBaseModel>? libraryQueue,
    PlaybackQueueSource? queueSource,
    bool showPlaybackOptions = false,
    PlaybackType? forcedPlaybackType,
    Duration? startPosition,
  }) =>
      answer;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  WakelockPlusPlatformInterface.instance = _NoopWakelockPlatform();

  late ProviderContainer container;
  late FakeBasePlayer player;
  late List<String> reports;
  late Completer<PlaybackModel?> prepared;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    reports = [];
    prepared = Completer();
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      videoPlayerProvider.overrideWith((ref) => VideoPlayerNotifier(ref)),
      playbackModelHelper.overrideWith((ref) => _SlowHelper(ref: ref, answer: prepared.future)),
    ]);
    addTearDown(container.dispose);
    addTearDown(() => Future.delayed(const Duration(milliseconds: 50)));
    player = FakeBasePlayer();
    await container.read(videoPlayerProvider).setup(player);
  });

  Future<bool> load(PlaybackModel title) =>
      container.read(videoPlayerProvider.notifier).loadPlaybackItem(title, Duration.zero);

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 2000 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    expect(done(), isTrue, reason: 'jamais arrivé');
  }

  VideoPlayerState screen() => container.read(mediaPlaybackProvider).state;

  test('quitter pendant que l\'épisode suivant se prépare : il ne part pas', () async {
    await load(_Title('un', reports));
    final next = container.read(playbackModelHelper).loadNewVideo(_movie('deux'));
    await container.read(videoPlayerProvider).stop();
    prepared.complete(_Title('deux', reports));

    expect(await next, isNull);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(player.commands, isNot(contains('load deux')));
    expect(container.read(playBackModel), isNull);
    expect(screen(), VideoPlayerState.disposed);
    expect(reports, ['un']);
  });

  test('sans arrêt, l\'épisode suivant part bien', () async {
    await load(_Title('un', reports));
    final next = container.read(playbackModelHelper).loadNewVideo(_movie('deux'));
    prepared.complete(_Title('deux', reports));

    expect((await next)?.item.id, 'deux');
    await until(() => player.commands.length == 5);
    expect(player.commands, ['load un', 'play', 'stop', 'load deux', 'play']);
    expect(container.read(playBackModel)?.item.id, 'deux');
  });

  test('quitter pendant l\'ouverture : rien ne se lance, et la reprise n\'est pas effacée', () async {
    player.loadGate = Completer();
    final loading = load(_Title('un', reports));
    await until(() => player.commands.contains('load un'));
    await container.read(videoPlayerProvider).stop();
    player.loadGate!.complete();

    expect(await loading, isFalse);
    expect(player.commands, ['load un', 'stop']);
    expect(container.read(playBackModel), isNull);
    expect(screen(), VideoPlayerState.disposed);
    // Jamais parti : un arrêt à 0 remettrait le titre au début.
    expect(reports, isEmpty);
  });

  test('relancer un titre juste après en avoir quitté un autre : il garde son suivi', () async {
    final slowServer = Completer<void>();
    await load(_Title('un', reports, reportGate: slowServer));
    final stopping = container.read(videoPlayerProvider).stop();
    final loading = load(_Title('deux', reports));
    await until(() => reports.contains('un'));
    slowServer.complete();
    await stopping;

    expect(await loading, isTrue);
    expect(container.read(playBackModel)?.item.id, 'deux');
    await container.read(videoPlayerProvider).stop();
    expect(player.commands.last, 'stop');
    expect(reports, ['un', 'deux']);
  });

  test('deux titres lancés coup sur coup : seul le dernier joue', () async {
    final slow = player.loadGate = Completer();
    final first = load(_Title('un', reports));
    await until(() => player.commands.contains('load un'));
    player.loadGate = null;
    final second = load(_Title('deux', reports));
    await until(() => player.commands.contains('load deux'));
    slow.complete();

    expect(await first, isFalse);
    expect(await second, isTrue);
    expect(player.commands.where((c) => c == 'play'), hasLength(1));
    expect(container.read(playBackModel)?.item.id, 'deux');
  });

  group('à la fermeture de la fenêtre', () {
    test('l\'arrêt est rapporté avant de rendre la main, sans la seconde d\'attente', () async {
      await load(_Title('un', reports));
      final watch = Stopwatch()..start();
      await container.read(closePlaybackProvider)();
      expect(reports, ['un']);
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 900)));
    });

    test('un serveur muet ne retient pas la fermeture', () async {
      await load(_Title('un', reports, reportGate: Completer()));
      await container
          .read(closePlaybackProvider)(limit: const Duration(milliseconds: 100))
          .timeout(const Duration(seconds: 2));
      expect(reports, ['un']);
    });
  });
}
