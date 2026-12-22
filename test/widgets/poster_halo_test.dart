import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/halo_image.dart';
import 'package:kinos/widgets/shared/poster_halo.dart';
import 'package:kinos/widgets/shared/poster_lift_room.dart';

const _tile = Size(154, 231);
final _page = GlobalKey();

/// Une affiche unie, qui n'arrive que quand on le veut.
class _Poster extends ImageProvider<_Poster> {
  _Poster(this.color, {this.gate, this.fails = false});
  final Color color;
  final Completer<void>? gate;
  final bool fails;
  int loads = 0;

  @override
  Future<_Poster> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Poster key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(() async {
        loads++;
        await gate?.future;
        if (fails) throw StateError('illisible');
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawColor(color, BlendMode.src);
        return ImageInfo(image: await recorder.endRecording().toImage(48, 72));
      }());
}

Widget _card(ImageProvider poster, {double? width}) => SizedBox(
    width: width ?? _tile.width,
    height: _tile.height,
    child: FocusRing(
        posterMotion: true,
        onActivate: () {},
        child: PosterHalo(
            poster: poster,
            child: const ColoredBox(
                color: Color(0xFF202020), child: SizedBox.expand()))));

/// Une rangée défilante de l'app : titre, puis tuiles dans leur marge.
Widget _row(List<ImageProvider> posters,
        {double? tileWidth, ScrollController? scroll}) =>
    HaloLayer(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 40, child: Text('Rangée')),
      PosterLiftRoom(
          height: _tile.height,
          builder: (context, room) => SingleChildScrollView(
              controller: scroll,
              scrollDirection: Axis.horizontal,
              padding: room,
              child: Row(spacing: AppSpacing.gridGap, children: [
                for (final poster in posters) _card(poster, width: tileWidth)
              ]))),
    ]));

Widget _grid(List<ImageProvider> posters) => CustomScrollView(slivers: [
      const SliverToBoxAdapter(child: SizedBox(height: 40)),
      HaloLayer.sliver(
          sliver: SliverGrid.count(
              crossAxisCount: 4,
              childAspectRatio: _tile.aspectRatio,
              crossAxisSpacing: AppSpacing.gridGap,
              mainAxisSpacing: AppSpacing.gridGap,
              children: [for (final poster in posters) _card(poster)])),
    ]);

Future<void> _pump(WidgetTester tester, Widget child, {bool reduced = false}) =>
    tester.pumpWidget(RepaintBoundary(
        key: _page,
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(),
            home: MediaQuery(
                data: MediaQueryData(
                    size: const Size(800, 600), disableAnimations: reduced),
                child: Material(
                    color: AppColors.background,
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(100, 100, 100, 0),
                        child: child))))));

/// Laisse les images se peindre pour de vrai, puis les fondus finir.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  }
  await tester.pumpAndSettle();
}

Future<Color Function(double x, double y)> _pixels(WidgetTester tester) async =>
    (await tester.runAsync(() async {
      final boundary =
          _page.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = (await image.toByteData())!;
      final width = image.width, height = image.height;
      image.dispose();
      return (double x, double y) {
        final at = (y.round().clamp(0, height - 1) * width +
                x.round().clamp(0, width - 1)) *
            4;
        return Color.fromARGB(255, data.getUint8(at), data.getUint8(at + 1),
            data.getUint8(at + 2));
      };
    }))!;

int _red(Color color) => (color.r * 255).round();

/// Le plus grand saut entre deux pixels voisins.
int _step(List<Color> line) {
  var step = 0;
  for (var i = 1; i < line.length; i++) {
    step = math.max(step, (_red(line[i]) - _red(line[i - 1])).abs());
  }
  return step;
}

