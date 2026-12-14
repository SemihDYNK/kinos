import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/playback/direct_playback_model.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/playback/subtitle_align.dart';
import 'package:kinos/playback/subtitle_auto_sync.dart';
import 'package:kinos/playback/subtitle_delay.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/screens/video_player/components/subtitle_auto_sync_button.dart';

import '../widgets/seerr_discovery_section_test.dart' show TestUser;
import 'series_track_preferences_test.dart' show sub;
import 'subtitle_align_test.dart' show film, variant;

String _two(int value) => value.toString().padLeft(2, '0');

String _clock(int ms) =>
    '${_two(ms ~/ 3600000)}:${_two(ms ~/ 60000 % 60)}:${_two(ms ~/ 1000 % 60)}'
    ',${(ms % 1000).toString().padLeft(3, '0')}';

Uint8List srt(List<SubtitleCue> cues) => utf8.encode([
      for (final (i, cue) in cues.indexed)
        '${i + 1}\n${_clock(cue.start)} --> ${_clock(cue.end)}\nRéplique\n',
    ].join('\n'));

/// La piste 9, externe, est affichée.
PlaybackModel _playing(List<SubStreamModel> streams, {int shown = 9}) =>
    DirectPlaybackModel(
      item: MovieModel.fromBaseDto(
          const BaseItemDto(id: 'film', name: 'film'), null),
      media: const Media(url: 'film'),
      mediaStreams: MediaStreamsModel(
        versionStreamIndex: 0,
        defaultSubStreamIndex: shown,
        versionStreams: [
          VersionStreamModel(
            name: 'v',
            index: 0,
            defaultAudioStreamIndex: -1,
            defaultSubStreamIndex: shown,
            videoStreams: const [],
            audioStreams: const [],
            subStreams: streams,
            size: 12300000000,
          ),
        ],
      ),
    );

