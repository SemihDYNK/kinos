import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/util/bounded_image.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ui.Image> decode(ImageProvider provider) async {
    final stream = provider.resolve(ImageConfiguration.empty);
    ui.Image? image;
    Object? error;
    stream.addListener(ImageStreamListener((info, _) => image = info.image,
        onError: (e, _) => error = e));
    while (image == null && error == null) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    if (error != null) throw error!;
    return image!;
  }

  Future<String> picture(Directory dir, int width, int height) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const Color(0xFF336699), BlendMode.src);
    final image = await recorder.endRecording().toImage(width, height);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('${dir.path}/$width.png')
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
    return file.path;
  }

  testWidgets('une grande image est décodée à la taille utile', (tester) async {
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('kinos-image');
      final large = ImageData(path: await picture(dir, 4000, 2250), key: 'a');
      final small = ImageData(path: await picture(dir, 400, 600), key: 'b');

      final screen = await decode(large.imageProvider);
      expect(screen.width, BoundedImage.screenSide.clamp(0, 4000));
      final tile = await decode(large.tile.imageProvider);
      expect((tile.width, tile.height), (960, 540));
      // Jamais agrandie.
      expect((await decode(small.tile.imageProvider)).width, 400);
      expect((await decode(large.fullImageProvider)).width, 4000);
      // Réduire une image déjà bornée ne décode qu'une fois.
      final thumb =
          await decode(BoundedImage.resized(large.imageProvider, width: 100));
      expect(thumb.width, 100);
      await dir.delete(recursive: true);
    });
  });

  test('la tuile, son halo et l\'envol partagent la même image', () {
    final a = ImageData(path: '/x.jpg', key: 'x');
    final b = ImageData(path: '/x.jpg', key: 'x');
    expect(a.tile.imageProvider, b.tile.imageProvider);
    expect(a.tile.imageProvider.hashCode, b.tile.imageProvider.hashCode);
    expect(a.tile.tile, same(a.tile));
    expect(a.tile.imageProvider, isNot(a.imageProvider));
  });

  test('le fond tiré au hasard reste le même, sans mélanger la liste', () {
    final backdrops = [
      for (var i = 0; i < 6; i++) ImageData(path: '/$i.jpg', key: '$i')
    ];
    final images = ImagesData(backDrop: [...backdrops]);
    final first = images.randomBackDrop;
    for (var i = 0; i < 20; i++) {
      expect(images.randomBackDrop, same(first));
    }
    expect(images.backDrop, backdrops);
    expect(images.wide, same(backdrops.first));
  });
}
