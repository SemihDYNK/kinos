import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart';
import 'package:kinos/letterboxd/friends/letterboxd_friends_store.dart';
import 'package:kinos/letterboxd/letterboxd_import_dialog.dart';
import 'package:kinos/letterboxd/letterboxd_providers.dart';
import 'package:kinos/onboarding/steps/letterboxd_step.dart';

import 'step_harness.dart';

List<Override> _overrides(LetterboxdFriendsAccount? account) => [
      letterboxdScopeProvider.overrideWith((ref) => null),
      letterboxdFriendsAccountProvider.overrideWith((ref) async => account),
    ];

void main() {
  testWidgets('unlinked: a field that does not steal the focus',
      (tester) async {
    await mountStep(tester, const LetterboxdStep(),
        overrides: _overrides(null));
    expect(tester.widget<TextField>(find.byType(TextField)).autofocus, isFalse);
    await tester.enterText(find.byType(TextField), '!!!');
    await tapOn(tester, find.text('Relier'));
    expect(find.text('Pseudo invalide'), findsOneWidget);
    expect(find.text('Fermer'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('linked: the account, no field', (tester) async {
    await mountStep(tester, const LetterboxdStep(),
        overrides:
            _overrides(const LetterboxdFriendsAccount(username: 'exemple')));
    expect(find.text('Relié à @exemple'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the import opens over the step and closes back to it',
      (tester) async {
    await mountStep(tester, const LetterboxdStep(),
        overrides: _overrides(null));
    await tapOn(tester, find.text('Importer…'));
    expect(find.byType(LetterboxdImportDialog), findsOneWidget);
    Navigator.of(tester.element(find.byType(LetterboxdImportDialog))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(LetterboxdImportDialog), findsNothing);
    expect(find.text('Importer votre historique'), findsOneWidget);
  });
}
