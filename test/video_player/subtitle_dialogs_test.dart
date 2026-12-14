import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/playback/subtitle_delay.dart';
import 'package:kinos/providers/remote_subtitles_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/items/media_streams_model.dart';
import 'package:kinos/models/playback/playback_model.dart';
import 'package:kinos/models/settings/subtitle_settings_model.dart';
import 'package:kinos/wrappers/players/mpv_subtitle_style.dart';
import 'package:kinos/screens/video_player/components/video_player_options_sheet.dart';
import 'package:kinos/screens/video_player/components/video_subtitle_controls.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/poster_defaults.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _layout = AdaptiveLayoutModel(
  viewSize: ViewSize.desktop,
  layoutMode: LayoutMode.single,
  inputDevice: InputDevice.pointer,
  platform: TargetPlatform.linux,
  isDesktop: true,
  posterDefaults: PosterDefaults(size: 150, ratio: 1.5),
  controller: {},
  sideBarWidth: 0,
  topBarHeight: 0,
  statusBarHeight: 0,
);

class _NoUser extends User {
  @override
  AccountModel? build() => null;
}

class _FakeService implements RemoteSubtitleService {
  int searches = 0;
  Object? error;

  @override
  Future<List<RemoteSubtitleInfo>> search(
      String itemId, String language) async {
    searches++;
    if (error case final error?) throw error;
    return const [
      RemoteSubtitleInfo(id: 'a', name: 'Film.FR.srt', format: 'srt')
    ];
  }

  Object? fetchError;
  Object? saveError;
  final saved = <RemoteSubtitleFile>[];

  @override
  Future<RemoteSubtitleFile> fetch(
      RemoteSubtitleInfo subtitle, String language) async {
    if (fetchError case final error?) throw error;
    return RemoteSubtitleFile(
        id: subtitle.id!,
        name: subtitle.name!,
        language: language,
        format: 'srt',
        bytes: Uint8List.fromList([1]));
  }

  @override
  Future<void> save(String itemId, RemoteSubtitleFile file) async {
    if (saveError case final error?) throw error;
    saved.add(file);
  }
}

