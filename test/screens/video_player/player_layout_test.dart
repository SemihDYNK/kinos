import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/models/items/chapters_model.dart';
import 'package:kinos/models/items/media_segments_model.dart';
import 'package:kinos/models/media_playback_model.dart';
import 'package:kinos/models/playback/direct_playback_model.dart';
import 'package:kinos/providers/pip_provider.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/screens/video_player/components/player_glyphs.dart';
import 'package:kinos/screens/video_player/components/player_more_menu.dart';
import 'package:kinos/screens/video_player/video_player_controls.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/bitrate_helper.dart';
import 'package:kinos/util/poster_defaults.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

import '../../support/fake_base_player.dart';
import 'player_next_notice_test.dart' show item;

class _Wakelock extends WakelockPlusPlatformInterface {
  @override
  Future<void> toggle({required bool enable}) async {}
  @override
  Future<bool> get enabled async => false;
}

void main() {
  late ProviderContainer container;
  late FakeBasePlayer player;
  final shot = GlobalKey();

  Future<void> open(WidgetTester tester, {bool playing = true}) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    WakelockPlusPlatformInterface.instance = _Wakelock();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('window_manager'), (_) async => false);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (_) async => ['none']);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
        (_) async => null);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      videoPlayerProvider.overrideWith((ref) => VideoPlayerNotifier(ref)),
      pipStateProvider.overrideWith((ref) => Stream.value(false)),
    ]);
    addTearDown(container.dispose);
    player = FakeBasePlayer();
    await container.read(videoPlayerProvider).setup(player);
    container.read(playBackModel.notifier).state = DirectPlaybackModel(
      item: item('Le dormeur'),
      media: null,
      mediaSegments: MediaSegmentsModel(),
      bitRateOptions: const {Bitrate.original: true, Bitrate.auto: false},
      chapters: [
        for (final (i, name) in ['Un', 'Deux', 'Trois'].indexed)
          Chapter(
              name: name,
              imageUrl: '',
              startPosition: Duration(minutes: i * 9)),
      ],
    );
    container.read(mediaPlaybackProvider.notifier).state = MediaPlaybackModel(
        state: VideoPlayerState.fullScreen,
        playing: playing,
        position: const Duration(minutes: 10),
        duration: const Duration(minutes: 50));
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: RepaintBoundary(
            key: shot,
            child: MaterialApp(
              theme: buildAppTheme(),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const AdaptiveLayout(
                  data: AdaptiveLayoutModel(
                      viewSize: ViewSize.desktop,
                      layoutMode: LayoutMode.single,
                      inputDevice: InputDevice.pointer,
                      platform: TargetPlatform.linux,
                      isDesktop: true,
                      posterDefaults: PosterDefaults(size: 180, ratio: 2 / 3),
                      controller: {},
                      sideBarWidth: 0,
                      topBarHeight: 0,
                      statusBarHeight: 0),
                  child: Scaffold(
                      backgroundColor: Color(0xFF2B4A55),
                      body: DesktopControls())),
            ))));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
  }

  Finder glyph(PlayerGlyph glyph) => find.byWidgetPredicate(
      (widget) => widget is PlayerGlyphIcon && widget.glyph == glyph);

  /// Écrit l'écran dans KINOS_SHOTS quand la variable est posée.
  Future<void> capture(WidgetTester tester, String name) async {
    final folder = Platform.environment['KINOS_SHOTS'];
    if (folder == null) return;
    await tester.runAsync(() async {
      final image = await (shot.currentContext!.findRenderObject()!
              as RenderRepaintBoundary)
          .toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  setUpAll(() async {
    if (Platform.environment['KINOS_SHOTS'] == null) return;
    for (final (family, path) in const [
      ('Inter', 'assets/fonts/inter/Inter-VariableFont_opsz_wght.ttf'),
    ]) {
      final bytes = File(path).readAsBytesSync();
      await (FontLoader(family)
            ..addFont(Future.value(ByteData.sublistView(bytes))))
          .load();
    }
  });

  testWidgets('les sauts rapprochés s’additionnent, au clic et au clavier',
      (tester) async {
    await open(tester);
    await tester.tap(glyph(PlayerGlyph.forward10));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(glyph(PlayerGlyph.forward10));
    await tester.pump(const Duration(milliseconds: 60));
    String? sum() => (tester
            .widget<CustomPaint>(find
                .descendant(
                    of: glyph(PlayerGlyph.forward10),
                    matching: find.byType(CustomPaint))
                .first)
            .painter as PlayerGlyphPainter)
        .text;
    expect(sum(), '20');
    expect(player.seekCalls, hasLength(2));
    await capture(tester, 'lecture');
    await tester.pump(const Duration(seconds: 1));
    expect(sum(), '10');
    await close(tester);
  });

  testWidgets('en pause, le détail vient après un temps', (tester) async {
    await open(tester, playing: false);
    expect(find.textContaining('Deux').hitTestable(), findsNothing);
    double opacity() => tester
        .widgetList<Opacity>(find.ancestor(
            of: find.textContaining('Deux'), matching: find.byType(Opacity)))
        .first
        .opacity;
    expect(opacity(), 0);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 400));
    expect(opacity(), 1);
    await capture(tester, 'pause');
    await close(tester);
  });

  testWidgets('la vitesse se choisit dans les trois points, au clavier aussi',
      (tester) async {
    await open(tester);
    await tester.tap(glyph(PlayerGlyph.more));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await capture(tester, 'plus');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('1,25×'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(playbackRateProvider), 1.25);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.byType(PlayerMoreMenu), findsNothing);
    expect(
        tester.widget<PlayerGlyphIcon>(glyph(PlayerGlyph.more)).label, '1,25×');
    await close(tester);
  });

  testWidgets('Espace tenu : la pastille reste, puis part au relâchement',
      (tester) async {
    await open(tester);
    double opacity() => tester
        .widgetList<Opacity>(find.ancestor(
            of: find.text('2×').last, matching: find.byType(Opacity)))
        .first
        .opacity;
    container.read(videoPlayerSettingsProvider.notifier).state = container
        .read(videoPlayerSettingsProvider)
        .copyWith(enableSpeedBoost: true);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 2500));
    expect(opacity(), 1);
    await capture(tester, 'vitesse');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(container.read(playbackRateProvider), 1);
    expect(opacity(), 0);
    await close(tester);
  });
}
