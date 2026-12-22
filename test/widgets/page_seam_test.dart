import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/letterboxd/home/letterboxd_home_providers.dart';
import 'package:kinos/providers/connectivity_provider.dart'
    show offlineStateProvider;
import 'package:kinos/providers/dashboard/genre_browse_provider.dart';
import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/seerr/discovery_client.dart';
import 'package:kinos/screens/dashboard/genre_hero.dart';
import 'package:kinos/screens/dashboard/genre_page_screen.dart';
import 'package:kinos/theme/palette_service.dart';
import 'package:kinos/upcoming/entity/entity_providers.dart';
import 'package:kinos/upcoming/entity/entity_screen.dart';
import 'package:kinos/widgets/shared/mesh_spots.dart';

import 'seerr_discovery_section_test.dart' show PendingDetailsRouter, TestUser;
import 'support/home_visual_fixture.dart';
import 'support/page_shell.dart';
import 'support/rest_visual_fixture.dart';

const _size = Size(1440, 901);
const _tint = Color(0xFF4C2326);

/// Les lignes d'un pixel de la page affichée : une rangée qui s'écarte de ses
/// deux voisines, dans le même sens, sur presque toute la largeur lue.
Future<List<String>> _lines(WidgetTester tester, Finder page,
    {double from = .55, double to = .97}) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(page);
  final (bytes, width, height) = (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return (data!.buffer.asUint8List(), image.width, image.height);
  }))!;
  final columns = [
    for (var x = (width * from).round(); x < width * to; x += 7) x
  ];
  int light(int x, int y) {
    final at = (y * width + x) * 4;
    return bytes[at] + bytes[at + 1] + bytes[at + 2];
  }

  return [
    for (var y = 1; y < height - 1; y++)
      for (final sign in const [-1, 1])
        if (columns.where((x) {
              final row = light(x, y);
              return (row - light(x, y - 1)) * sign > 2 &&
                  (row - light(x, y + 1)) * sign > 2;
            }).length >
            columns.length * .8)
          '${sign < 0 ? 'dark' : 'light'} line at $y: '
              '${[
            for (var k = -2; k <= 2; k++)
              if (y + k >= 0 && y + k < height)
                light(columns[columns.length ~/ 2], y + k)
          ]}'
  ];
}

Future<void> _expectSeamless(WidgetTester tester, String name) async {
  final scrollable = tester.state<ScrollableState>(find
      .byWidgetPredicate((w) =>
          w is Scrollable &&
          axisDirectionToAxis(w.axisDirection) == Axis.vertical)
      .first);
  final found = <String>[];
  for (final offset in [0.0, .25, .5, .75, 60.4, 200.5, 330.3]) {
    if (offset > scrollable.position.maxScrollExtent) continue;
    scrollable.position.jumpTo(offset);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    for (final line
        in await _lines(tester, find.byKey(const ValueKey('page')))) {
      found.add('$name, scrolled by $offset: $line');
    }
  }
  expect(found, isEmpty, reason: found.join('\n'));
}

Widget _page(Widget child) =>
    RepaintBoundary(key: const ValueKey('page'), child: child);