void main() {
  late SharedPreferences prefs;
  late _FakeService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    service = _FakeService();
  });

  Future<void> open(
      WidgetTester tester, void Function(BuildContext) onOpen) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWith((ref) => prefs),
        remoteSubtitleServiceProvider.overrideWithValue(service),
        userProvider.overrideWith(_NoUser.new),
      ],
      child: AdaptiveLayout(
        data: _layout,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => onOpen(context),
                child: const Text('ouvrir'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
  }

  testWidgets('la recherche affiche ses résultats', (tester) async {
    await open(
        tester, (context) => showRemoteSubtitleSearch(context, itemId: 'film'));
    expect(tester.takeException(), isNull);
    expect(find.text('Film.FR.srt').hitTestable(), findsOneWidget);
    expect(service.searches, 1);
  });

  testWidgets('la personnalisation rapide s’affiche', (tester) async {
    await open(
        tester,
        (context) => showSubtitleQuickControls(context,
            initialDelay: Duration.zero, onDelayChanged: (_) {}));
    expect(tester.takeException(), isNull);
    expect(find.text('Taille').hitTestable(), findsOneWidget);
  });

  testWidgets('deux repères recalent les sous-titres', (tester) async {
    Duration? applied;
    var at = const Duration(seconds: 10);
    await open(
        tester,
        (context) => showSubtitleQuickControls(context,
            initialDelay: Duration.zero,
            onDelayChanged: (delay) => applied = delay,
            position: () => at));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Je l’entends'));
    await tester.pump();
    expect(applied, isNull);
    at = const Duration(seconds: 12);
    await tester.tap(find.text('Je la lis'));
    await tester.pump();
    expect(applied, const Duration(seconds: -2));
    expect(find.text('-2000 ms'), findsOneWidget);
    await tester.tap(find.text('+250 ms'));
    await tester.pump();
    expect(applied, const Duration(milliseconds: -1750));
  });

  testWidgets('Réinitialiser remet aussi la vitesse', (tester) async {
    await open(
        tester,
        (context) => showSubtitleQuickControls(context,
            initialDelay: Duration.zero, onDelayChanged: (_) {}));
    final container = ProviderScope.containerOf(
        tester.element(find.text('Réinitialiser')),
        listen: false);
    await container
        .read(subtitleDelayProvider.notifier)
        .set(const Duration(seconds: 2), speed: 25 / 24);
    await tester.pump();
    expect(find.text('+2000 ms · vitesse ×1,042'), findsOneWidget);
    await tester.tap(find.text('Réinitialiser'));
    await tester.pump();
    expect(container.read(subtitleDelayProvider), subtitleTimingZero);
    expect(find.text('+0 ms'), findsOneWidget);
  });

  testWidgets('les réglages avancés s’ouvrent depuis la personnalisation',
      (tester) async {
    await open(
        tester,
        (context) => showSubtitleQuickControls(context,
            initialDelay: Duration.zero, onDelayChanged: (_) {}));
    await tester.tap(find.text('Réglages avancés'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(VideoSubtitleControls).hitTestable(), findsOneWidget);
  });

  testWidgets('un refus du fournisseur se lit dans la fenêtre', (tester) async {
    service.fetchError =
        const RemoteSubtitleException(500, RemoteSubtitleStep.fetch);
    await open(
        tester, (context) => showRemoteSubtitleSearch(context, itemId: 'film'));
    await tester.tap(find.text('Télécharger'));
    await tester.pumpAndSettle();
    expect(service.searches, 1);
    expect(service.saved, isEmpty);
    expect(find.text('Film.FR.srt'), findsOneWidget);
    expect(find.textContaining('n’a pas livré').hitTestable(), findsOneWidget);
  });

  testWidgets('un sous-titre enregistré ferme la fenêtre', (tester) async {
    await open(
        tester, (context) => showRemoteSubtitleSearch(context, itemId: 'film'));
    await tester.tap(find.text('Télécharger'));
    await tester.pumpAndSettle();
    expect(service.saved.single.language, 'fre');
    expect(find.text('Film.FR.srt'), findsNothing);
  });

  testWidgets('un refus du serveur n’est pas une liste vide', (tester) async {
    service.error = const RemoteSubtitleException(403);
    await open(
        tester, (context) => showRemoteSubtitleSearch(context, itemId: 'film'));
    expect(find.textContaining('pas le droit'), findsOneWidget);
  });

  test('les réglages par défaut gardent la taille et le contour de mpv', () {
    final style = mpvSubtitleProperties(const SubtitleSettingsModel());
    expect(style['sub-font-size'], '38.0');
    expect(style['sub-border-size'], '1.65');
    expect(style['sub-color'], '#FFFFFFFF');
    expect(style['sub-margin-y'], '72');
    expect(style['sub-pos'], '100.0');
  });

  test('un fond coloré passe en bandeau, une position haute en sub-pos', () {
    final style = mpvSubtitleProperties(const SubtitleSettingsModel(
        backGroundColor: Color(0x80000000), verticalOffset: 1));
    expect(style['sub-border-style'], 'background-box');
    expect(style['sub-back-color'], '#80000000');
    expect(style['sub-margin-y'], '300');
    expect(double.parse(style['sub-pos']!), closeTo(41.7, .1));
  });

  test('un sous-titre téléchargé rejoint les pistes du film', () {
    SubStreamModel sub(int index) => SubStreamModel(
        name: '',
        id: '$index',
        title: '',
        displayTitle: '',
        language: 'eng',
        codec: 'srt',
        isDefault: false,
        isExternal: false,
        index: index);
    final streams =
        MediaStreamsModel(defaultSubStreamIndex: 2, versionStreams: [
      VersionStreamModel(
          name: '',
          index: 0,
          id: 's',
          defaultAudioStreamIndex: null,
          defaultSubStreamIndex: null,
          videoStreams: [],
          audioStreams: [],
          subStreams: [sub(2), sub(3)])
    ]);
    final file = RemoteSubtitleFile(
        id: 'a',
        name: 'Film.FR',
        language: 'fre',
        format: 'srt',
        bytes: Uint8List(1));
    final (first, added) = withDownloadedSubtitle(streams, file, '/tmp/a.srt')!;
    expect(first.subStreams.map((stream) => stream.index), [2, 3, 4]);
    expect((added.url, added.isExternal, added.language),
        ('/tmp/a.srt', true, 'fre'));
    expect(first.currentVersionStream?.id, 's');
    // Téléchargé deux fois, il n'apparaît qu'une.
    final (second, _) = withDownloadedSubtitle(first, file, '/tmp/b.srt')!;
    expect(second.subStreams, hasLength(3));
  });

  test('l’extension annoncée ne peut pas sortir du dossier', () {
    expect(remoteSubtitleFormat('../SRT'), 'srt');
    expect(remoteSubtitleFormat(null), 'srt');
  });
}