void main() {
  testWidgets('la lumière d’un ticket porte moins loin', (tester) async {
    Future<double> lit(double spread) async {
      final poster = _Poster(const Color(0xFFE02020));
      await _pump(
          tester,
          HaloLayer(
              key: ValueKey(spread),
              child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                      width: _tile.width,
                      height: _tile.height,
                      child: PosterActive(
                          active: true,
                          child: PosterHalo(
                              poster: poster,
                              spread: spread,
                              child: const SizedBox.expand()))))));
      await _settle(tester);
      final rect = tester.getRect(find.byType(PosterHalo));
      final at = await _pixels(tester);
      final base = _red(AppColors.background);
      var far = 0.0;
      for (var d = 0.0; d < 98; d++) {
        if (_red(at(rect.left - d, rect.center.dy)) > base + 12) far = d;
      }
      return far;
    }

    final normal = await lit(1);
    final ticket = await lit(AppHalo.ticketSpread);
    expect(ticket, greaterThan(5));
    expect(ticket, closeTo(normal * AppHalo.ticketSpread, 6));
  });

  late TestGesture mouse;
  Future<void> hover(WidgetTester tester, Offset at) async {
    await mouse.moveTo(at);
    await _settle(tester);
  }

  Future<void> addMouse(WidgetTester tester) async {
    mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(1, 1));
    addTearDown(mouse.removePointer);
  }

  // De nouvelles affiches à chaque test : une image gardée en mémoire par un
  // test précédent appartiendrait à son horloge, arrêtée depuis.
  late List<ImageProvider> reds;
  setUp(() =>
      reds = [for (var i = 0; i < 8; i++) _Poster(const Color(0xFFE02020))]);

  for (final (name, page) in [
    ('défilante', () => _row(reds)),
    ('paysage', () => _row(reds.take(3).toList(), tileWidth: 280)),
    ('en grille', () => _grid(reds)),
  ]) {
    testWidgets('rangée $name : le halo dépasse et s’éteint sans marche',
        (tester) async {
      await _pump(tester, page());
      await addMouse(tester);
      for (final index in [0, 1]) {
        final rect = tester.getRect(find.byType(PosterHalo).at(index));
        await hover(tester, rect.center);
        final at = await _pixels(tester);
        // Au-dessus de la tuile soulevée, dans une colonne sans texte.
        final lifted = tester.getRect(find.byType(PosterHalo).at(index));
        final x = lifted.right - 20;
        final column = [
          for (var d = 6.0; d < AppHalo.reach + 12; d++) at(x, lifted.top - d)
        ];
        expect(_red(column.first), greaterThan(60), reason: 'halo visible');
        expect(_step(column), lessThanOrEqualTo(6));
        expect((_red(column.last) - _red(AppColors.background)).abs(),
            lessThanOrEqualTo(2));
      }
    });
  }

  testWidgets('la lumière part dès le survol, sans recharger l’affiche',
      (tester) async {
    final poster = _Poster(const Color(0xFFE02020));
    await _pump(
        tester,
        HaloLayer(
            child: Align(
                alignment: Alignment.topLeft,
                child: Stack(children: [
                  // L'affiche déjà montrée par la tuile.
                  Offstage(child: Image(image: poster)),
                  _card(poster),
                ]))));
    await _settle(tester);
    expect(poster.loads, 1);
    await addMouse(tester);
    final rect = tester.getRect(find.byType(PosterHalo));
    Future<int> light() async => _red(
        (await _pixels(tester))(rect.left - AppHalo.outset, rect.center.dy));
    final dark = await light();
    await mouse.moveTo(rect.center);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
    }
    final early = await light();
    await tester.pumpAndSettle();
    final full = await light();
    expect(poster.loads, 1);
    expect(early - dark, greaterThan((full - dark) * .4),
        reason: 'à 0,2 s du survol, la lumière se voit déjà');
    expect(early, lessThan(full), reason: 'elle monte encore : pas de saut');
  });

  testWidgets('au bord gauche, la lumière sort de la rangée sans coupe',
      (tester) async {
    await _pump(tester, _row(reds));
    await addMouse(tester);
    final rect = tester.getRect(find.byType(PosterHalo).first);
    await hover(tester, rect.center);
    final at = await _pixels(tester);
    final lifted = tester.getRect(find.byType(PosterHalo).first);
    final line = [
      for (var d = 6.0; d < AppHalo.reach + 8; d++)
        at(lifted.left - d, lifted.center.dy)
    ];
    expect(_red(line.first), greaterThan(60));
    expect(_step(line), lessThanOrEqualTo(6));
  });

  testWidgets(
      'une tuile à moitié sortie n’éclaire que depuis sa partie visible',
      (tester) async {
    final scroll = ScrollController(initialScrollOffset: 100);
    addTearDown(scroll.dispose);
    await _pump(tester, _row(reds, scroll: scroll));
    await addMouse(tester);
    final rect = tester.getRect(find.byType(PosterHalo).first);
    expect(rect.left, lessThan(50));
    await hover(tester, Offset(rect.right - 10, rect.center.dy));
    final at = await _pixels(tester);
    // La rangée commence à x = 100 : bien avant, plus de lumière.
    expect(_red(at(8, rect.center.dy)), lessThan(16));
    expect(_red(at(rect.right - 20, rect.top - 12)), greaterThan(40));
  });

  testWidgets('l’image d’une tuile quittée, arrivée en retard, ne s’allume pas',
      (tester) async {
    final gate = Completer<void>();
    await _pump(
        tester,
        _row([
          _Poster(const Color(0xFFE02020), gate: gate),
          _Poster(const Color(0xFF2020E0)),
        ]));
    await addMouse(tester);
    final first = tester.getRect(find.byType(PosterHalo).first);
    final second = tester.getRect(find.byType(PosterHalo).last);
    await hover(tester, first.center);
    await hover(tester, second.center);
    gate.complete();
    await _settle(tester);
    final at = await _pixels(tester);
    expect(_red(at(first.left + 10, first.top - 20)),
        lessThanOrEqualTo(_red(AppColors.background) + 4));
    expect((at(second.right - 20, second.top - 20).b * 255).round(),
        greaterThan(40));
  });

  testWidgets('affiche illisible ou absente : ni halo ni erreur',
      (tester) async {
    await _pump(
        tester,
        HaloLayer(
            child: Row(children: [
          _card(_Poster(Colors.red, fails: true)),
        ])));
    await addMouse(tester);
    final rect = tester.getRect(find.byType(PosterHalo));
    await hover(tester, rect.center);
    final at = await _pixels(tester);
    expect(at(rect.right - 20, rect.top - 20), AppColors.background);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la tuile voisine reste devant la lumière', (tester) async {
    await _pump(tester, _row(reds));
    await addMouse(tester);
    await hover(tester, tester.getRect(find.byType(PosterHalo).first).center);
    final at = await _pixels(tester);
    final second = tester.getRect(find.byType(PosterHalo).at(1));
    expect(at(second.left + 4, second.center.dy), const Color(0xFF202020));
  });

  testWidgets('animations réduites : allumé sans fondu', (tester) async {
    await _pump(tester, _row(reds), reduced: true);
    await addMouse(tester);
    final rect = tester.getRect(find.byType(PosterHalo).first);
    await hover(tester, rect.center);
    expect(tester.binding.hasScheduledFrame, isFalse);
    final at = await _pixels(tester);
    expect(_red(at(rect.right - 20, rect.top - 10)), greaterThan(60));
  });

  testWidgets('l’image de la lumière est transparente au bord', (tester) async {
    final alphas = await tester.runAsync(() async {
      final image =
          (await haloImageOf(_Poster(const Color(0xFFE02020)), _tile))!;
      final Uint8List data = Uint8List.sublistView((await image.toByteData())!);
      final w = image.width, h = image.height;
      image.dispose();
      return [
        for (var x = 0; x < w; x++) ...[
          data[x * 4 + 3],
          data[((h - 1) * w + x) * 4 + 3]
        ],
        for (var y = 0; y < h; y++) ...[
          data[y * w * 4 + 3],
          data[(y * w + w - 1) * 4 + 3]
        ],
        -data[(h ~/ 2 * w + w ~/ 2) * 4 + 3],
      ];
    });
    expect(alphas!.reduce(math.max), lessThanOrEqualTo(2));
    expect(alphas.last, -255);
  });
}
