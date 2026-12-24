import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/providers/session_info_provider.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/models/items/chapters_model.dart';
import 'package:kinos/models/items/media_segments_model.dart';
import 'package:kinos/models/media_playback_model.dart';
import 'package:kinos/models/playback/direct_playback_model.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/playback/subtitle_auto_sync.dart';
import 'package:kinos/playback/subtitle_delay.dart';
import 'package:kinos/providers/pip_provider.dart';
import 'package:kinos/providers/settings/subtitle_settings_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/providers/settings/video_player_settings_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/video_player_provider.dart';
import 'package:kinos/screens/video_player/components/player_glyphs.dart';
import 'package:kinos/screens/video_player/components/player_more_menu.dart';
import 'package:kinos/screens/video_player/components/video_progress_bar.dart';
import 'package:kinos/screens/video_player/video_player_controls.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/bitrate_helper.dart';
import 'package:kinos/util/poster_defaults.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

import '../../playback/series_track_preferences_test.dart' show sub;
import '../../playback/subtitle_align_test.dart' show film, variant;
import '../../playback/subtitle_auto_sync_test.dart' show playingWith, srt;
import '../../support/fake_base_player.dart';
import 'player_next_notice_test.dart' show item;

class _Wakelock extends WakelockPlusPlatformInterface {
  @override
  Future<void> toggle({required bool enable}) async {}
  @override
  Future<bool> get enabled async => false;
}

