import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:chopper/chopper.dart' show Response;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

import 'package:kinos/bootstrap/close_playback.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart'
    show MediaSourceInfo, PlaybackInfoDto, PlaybackInfoResponse;
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/models/items/overview_model.dart';
import 'package:kinos/models/media_playback_model.dart';
import 'package:kinos/models/playback/direct_playback_model.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/models/playback/playback_queue_source.dart';
import 'package:kinos/models/playback/playback_queue_state.dart';
import 'package:kinos/models/video_stream_model.dart';
import 'package:kinos/playback/title_launch.dart';
import 'package:kinos/providers/api_provider.dart' show serverUrlProvider;
import 'package:kinos/providers/service_provider.dart' show JellyService;
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/screens/video_player/components/playback_loading_screen.dart';
import 'package:kinos/stats/viewing_recorder.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/bitrate_helper.dart';
import 'package:kinos/util/duration_extensions.dart';
import 'package:kinos/util/item_base_model/play_item_helpers.dart';
import 'package:kinos/util/localization_helper.dart';

import '../support/fake_base_player.dart';

class _NoopWakelockPlatform extends WakelockPlusPlatformInterface {
  @override
  Future<void> toggle({required bool enable}) async {}
  @override
  Future<bool> get enabled async => false;
}

/// Un titre sans réseau, qui note les arrêts rapportés au serveur.
class _Title extends PlaybackModel {
  _Title(String id, this.reports,
      {this.reportGate,
      this.starts,
      this.stops,
      this.progress,
      Duration saved = Duration.zero,
      bool broken = false})
      : super(
          item: _movie(id, saved: saved),
          media: broken ? null : Media(url: id),
          playbackInfo: null,
        );

  final List<String> reports;

  /// Retient le rapport d'arrêt, comme un serveur lent.
  final Completer<void>? reportGate;

  /// Les positions annoncées au départ.
  final List<Duration>? starts;

  /// Ce que chaque arrêt a rapporté.
  final List<({Duration position, Duration? total})>? stops;

  /// Les positions rapportées en cours de lecture.
  final List<Duration>? progress;

  @override
  List<SubStreamModel>? get subStreams => const [];

  @override
  List<AudioStreamModel>? get audioStreams => const [];

  @override
  PlaybackModel updatePlaybackQueue(PlaybackQueueState newQueue) => this;

  @override
  Future<PlaybackModel?> playbackStarted(Duration position, Ref ref) async {
    starts?.add(position);
    return null;
  }

  @override
  Future<PlaybackModel?> updatePlaybackPosition(Duration position, bool isPlaying, Ref ref) async {
    progress?.add(position);
    return null;
  }

  @override
  Future<PlaybackModel?> playbackStopped(Duration position, Duration? totalDuration, Ref ref) async {
    reports.add(item.id);
    stops?.add((position: position, total: totalDuration));
    await reportGate?.future;
    return null;
  }
}

ItemBaseModel _movie(String id, {Duration saved = Duration.zero}) => ItemBaseModel(
      name: id,
      id: id,
      overview: const OverviewModel(genres: [], summary: ''),
      parentId: null,
      playlistId: null,
      images: null,
      childCount: null,
      primaryRatio: null,
      userData: UserData(playbackPositionTicks: saved.toRuntimeTicks),
      canDownload: null,
      canDelete: null,
      jellyType: null,
    );

/// Un film lu tel quel, avec ses pistes et sa qualité.
DirectPlaybackModel _file() => DirectPlaybackModel(
      item: _movie('film'),
      media: Media(url: 'film'),
      mediaStreams: MediaStreamsModel(versionStreams: [], defaultAudioStreamIndex: 1, defaultSubStreamIndex: -1),
      bitRateOptions: {Bitrate.original: true, Bitrate.b20Mbps: false},
    );

PlaybackModel _withTracks(PlaybackModel model, {int? audio, int? subtitle}) =>
    (model as DirectPlaybackModel).copyWith(
      mediaStreams: () =>
          model.mediaStreams?.copyWith(defaultAudioStreamIndex: audio, defaultSubStreamIndex: subtitle),
    );

