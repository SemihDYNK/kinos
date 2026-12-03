import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/anilist/anilist_account.dart';
import 'package:kinos/anilist/anilist_runtime.dart';
import 'package:kinos/onboarding/steps/anilist_step.dart';
import 'package:kinos/providers/incognito_mode_provider.dart';

import 'step_harness.dart';

List<Override> _overrides(AnilistConnection? account) => [
      anilistConnectionProvider.overrideWith((ref) async => account),
      incognitoProvider.overrideWithValue(false),
      anilistSyncStatusProvider.overrideWith((ref) => null),
    ];

void main() {
  testWidgets('no account: browser flow and a masked token', (tester) async {
    await mountStep(tester, const AnilistStep(), overrides: _overrides(null));
    expect(
        tester.widget<TextField>(find.byType(TextField)).obscureText, isTrue);
    expect(find.byType(OutlinedButton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('connected: the name and the sync switch', (tester) async {
    await mountStep(tester, const AnilistStep(),
        overrides: _overrides(const AnilistConnection(
            id: 1, name: 'Viewer', token: 'hidden', enabled: true)));
    expect(find.text('Viewer'), findsOneWidget);
    expect(find.byType(Switch), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('hidden'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