void main() {
  setUp(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        const MethodChannel('window_manager'), (_) async => null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => Directory.systemTemp.path);
    messenger.setMockMethodCallHandler(
        const MethodChannel('flutter_keyboard_visibility'), (_) async => null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (_) async => ['wifi']);
    messenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
        (_) async => null);
  });

  Future<void> prepare(WidgetTester tester) async {
    tester.view.physicalSize = _size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final ready = Completer<void>();
      final stream =
          homeArtwork.imageProvider.resolve(const ImageConfiguration());
      stream.addListener(ImageStreamListener((_, __) {
        if (!ready.isCompleted) ready.complete();
      }));
      await ready.future;
    });
  }

  testWidgets('home', (tester) async {
    await prepare(tester);
    final router = PendingDetailsRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(_page(homeVisualFixture(
        viewport: _size, router: router, reducedMotion: true)));
    await tester.pumpAndSettle();
    await _expectSeamless(tester, 'home');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  for (final screen in ['detail', 'movie', 'episode-detail', 'series-detail']) {
    testWidgets(screen, (tester) async {
      await prepare(tester);
      final router = PendingDetailsRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(_page(
          restVisualFixture(screen: screen, viewport: _size, router: router)));
      await tester.pumpAndSettle();
      await _expectSeamless(tester, screen);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  testWidgets('genre page', (tester) async {
    await prepare(tester);
    final router = RecordingRouter();
    addTearDown(router.dispose);
    const scope = (kind: BaseItemKind.movie, libraryId: null);
    await tester.pumpWidget(_page(ProviderScope(
      overrides: [
        userProvider.overrideWith(TestUser.new),
        offlineStateProvider.overrideWith((ref) => false),
        paletteServiceProvider.overrideWithValue(PaletteService(
            InMemoryPaletteCache()..write(homeArtwork.key, _tint.toARGB32()))),
        letterboxdGenreRowsProvider('Animation')
            .overrideWith((ref) async => const LetterboxdHomeRows()),
        genrePageProvider(genrePageKey(scope, ['Animation']))
            .overrideWith((ref) async => (
                  topRated: fixtureMovies(),
                  recent: fixtureMovies(),
                  unvisited: fixtureMovies(),
                  movies: fixtureMovies(),
                  series: fixtureMovies(),
                  decades: {2010: fixtureMovies()},
                )),
      ],
      child: pageShell(
          GenrePageScreen(
              label: 'Animation',
              names: const ['Animation'],
              kind: BaseItemKind.movie,
              image: homeArtwork),
          router),
    )));
    await tester.pumpAndSettle();
    await _expectSeamless(tester, 'genre page');
  });

  testWidgets('studio page', (tester) async {
    await prepare(tester);
    final router = RecordingRouter();
    addTearDown(router.dispose);
    final http = MockClient((request) async => Response(
        jsonEncode(request.url.path.contains('studio/')
            ? {'id': 1, 'name': 'A24'}
            : {
                'totalPages': 1,
                'results': [
                  for (var i = 0; i < 40; i++)
                    {
                      'id': i,
                      'title': 'Film $i',
                      'mediaType': 'movie',
                      'releaseDate': '2020-01-01',
                      'backdropPath': '/m.jpg'
                    }
                ]
              }),
        200));
    await tester.pumpWidget(_page(ProviderScope(
      overrides: [
        userProvider.overrideWith(TestUser.new),
        paletteServiceProvider.overrideWithValue(PaletteService(
            InMemoryPaletteCache()..write('entity:/m.jpg', _tint.toARGB32()))),
        entityClientProvider.overrideWithValue(() => DiscoveryClient(
            baseUrl: Uri.parse('http://seerr.test'),
            headers: const {},
            interval: Duration.zero,
            client: http)),
      ],
      child: pageShell(const EntityScreen(kind: 'company', id: 1), router),
    )));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(
        tester
            .widgetList<GroundFade>(find.byType(GroundFade))
            .map((fade) => fade.ground),
        [_tint],
        reason: 'the tint of the banner has arrived');
    await _expectSeamless(tester, 'studio page');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('mesh', (tester) async {
    await prepare(tester);
    await tester.pumpWidget(_page(Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(
            color: _tint,
            child: SingleChildScrollView(
              child:
                  SizedBox(height: 2000, child: CustomPaint(painter: _Mesh())),
            )))));
    await _expectSeamless(tester, 'mesh');
  });
}

class _Mesh extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) =>
      paintMeshSpots(canvas, Rect.fromLTWH(0, 0, size.width, 600.5), spots: [
        (
          color: const Color(0xCC5AA0E0),
          center: Offset(size.width * .75, 560),
          radius: 700,
          squash: .6
        )
      ], maskStops: const [
        0,
        .3,
        .6,
        1
      ], maskOpacities: const [
        1,
        1,
        .5,
        0
      ]);

  @override
  bool shouldRepaint(_Mesh old) => false;
}