/// La préparation du titre suivant, retenue comme par un serveur lent.
class _SlowHelper extends PlaybackModelHelper {
  const _SlowHelper({required super.ref, required this.answer, required this.api});

  final Future<PlaybackModel?> Function() answer;

  @override
  final JellyService api;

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
      answer();
}

/// Le serveur d'un changement de piste : retient d'où chacun doit repartir, et
/// fait attendre ceux de [holds], dans l'ordre.
class _TrackServer implements JellyService {
  final starts = <int?>[];
  final holds = <Completer<void>>[];

  @override
  dynamic noSuchMethod(Invocation call) {
    if (call.memberName != #itemsItemIdPlaybackInfoPost) return super.noSuchMethod(call);
    starts.add((call.namedArguments[#body] as PlaybackInfoDto).startTimeTicks);
    return _answer(holds.elementAtOrNull(starts.length - 1));
  }

  Future<Response<PlaybackInfoResponse>> _answer(Completer<void>? hold) async {
    await hold?.future;
    return Response(
      http.Response('', 200),
      const PlaybackInfoResponse(
        mediaSources: [MediaSourceInfo(supportsDirectPlay: true, path: 'http://localhost/film.mkv')],
      ),
    );
  }
}

/// Retient les titres dont la séance a été oubliée.
class _Recorder extends ViewingRecorder {
  _Recorder(super.ref);
  final forgotten = <String>[];

  @override
  void forget(String itemId) {
    forgotten.add(itemId);
    super.forget(itemId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  WakelockPlusPlatformInterface.instance = _NoopWakelockPlatform();

  late ProviderContainer container;
  late FakeBasePlayer player;
  late List<String> reports;
  late Completer<PlaybackModel?> prepared;
  late _TrackServer server;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    reports = [];
    prepared = Completer();
    server = _TrackServer();
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      videoPlayerProvider.overrideWith((ref) => VideoPlayerNotifier(ref)),
      playbackModelHelper.overrideWith((ref) => _SlowHelper(ref: ref, answer: () => prepared.future, api: server)),
      viewingRecorderProvider.overrideWith(_Recorder.new),
      serverUrlProvider.overrideWith((ref) => 'http://localhost'),
    ]);
    addTearDown(container.dispose);
    addTearDown(() => Future.delayed(const Duration(milliseconds: 50)));
    player = FakeBasePlayer();
    await container.read(videoPlayerProvider).setup(player);
  });

  Future<bool> load(PlaybackModel title, {Duration start = Duration.zero}) =>
      container.read(videoPlayerProvider.notifier).loadPlaybackItem(title, start);

  Future<TitleLaunch> launch(PlaybackModel title, {bool Function()? cancelled}) =>
      launchTitle(container.read, title, Duration.zero, cancelled: cancelled);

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

  test('une touche lecture pendant l\'ouverture : quitter arrête bien le titre', () async {
    player.loadGate = Completer();
    final loading = load(_Title('un', reports));
    await until(() => player.commands.contains('load un'));
    final wrapper = container.read(videoPlayerProvider);
    await wrapper.play();
    await wrapper.stop();
    player.loadGate!.complete();

    expect(await loading, isFalse);
    expect(player.commands, ['load un', 'stop']);
    expect(container.read(playBackModel), isNull);
  });

  group('une piste changée', () {
    test('deux fois coup sur coup : le dernier choix l\'emporte', () async {
      final wrapper = container.read(videoPlayerProvider);
      final helper = container.read(playbackModelHelper);
      final title = _Title('un', reports);
      await load(title);
      server.holds.addAll([Completer(), Completer()]);
      final first = helper.shouldReload(title);
      final second = helper.shouldReload(title);
      await until(() => server.starts.length == 2);
      final before = wrapper.playRequest;

      server.holds.last.complete();
      await second;
      expect(wrapper.playRequest, before + 1);

      // Sa réponse arrive trop tard : le second choix le contient déjà.
      server.holds.first.complete();
      await first;
      expect(wrapper.playRequest, before + 1);
      await wrapper.stop();
    });

    test('deux fois, et le serveur refuse le dernier : le premier est gardé', () async {
      final wrapper = container.read(videoPlayerProvider);
      final helper = container.read(playbackModelHelper);
      final title = _Title('un', reports);
      await load(title);
      server.holds.addAll([Completer(), Completer()]);
      final first = helper.shouldReload(title);
      final second = expectLater(helper.shouldReload(title), throwsStateError);
      await until(() => server.starts.length == 2);
      final before = wrapper.playRequest;

      server.holds.last.completeError(StateError('refusé'));
      await second;
      server.holds.first.complete();
      await first;
      expect(wrapper.playRequest, before + 1);
      await wrapper.stop();
    });

    test('puis une autre pendant que la première se cherche : les deux comptent', () async {
      final helper = container.read(playbackModelHelper);
      final title = _file();
      container.read(playBackModel.notifier).update((_) => title);
      final found = Completer<void>();
      final audio = helper.applyChange(title, (model) async {
        await found.future;
        return _withTracks(model, audio: 2);
      });
      final subtitles = helper.applyChange(title, (model) async => _withTracks(model, subtitle: 4));
      await Future<void>.delayed(const Duration(milliseconds: 5));
      found.complete();
      await Future.wait([audio, subtitles]);

      final streams = container.read(playBackModel)?.mediaStreams;
      expect(streams?.defaultAudioStreamIndex, 2);
      expect(streams?.defaultSubStreamIndex, 4);
    });

    test('cherchée pendant que le titre se recharge : remise dans le nouveau flux', () async {
      final wrapper = container.read(videoPlayerProvider);
      final title = _Title('un', reports);
      await load(title);
      final found = Completer<PlaybackModel>();
      var searching = false;
      final change = container.read(playbackModelHelper).applyChange(title, (_) {
        searching = true;
        return found.future;
      });
      await until(() => searching);
      final reloaded = _Title('un', reports);
      await container
          .read(videoPlayerProvider.notifier)
          .loadPlaybackItem(reloaded, Duration.zero, reload: true);
      player.audioTrackCalls.clear();
      found.complete(title);
      await change;

      expect(player.audioTrackCalls, [same(reloaded)]);
      await wrapper.stop();
    });

    test('refusée par le serveur, la qualité affichée redevient la vraie', () async {
      final title = _file();
      container.read(playBackModel.notifier).update((_) => title);
      server.holds.add(Completer());
      final change = expectLater(
        container.read(playbackModelHelper).applyChange(
            title, (model) => model.setQualityOption({Bitrate.original: false, Bitrate.b20Mbps: true})),
        throwsStateError,
      );
      await until(() => server.starts.length == 1);
      expect(container.read(playBackModel)?.bitRateOptions[Bitrate.b20Mbps], isTrue);
      server.holds.single.completeError(StateError('refusé'));
      await change;

      expect(container.read(playBackModel)?.bitRateOptions, title.bitRateOptions);
    });

    test('trop tard, un autre titre joue : l\'ancien ne reprend pas sa place', () async {
      final helper = container.read(playbackModelHelper);
      final title = _Title('un', reports);
      await load(title);
      final found = Completer<PlaybackModel>();
      var searching = false;
      final change = helper.applyChange(title, (_) {
        searching = true;
        return found.future;
      });
      await until(() => searching);
      await load(_Title('deux', reports));
      found.complete(title);
      await change;

      expect(container.read(playBackModel)?.item.id, 'deux');
      expect(server.starts, isEmpty);
    });

    test('trop tard, on a quitté le lecteur : le titre ne se rouvre pas', () async {
      final helper = container.read(playbackModelHelper);
      final title = _Title('un', reports);
      await load(title);
      final found = Completer<PlaybackModel>();
      var searching = false;
      final change = helper.applyChange(title, (_) {
        searching = true;
        return found.future;
      });
      await until(() => searching);
      final quitting = container.read(videoPlayerProvider).stop();
      // L'arrêt n'est pas fini : le titre est encore connu.
      expect(container.read(playBackModel)?.item.id, 'un');
      found.complete(title);
      await change;
      await quitting;

      expect(container.read(playBackModel), isNull);
      expect(server.starts, isEmpty);
    });

    test('trop tard, son décalage de sous-titres n\'est pas pour le suivant', () async {
      final title = _Title('un', reports);
      await load(title);
      player.setSubtitleDelayCalls.clear();
      final change = container.read(videoPlayerProvider).setSubtitleTrack(null, title);
      final next = load(_Title('deux', reports));
      await change;
      expect(player.setSubtitleDelayCalls, isEmpty);
      expect(await next, isTrue);
    });

    test('un saut pendant qu\'elle se recharge est gardé', () async {
      final wrapper = container.read(videoPlayerProvider);
      await load(_Title('un', reports), start: const Duration(minutes: 40));
      player.emit(player.lastState.update(position: const Duration(minutes: 41)));
      await Future<void>.delayed(Duration.zero);
      final reloading = container
          .read(videoPlayerProvider.notifier)
          .loadPlaybackItem(_Title('un', reports), const Duration(minutes: 41), reload: true);
      // mpv revient à zéro en s'arrêtant.
      player.emit(player.lastState.update(position: Duration.zero));
      await wrapper.seek(const Duration(minutes: 50));

      expect(await reloading, isTrue);
      expect(wrapper.awaitedStart, const Duration(minutes: 50));
    });

    test('puis l\'épisode suivant demandé : c\'est lui qui part', () async {
      final helper = container.read(playbackModelHelper);
      final title = _Title('un', reports);
      await load(title);
      server.holds.add(Completer());
      final track = helper.shouldReload(title);
      await until(() => server.starts.length == 1);
      final next = helper.loadNewVideo(_movie('deux'));
      server.holds.single.complete();
      await track;
      prepared.complete(_Title('deux', reports));

      expect((await next)?.item.id, 'deux');
      await until(() => player.commands.length == 5);
      expect(player.commands, ['load un', 'play', 'stop', 'load deux', 'play']);
    });
  });

  group('un titre lancé puis abandonné', () {
    test('annulé pendant son ouverture, puis un autre lancé : l\'autre joue', () async {
      var cancelled = false;
      final slow = player.loadGate = Completer();
      final first = launch(_Title('un', reports), cancelled: () => cancelled);
      await until(() => player.commands.contains('load un'));
      cancelled = true;
      player.loadGate = null;
      final second = launch(_Title('deux', reports));
      await until(() => player.commands.contains('load deux'));
      slow.complete();

      expect(await first, TitleLaunch.dropped);
      expect(await second, TitleLaunch.playing);
      expect(player.commands, ['load un', 'stop', 'load deux', 'play']);
      expect(container.read(playBackModel)?.item.id, 'deux');
    });

    test('annulé alors qu\'il part, puis un autre lancé : l\'autre joue', () async {
      var cancelled = false;
      final first = launch(_Title('un', reports), cancelled: () => cancelled);
      await until(() => player.commands.contains('play'));
      cancelled = true;
      final second = launch(_Title('deux', reports));

      expect(await first, TitleLaunch.dropped);
      expect(await second, TitleLaunch.playing);
      expect(player.commands, ['load un', 'play', 'stop', 'load deux', 'play']);
      expect(container.read(playBackModel)?.item.id, 'deux');
    });

    test('annulé, sans rien relancer : il s\'arrête', () async {
      var cancelled = false;
      final slow = player.loadGate = Completer();
      final first = launch(_Title('un', reports), cancelled: () => cancelled);
      await until(() => player.commands.contains('load un'));
      cancelled = true;
      slow.complete();

      expect(await first, TitleLaunch.dropped);
      expect(player.commands.last, 'stop');
      expect(container.read(playBackModel), isNull);
    });

    test('quitté en route, ce n\'est pas une erreur ; un titre sans fichier en est une', () async {
      final slow = player.loadGate = Completer();
      final first = launch(_Title('un', reports));
      await until(() => player.commands.contains('load un'));
      await container.read(videoPlayerProvider).stop();
      slow.complete();

      expect(await first, TitleLaunch.dropped);
      expect(await launch(_Title('deux', reports, broken: true)), TitleLaunch.failed);
    });
  });

  test('une ouverture qui échoue est une erreur, et ne laisse rien derrière elle', () async {
    final gate = player.loadGate = Completer();
    final launching = launch(_Title('un', reports));
    await until(() => player.commands.contains('load un'));
    gate.completeError(StateError('fichier illisible'));

    expect(await launching, TitleLaunch.failed);
    expect(player.commands, ['load un', 'stop']);
    expect(container.read(playBackModel), isNull);
    expect(reports, isEmpty);
  });

  group('l\'écran de chargement', () {
    late BuildContext page;
    late WidgetRef ref;

    Future<void> pumpHome(WidgetTester tester) => tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildAppTheme(),
            locale: const Locale('fr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: Consumer(builder: (context, widgetRef, _) {
              page = context;
              ref = widgetRef;
              return const Text('accueil');
            }),
          ),
        ));

