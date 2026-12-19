import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/screens/shared/kinos_glass_mark.dart';
import 'package:kinos/screens/shared/kinos_icon.dart';
import 'package:kinos/theme/app_theme.dart';

Widget _host(Widget child) => Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: child),
    );

void main() {
  testWidgets('en dessous de 32 px, le K redevient plat', (tester) async {
    await tester.pumpWidget(_host(const KinosGlassMark(size: 24)));
    expect(find.byType(KinosIcon), findsOneWidget);
  });

  testWidgets('à 64 px, le K est en verre et garde sa taille', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_host(const KinosGlassMark(size: 64)));
    expect(find.byType(KinosIcon), findsNothing);
    expect(tester.getSize(find.byType(KinosGlassMark)), const Size(64, 64));
    expect(find.bySemanticsLabel('Kinos'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('le wordmark de verre garde le ratio du wordmark',
      (tester) async {
    await tester.pumpWidget(_host(const KinosGlassWordmark(width: 237.2)));
    final size = tester.getSize(find.byType(KinosGlassWordmark));
    expect(size.width, 237.2);
    expect(size.height, closeTo(237.2 / AppBrand.wordmarkAspectRatio, .01));
  });

  // Aperçu pour les yeux : KINOS_MARK_PNG=chemin.png
  testWidgets('aperçu du K de verre', (tester) async {
    final out = Platform.environment['KINOS_MARK_PNG'];
    if (out == null) return;
    final key = GlobalKey();
    tester.view.physicalSize = const Size(900, 420);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(RepaintBoundary(
      key: key,
      child: Container(
        color: const Color(0xFF0A0A0A),
        padding: const EdgeInsets.all(24),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [
          KinosGlassMark(size: 256),
          SizedBox(width: 24),
          Column(mainAxisAlignment: MainAxisAlignment.end, children: [
            KinosGlassWordmark(width: 400),
            SizedBox(height: 24),
            Row(children: [
              KinosGlassMark(size: 64),
              SizedBox(width: 16),
              KinosGlassMark(size: 32),
            ]),
          ]),
        ]),
      ),
    )));
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(out).writeAsBytes(bytes!.buffer.asUint8List());
    });
  });
}
