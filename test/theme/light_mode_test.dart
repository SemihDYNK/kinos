import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/services/startup_session.dart';
import 'package:kinos/theme/light_mode.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/scroll_glass.dart';

void main() {
  test('chaque palier reprend ce que coupe le précédent', () {
    expect(LightMode.off.calmImages, isFalse);
    expect(LightMode.off.flatGlass, isFalse);
    expect(LightMode.medium.calmImages, isTrue);
    expect(LightMode.medium.serverPreviewOnly, isTrue);
    expect(LightMode.medium.flatGlass, isFalse);
    expect(LightMode.medium.fastScaling, isFalse);
    expect(LightMode.strong.calmImages, isTrue);
    expect(LightMode.strong.serverPreviewOnly, isTrue);
    expect(LightMode.strong.flatGlass, isTrue);
    expect(LightMode.strong.fastScaling, isTrue);
  });

  test("l'intro suit le palier", () {
    for (final mode in StartupIntroMode.values) {
      expect(lightIntroMode(mode, LightMode.off), mode);
      expect(lightIntroMode(mode, LightMode.strong), StartupIntroMode.legacy);
    }
    expect(lightIntroMode(StartupIntroMode.full, LightMode.medium),
        StartupIntroMode.quick);
    expect(lightIntroMode(StartupIntroMode.auto, LightMode.medium),
        StartupIntroMode.quick);
    expect(lightIntroMode(StartupIntroMode.legacy, LightMode.medium),
        StartupIntroMode.legacy);
  });

  Widget scoped(LightMode mode, Widget child) => MaterialApp(
      home: LightModeScope(mode: mode, child: Center(child: child)));

  testWidgets('le verre perd son flou au palier fort seulement',
      (tester) async {
    for (final (mode, blurred) in const [
      (LightMode.off, true),
      (LightMode.medium, true),
      (LightMode.strong, false),
    ]) {
      await tester.pumpWidget(scoped(
          mode,
          const FrostedSurface(
              child: SizedBox(width: 100, height: 40, child: Text('Menu')))));
      expect(
          find.byType(BackdropFilter), blurred ? findsOneWidget : findsNothing,
          reason: '$mode');
      expect(find.text('Menu'), findsOneWidget);

      await tester.pumpWidget(scoped(
          mode,
          const BareGlass(
              amount: 1,
              borderRadius: BorderRadius.zero,
              child: SizedBox(width: 100, height: 40))));
      expect(
          find.byType(BackdropFilter), blurred ? findsOneWidget : findsNothing,
          reason: 'BareGlass $mode');
    }
  });
}