    /// Lance [id] comme un clic sur Lire, et s'arrête sur son écran de
    /// chargement : le lecteur attend la suite.
    Future<Completer<void>> play(WidgetTester tester, String id) async {
      final gate = player.loadGate = Completer<void>();
      prepared = Completer()..complete(_Title(id, reports));
      unawaited(_movie(id).play(page, ref));
      await tester.pump();
      // L'arrêt du titre d'avant passe par audio_service, qui ne finit que
      // dans le vrai temps.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      await tester.pump();
      expect(find.byType(PlaybackLoadingScreen), findsOneWidget);
      expect(player.commands.last, 'load $id');
      return gate;
    }

    testWidgets('titre quitté en route : son écran se ferme, sans erreur', (tester) async {
      await pumpHome(tester);
      final gate = await play(tester, 'un');
      unawaited(container.read(videoPlayerProvider).stop());
      gate.complete();
      await tester.pump();
      await tester.pump();

      expect(find.byType(PlaybackLoadingScreen), findsNothing);
      expect(find.text(page.localized.errorOpeningMedia), findsNothing);
      expect(find.text('accueil'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('titre annulé puis un autre lancé : l\'écran du second reste', (tester) async {
      await pumpHome(tester);
      final first = await play(tester, 'un');
      tester.widget<PlaybackLoadingScreen>(find.byType(PlaybackLoadingScreen)).onCancel();
      await tester.pump();
      await tester.pump();
      expect(find.byType(PlaybackLoadingScreen), findsNothing);

      await play(tester, 'deux');
      first.complete();
      await tester.pump();
      await tester.pump();

      expect(find.byType(PlaybackLoadingScreen), findsOneWidget);
      expect(find.text(page.localized.errorOpeningMedia), findsNothing);
      expect(player.commands, ['load un', 'stop', 'load deux']);
      expect(container.read(playBackModel)?.item.id, 'deux');
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('la reprise', () {
    const resume = Duration(minutes: 40);
    late List<({Duration position, Duration? total})> stops;
    late List<Duration> progress;
    setUp(() {
      stops = [];
      progress = [];
    });

    Future<void> reach(Duration position) async {
      player.emit(player.lastState.update(position: position, duration: const Duration(hours: 2)));
      await Future<void>.delayed(Duration.zero);
    }

    Future<void> quit() => container.read(videoPlayerProvider).stop(settle: Duration.zero);

    List<String> forgotten() => (container.read(viewingRecorderProvider) as _Recorder).forgotten;

    test('quittée avant la première image : l\'arrêt rend le départ demandé', () async {
      await load(_Title('un', reports, stops: stops), start: resume);
      await quit();
      // Sans durée : à zéro, le titre hors ligne passerait pour vu en entier.
      expect(stops, [(position: resume, total: null)]);
      // Rien n'a été vu : pas de séance dans le journal.
      expect(forgotten(), ['un']);
    });

    test('une fois partie, l\'arrêt rend la position du lecteur', () async {
      await load(_Title('un', reports, stops: stops), start: resume);
      await reach(const Duration(minutes: 41));
      await quit();
      expect(stops, [(position: const Duration(minutes: 41), total: const Duration(hours: 2))]);
      expect(forgotten(), isEmpty);
    });

    test('revenue exprès au début : l\'arrêt rend zéro', () async {
      await load(_Title('un', reports, stops: stops), start: resume);
      await reach(const Duration(minutes: 41));
      await reach(Duration.zero);
      await quit();
      expect(stops.single.position, Duration.zero);
    });

    test('relancée du début puis quittée avant la première image : elle reste', () async {
      await load(_Title('un', reports, stops: stops, saved: resume));
      await quit();
      expect(stops.single.position, resume);
    });

    test('un saut avant la première image la déplace', () async {
      await load(_Title('un', reports, stops: stops), start: resume);
      await container.read(videoPlayerProvider).seek(const Duration(minutes: 50));
      await quit();
      expect(stops.single.position, const Duration(minutes: 50));
    });

    test('en pause avant la première image, le serveur ne reçoit pas zéro', () async {
      await load(_Title('un', reports, progress: progress), start: resume);
      final wrapper = container.read(videoPlayerProvider);
      await wrapper.pause();
      await wrapper.playOrPause();
      expect(progress, [resume, resume]);
    });

    test('au départ, le serveur apprend d\'où le titre part, pas sa vieille reprise', () async {
      final starts = <Duration>[];
      await load(_Title('un', reports, starts: starts, saved: const Duration(minutes: 5)), start: resume);
      expect(starts, [resume]);
    });

    test('au départ, le serveur reçoit la vraie position, jamais zéro', () async {
      final notifier = container.read(videoPlayerProvider.notifier);
      await load(_Title('un', reports, progress: progress), start: resume);
      await notifier.updatePlaying(true);
      expect(progress, [resume]);

      await notifier.updatePlaying(false);
      await reach(const Duration(minutes: 41));
      progress.clear();
      await notifier.updatePlaying(true);
      expect(progress, [const Duration(minutes: 41)]);
    });

    test('un zéro du lecteur avant la première image n\'est pas une position', () async {
      final notifier = container.read(videoPlayerProvider.notifier);
      await load(_Title('un', reports, progress: progress), start: resume);
      // Un titre d'avant, arrêté loin de zéro.
      container.read(mediaPlaybackProvider.notifier).update((state) => state.copyWith(
            playing: true,
            position: const Duration(minutes: 5),
            lastPosition: const Duration(minutes: 5),
          ));
      await notifier.updatePosition(Duration.zero);
      expect(progress, isEmpty);
    });

    test('changer de piste avant la première image repart de là', () async {
      final title = _Title('un', reports);
      await load(title, start: resume);
      await container.read(playbackModelHelper).shouldReload(title);
      expect(server.starts, [resume.toRuntimeTicks]);
      await container.read(videoPlayerProvider).stop();
    });

    test('pendant qu\'une piste se recharge, la position n\'est pas perdue', () async {
      final wrapper = container.read(videoPlayerProvider);
      await load(_Title('un', reports), start: resume);
      await wrapper.beginLoad(reload: true);
      expect(wrapper.knownPosition, resume);

      const further = Duration(minutes: 41);
      await load(_Title('un', reports), start: resume);
      await reach(further);
      // L'interface ne suit pas un titre en pause : le lecteur, si.
      expect(container.read(mediaPlaybackProvider).position, Duration.zero);
      expect(wrapper.knownPosition, further);
      final reloading = wrapper.beginLoad(reload: true);
      // mpv revient à zéro en s'arrêtant.
      player.emit(player.lastState.update(position: Duration.zero));
      await reloading;
      expect(wrapper.knownPosition, further);
    });

    test('la position du titre d\'avant ne passe pas pour la sienne', () async {
      await load(_Title('un', reports));
      await reach(const Duration(minutes: 50));
      await load(_Title('deux', reports, stops: stops), start: resume);
      await quit();
      expect(stops, [(position: resume, total: null)]);
    });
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
