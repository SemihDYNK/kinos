import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/onboarding/steps/appearance_step.dart';
import 'package:kinos/providers/dashboard/hero_items_provider.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/theme/palette_service_provider.dart';
import 'package:kinos/services/startup_session.dart';
import 'package:kinos/services/startup_sounds.dart';

import 'step_harness.dart';

void main() {
  final overrides = [heroItemsProvider.overrideWith((ref) async => [])];

  testWidgets('without a library item the step builds and changes nothing',
      (tester) async {
    final container =
        await mountStep(tester, const AppearanceStep(), overrides: overrides);
    expect(tester.takeException(), isNull);
    expect(find.text('Bridée'), findsOneWidget);
    expect(container.read(sharedPreferencesProvider).getKeys(), isEmpty);
  });

  testWidgets('each choice writes its setting', (tester) async {
    final container =
        await mountStep(tester, const AppearanceStep(), overrides: overrides);

    await tapOn(tester, find.text('Vive'));
    expect(container.read(detailTintVividProvider), isTrue);
    expect(
        container.read(sharedPreferencesProvider).getBool(detailTintVividKey),
        isTrue);

    expect(find.text('Galerie de verre'), findsNothing);
    await tapOn(tester, find.text('1.0'));
    expect(container.read(startupIntroStyleProvider), StartupIntroStyle.films);
    await tapOn(tester, find.text('Aurore'));
    expect(container.read(startupIntroStyleProvider), StartupIntroStyle.aurora);

    final sound = container.read(startupSoundProvider);
    await tapOn(tester, find.text("Son de l'intro"));
    expect(container.read(startupSoundProvider), !sound);

    final blur = container.read(clientSettingsProvider).blurUpcomingEpisodes;
    await tapOn(tester, find.text('Épisodes sans spoil'));
    expect(container.read(clientSettingsProvider).blurUpcomingEpisodes, !blur);
    expect(tester.takeException(), isNull);
    // L'écriture des réglages est différée d'une seconde.
    await tester.pump(const Duration(seconds: 2));
  });
}