void main() {
  final speech = film(1);
  final shown = sub(9, 'fre').copyWith(isExternal: true, url: () => 'shown');
  final english = sub(4, 'eng').copyWith(url: () => 'english');
  final asked = <String>[];
  late Map<String, Object> files;

  setUp(() {
    asked.clear();
    files = {
      'shown': srt(variant(speech, offset: 2500, keep: 0.8, jitter: 100)),
      'english': srt(speech),
      'signs': srt(speech.take(11).toList()),
      'other': srt(film(5)),
    };
  });

  Override loader() =>
      subtitleFileLoaderProvider.overrideWithValue((url) async {
        asked.add(url);
        final file = files[url]!;
        if (file is Future<Uint8List>) return file;
        if (file is Uint8List) return file;
        throw file;
      });

  ProviderContainer open(PlaybackModel? model) {
    final container = ProviderContainer(overrides: [
      userProvider.overrideWith(TestUser.new),
      appDatabaseProvider
          .overrideWith((ref) => AppDatabase(ref, NativeDatabase.memory())),
      loader(),
    ]);
    addTearDown(container.dispose);
    container.read(playBackModel.notifier).state = model;
    container.listen(subtitleAutoSyncProvider, (_, __) {});
    return container;
  }

  Future<SubtitleAutoSyncStatus> run(ProviderContainer container) async {
    await container.read(subtitleAutoSyncProvider.notifier).run();
    return container.read(subtitleAutoSyncProvider).status;
  }

  test('le décalage trouvé est appliqué et retenu', () async {
    final model = _playing([english, shown]);
    final container = open(model);
    final delay = container.read(subtitleDelayProvider.notifier);
    await delay.restore(model.item, shown);

    expect(await run(container), SubtitleAutoSyncStatus.applied);
    expect(container.read(subtitleDelayProvider).delay.inMilliseconds,
        closeTo(-2500, 60));
    expect(container.read(subtitleAutoSyncProvider).reference?.language, 'eng');
    expect((await delay.restore(model.item, shown)).delay.inMilliseconds,
        closeTo(-2500, 60));

    // Une seconde demande ne relit rien, et ne trouve plus rien à changer.
    expect(await run(container), SubtitleAutoSyncStatus.alreadyInSync);
    expect(asked, ['shown', 'english']);
  });

  test('une autre vitesse est corrigée et retenue', () async {
    const speed = 25 / 24;
    files['shown'] = srt(variant(speech, speed: 1 / speed, jitter: 100));
    final model = _playing([english, shown]);
    final container = open(model);
    final delay = container.read(subtitleDelayProvider.notifier);
    await delay.restore(model.item, shown);

    expect(await run(container), SubtitleAutoSyncStatus.applied);
    expect(container.read(subtitleAutoSyncProvider).speed, speed);
    expect(container.read(subtitleDelayProvider).speed, speed);
    expect((await delay.restore(model.item, shown)).speed, speed);
    expect(await run(container), SubtitleAutoSyncStatus.alreadyInSync);
  });

  test('rien ne part au serveur avant la demande, ni en double', () async {
    final wait = Completer<Uint8List>();
    files['english'] = wait.future;
    final container = open(_playing([english, shown]));
    await pumpEventQueue();
    expect(asked, isEmpty);
    final first = run(container);
    await run(container);
    await run(container);
    wait.complete(srt(speech));
    expect(await first, SubtitleAutoSyncStatus.applied);
    expect(asked, ['shown', 'english']);
  });

  test('sans repère, rien ne change et rien n’est demandé', () async {
    final useless = [
      sub(2, 'fre', forced: true).copyWith(url: () => 'signs'),
      sub(3, 'eng').copyWith(codec: 'pgssub', url: () => 'image'),
      sub(5, 'eng').copyWith(isExternal: true, url: () => 'english'),
      sub(6, 'eng'),
    ];
    final container = open(_playing([...useless, shown]));
    expect(await run(container), SubtitleAutoSyncStatus.noReference);
    expect(asked, isEmpty);

    container.read(playBackModel.notifier).state =
        _playing([english, shown.copyWith(codec: 'pgssub')]);
    expect(await run(container), SubtitleAutoSyncStatus.unreadable);
    expect(asked, isEmpty);
    expect(container.read(subtitleDelayProvider), subtitleTimingZero);
  });

  test('une piste forcée qui ne le dit pas laisse la place', () async {
    final container = open(_playing([
      sub(2, 'fre').copyWith(url: () => 'signs'),
      english,
      shown,
    ]));
    expect(await run(container), SubtitleAutoSyncStatus.applied);
    expect(asked, ['shown', 'signs', 'english']);
  });

  test('sans rapport ou sans réponse, le réglage en place reste', () async {
    final other = sub(4, 'eng').copyWith(url: () => 'other');
    final model = _playing([other, shown]);
    final container = open(model);
    const manual = Duration(milliseconds: -300);
    final delay = container.read(subtitleDelayProvider.notifier);
    await delay.restore(model.item, shown);
    await delay.set(manual);
    expect(await run(container), SubtitleAutoSyncStatus.noMatch);

    files['english'] = StateError('hors ligne');
    container.read(playBackModel.notifier).state = _playing([english, shown]);
    expect(await run(container), SubtitleAutoSyncStatus.failed);
    // Un échec n'est pas retenu.
    files['english'] = srt(speech);
    expect(container.read(subtitleDelayProvider).delay, manual);
    expect(await run(container), SubtitleAutoSyncStatus.applied);
  });

  test('un réglage ou une piste choisis entre-temps ont le dernier mot',
      () async {
    final wait = Completer<Uint8List>();
    files['english'] = wait.future;
    final container = open(_playing([english, shown]));
    final delay = container.read(subtitleDelayProvider.notifier);

    final first = container.read(subtitleAutoSyncProvider.notifier).run();
    await delay.set(const Duration(seconds: 1));
    final second = container.read(subtitleAutoSyncProvider.notifier).run();
    container.read(playBackModel.notifier).state =
        _playing([english, shown], shown: 4);
    wait.complete(srt(speech));
    await Future.wait([first, second]);

    expect(container.read(subtitleDelayProvider).delay,
        const Duration(seconds: 1));
    expect(container.read(subtitleAutoSyncProvider).status,
        SubtitleAutoSyncStatus.idle);
    // La lecture en cours a servi aux deux demandes.
    expect(asked, ['shown', 'english']);
  });

  for (final keyboard in [false, true]) {
    testWidgets('le bouton marche ${keyboard ? 'au clavier' : 'à la souris'}',
        (tester) async {
      final container = open(_playing([english, shown]));
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
            home: Scaffold(body: Center(child: SubtitleAutoSyncButton()))),
      ));
      expect(find.textContaining('12,3 Go'), findsOneWidget);

      await tester.runAsync(() async {
        if (keyboard) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        } else {
          await tester.tap(find.text('Recaler automatiquement'));
        }
        await tester.pump();
        expect(find.textContaining('Comparaison en cours'), findsOneWidget);
        while (container.read(subtitleAutoSyncProvider).status ==
            SubtitleAutoSyncStatus.working) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pump();
      expect(find.textContaining('déplacés de −2,5 s'), findsOneWidget);
      if (keyboard) {
        // Le focus n'a pas quitté le bouton.
        expect(
            Focus.of(tester.element(find.text('Recaler automatiquement')))
                .hasFocus,
            isTrue);
      }
    });
  }
}
