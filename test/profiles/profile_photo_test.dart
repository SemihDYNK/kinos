import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/localization_delegates.dart';
import 'package:kinos/profiles/profile_photo.dart';
import 'package:kinos/profiles/profile_photo_dialog.dart';
import 'package:kinos/theme/app_theme.dart';

void main() {
  test('le carré retenu reste dans l\'image', () {
    expect(profileCrop(800, 400, 1, 0, 0), (left: 0.0, top: 0.0, side: 400.0));
    expect(profileCrop(800, 400, 2, 800, 400),
        (left: 600.0, top: 200.0, side: 200.0));
  });

  test('la photo découpée est un carré JPEG d\'au plus 512', () {
    final source = img.encodePng(img.Image(width: 1200, height: 900));
    expect(readImageSize(source), (width: 1200, height: 900));
    final jpeg =
        cropProfilePhoto((bytes: source, left: 150.0, top: 0.0, side: 900.0));
    final result = img.decodeJpg(jpeg)!;
    expect((result.width, result.height), (512, 512));
  });

  testWidgets('le recadrage tient dans une petite fenêtre et suit le clavier',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final source = img.encodePng(img.Image(width: 64, height: 32));
    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(),
      localizationsDelegates: KinosLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Center(
          child: ProfilePhotoCropper(bytes: source, width: 64, height: 32),
        ),
      ),
    ));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
