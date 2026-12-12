import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/providers/remote_subtitles_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/models/account_model.dart';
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

  @override
  Future<void> download(String itemId, String subtitleId) async =>
      throw const RemoteSubtitleException(500);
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

  testWidgets('un téléchargement ne relance pas la recherche', (tester) async {
    await open(
        tester, (context) => showRemoteSubtitleSearch(context, itemId: 'film'));
    await tester.tap(find.text('Télécharger'));
    await tester.pumpAndSettle();
    expect(service.searches, 1);
    expect(find.text('Film.FR.srt'), findsOneWidget);
    expect(find.textContaining('erreur 500'), findsOneWidget);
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

  test('un sous-titre ajouté se reconnaît à son fichier', () {
    PlaybackInfoResponse info(List<String> paths) =>
        PlaybackInfoResponse(mediaSources: [
          MediaSourceInfo(id: 's', mediaStreams: [
            const MediaStream(
                type: MediaStreamType.subtitle, isExternal: false, index: 2),
            for (final path in paths)
              MediaStream(
                  type: MediaStreamType.subtitle, isExternal: true, path: path),
          ])
        ]);
    expect(
        externalSubtitlePaths(info(['a.srt', 'b.srt']), 's')
            .difference(externalSubtitlePaths(info(['b.srt']), 's')),
        {'a.srt'});
  });
}
