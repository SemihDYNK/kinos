import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/arr/providers/arr_providers.dart';
import 'package:kinos/arr/screens/arr_settings_screen.dart';
import 'package:kinos/onboarding/steps/arr_step.dart';

import '../widgets/side_navigation_style_test.dart' show FakeArrStore;
import 'step_harness.dart';

void main() {
  final overrides = [
    arrCredentialsStoreProvider.overrideWithValue(const FakeArrStore()),
  ];

  testWidgets('two prefilled cards side by side, no qBittorrent',
      (tester) async {
    await mountStep(tester, const ArrStep(), overrides: overrides);
    final cards = find.byType(ArrServiceSettingsCard);
    expect(cards, findsNWidgets(2));
    expect(tester.getTopLeft(cards.first).dy, tester.getTopLeft(cards.last).dy);
    expect(find.text('https://radarr'), findsOneWidget);
    expect(find.textContaining('qBittorrent'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow: one column, no overflow', (tester) async {
    await mountStep(
        tester,
        const Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: 520, child: ArrStep())),
        overrides: overrides);
    final cards = find.byType(ArrServiceSettingsCard);
    expect(tester.getTopLeft(cards.first).dx, tester.getTopLeft(cards.last).dx);
    expect(tester.takeException(), isNull);
  });
}