class _NoUser extends User {
  @override
  AccountModel? build() => null;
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
      userProvider.overrideWith(_NoUser.new),
      subtitleFileLoaderProvider.overrideWithValue((url) async =>
          srt(variant(film(1), offset: url == 'shown' ? 2500 : 0))),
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
    for (final (family, path) in [
      ('Inter', 'assets/fonts/inter/Inter-VariableFont_opsz_wght.ttf'),
      (
        'MaterialIcons',
        '${Platform.environment['FLUTTER_ROOT'] ?? '.fvm/flutter_sdk'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'
      ),
    ]) {
      final bytes = File(path).readAsBytesSync();
      await (FontLoader(family)
            ..addFont(Future.value(ByteData.sublistView(bytes))))
          .load();
    }
  });

  testWidgets('un saut avant la première image part de la reprise',
      (tester) async {
    await open(tester);
    await container.read(videoPlayerProvider).loadVideo(
        container.read(playBackModel)!, const Duration(minutes: 40), false);
    container.read(mediaPlaybackProvider.notifier).update(
        (s) => s.copyWith(position: Duration.zero, duration: Duration.zero));
    await tester.pump();
    await tester.tap(glyph(PlayerGlyph.forward10));
    await tester.pump(const Duration(milliseconds: 60));
    expect(player.seekCalls, [const Duration(minutes: 40, seconds: 10)]);
    await tester.pump(const Duration(seconds: 1));
    await close(tester);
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

  testWidgets('fermé Espace tenu, le lecteur rend la vitesse et se libère',
      (tester) async {
    await open(tester);
    container.read(videoPlayerSettingsProvider.notifier).state = container
        .read(videoPlayerSettingsProvider)
        .copyWith(enableSpeedBoost: true);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 250));
    expect(container.read(playbackRateProvider), 2);
    await close(tester);
    expect(player.setSpeedCalls.last, 1);
    expect(container.read(playbackRateProvider), 1);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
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
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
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

  testWidgets('Espace tenu : « 2× » sur la barre seule, puis plus rien',
      (tester) async {
    await open(tester);
    double shown(Finder of) => tester
        .widgetList<Opacity>(
            find.ancestor(of: of, matching: find.byType(Opacity)))
        .fold(1.0, (value, opacity) => value * opacity.opacity);
    final bar = find.byType(VideoProgressBar);
    final play = glyph(PlayerGlyph.play);
    container.read(videoPlayerSettingsProvider.notifier).state = container
        .read(videoPlayerSettingsProvider)
        .copyWith(enableSpeedBoost: true);
    await tester.pump();
    final place = tester.getRect(bar);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(container.read(playbackRateProvider), 2);
    expect(find.descendant(of: bar, matching: find.text('2×')), findsOneWidget);
    expect((shown(bar), shown(play)), (1, 0));
    expect(tester.getRect(bar), place);
    await capture(tester, 'vitesse');

    // La barre s'en va, l'accélération reste.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 500));
    expect(shown(bar), 0);
    expect(container.read(playbackRateProvider), 2);

    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(container.read(playbackRateProvider), 1);
    expect(shown(bar), 0);
    expect(player.seekCalls, isEmpty);
    await close(tester);
  });

  Future<void> openSubtitles(WidgetTester tester) async {
    await open(tester);
    container.read(playBackModel.notifier).state = playingWith([
      sub(4, 'eng').copyWith(url: () => 'english'),
      sub(9, 'fre').copyWith(isExternal: true, url: () => 'shown'),
    ]);
    await tester.pump();
    await tester.tap(glyph(PlayerGlyph.subtitles));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await capture(tester, 'sous-titres-pistes');
    await tester.tap(find.text('Régler les sous-titres'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Duration delay() => container.read(subtitleDelayProvider).delay;

  testWidgets('le calage se règle sur place, à la souris', (tester) async {
    await openSubtitles(tester);
    await capture(tester, 'sous-titres-reglages');
    await tester.tap(find.byTooltip('Plus tôt'));
    await tester.pump();
    expect(delay(), const Duration(milliseconds: -50));
    expect(find.text('0,05 s plus tôt'), findsOneWidget);

    // Tenu, il continue ; relâché, il s'arrête.
    final hold =
        await tester.startGesture(tester.getCenter(find.byTooltip('Plus tard')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    await hold.up();
    final held = delay();
    expect(held, greaterThan(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(seconds: 1));
    expect(delay(), held);

    await tester.tap(find.text('Annuler le calage'));
    await tester.pump();
    expect(container.read(subtitleDelayProvider), subtitleTimingZero);
    await close(tester);
  });

  testWidgets('tout le réglage se fait au clavier, sans avancer le film',
      (tester) async {
    await openSubtitles(tester);
    Future<void> press(LogicalKeyboardKey key, [int times = 1]) async {
      for (var i = 0; i < times; i++) {
        await tester.sendKeyEvent(key);
        await tester.pump();
      }
    }

    // Calage automatique (déjà en surbrillance), à l'oreille, décalage.
    await press(LogicalKeyboardKey.arrowDown, 2);
    await press(LogicalKeyboardKey.arrowRight, 3);
    expect(delay(), const Duration(milliseconds: 150));
    await press(LogicalKeyboardKey.arrowLeft, 4);
    expect(delay(), const Duration(milliseconds: -50));
    expect(player.seekCalls, isEmpty);

    final size = container.read(subtitleSettingsProvider).fontSize;
    await press(LogicalKeyboardKey.arrowDown, 2);
    await press(LogicalKeyboardKey.arrowRight, 2);
    expect(container.read(subtitleSettingsProvider).fontSize, size + 2);

    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.enter);
    expect(container.read(subtitleDelayProvider), subtitleTimingZero);

    // « Annuler » est éteint : la flèche saute par-dessus.
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowRight);
    expect(delay(), const Duration(milliseconds: 50));

    await press(LogicalKeyboardKey.arrowUp, 2);
    await tester.runAsync(() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.textContaining('Comparaison en cours'), findsOneWidget);
      while (container.read(subtitleAutoSyncProvider).status ==
          SubtitleAutoSyncStatus.working) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(delay().inMilliseconds, closeTo(-2500, 20));
    expect(find.textContaining('plus tôt, d’après'), findsOneWidget);
    await capture(tester, 'sous-titres-recales');
    await close(tester);
  });

  testWidgets('style, recherche et informations sont des pages du menu',
      (tester) async {
    await openSubtitles(tester);
    Future<void> press(LogicalKeyboardKey key, [int times = 1]) async {
      for (var i = 0; i < times; i++) {
        await tester.sendKeyEvent(key);
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 400));
    }

    await tester.tap(find.text('Style et couleurs'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await capture(tester, 'sous-titres-style');
    await press(LogicalKeyboardKey.arrowRight);
    expect(container.read(subtitleSettingsProvider).color, Colors.yellow);
    await press(LogicalKeyboardKey.arrowLeft, 2);
    expect(container.read(subtitleSettingsProvider).color, Colors.black);
    await tester.tap(find.text('Rétablir le style d’origine'));
    expect(container.read(subtitleSettingsProvider).color, Colors.white);

    // Au retour, la ligne quittée est retrouvée : Entrée y revient.
    await tester.tap(find.text('Style et couleurs'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Hauteur'), findsOneWidget);
    await press(LogicalKeyboardKey.enter);
    expect(find.text('Graisse'), findsOneWidget);
    await press(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(glyph(PlayerGlyph.more));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Informations de lecture'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Lecture'), findsOneWidget);
    await capture(tester, 'informations');
    // Les demandes de suivi de la session s'arrêtent avec le menu.
    container.invalidate(sessionInfoProvider);
    await close(tester);
  });

  testWidgets('deux repères recalent à l’oreille', (tester) async {
    await openSubtitles(tester);
    await tester.tap(find.text('Recaler à l’oreille'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await capture(tester, 'sous-titres-oreille');
    final states = container.read(videoPlayerProvider);
    player.emit(states.lastState!.update(position: const Duration(seconds: 10)));
    await tester.pump();
    await tester.tap(find.text('Je l’entends'));
    await tester.pump();
    expect(delay(), Duration.zero);
    expect(find.textContaining('quand elle s’affiche'), findsOneWidget);
    player.emit(states.lastState!.update(position: const Duration(seconds: 12)));
    await tester.pump();
    await tester.tap(find.text('Je la lis'));
    await tester.pump();
    expect(delay(), const Duration(seconds: -2));
    expect(find.text('C’est recalé : 2 s plus tôt.'), findsOneWidget);
    await close(tester);
  });

  testWidgets('une petite fenêtre défile sans déborder', (tester) async {
    await openSubtitles(tester);
    tester.view.physicalSize = const Size(1100, 620);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    for (var i = 0; i < 9; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.pump();
    }
    await capture(tester, 'sous-titres-petit');
    expect(find.text('Style et couleurs').hitTestable(), findsOneWidget);
    await close(tester);
  });
}
