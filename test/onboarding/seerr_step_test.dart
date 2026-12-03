import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/seerr_credentials_model.dart';
import 'package:kinos/onboarding/steps/seerr_step.dart';
import 'package:kinos/providers/seerr_user_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/settings/widgets/seerr_connection_dialog.dart';
import 'package:kinos/upcoming/upcoming_providers.dart';

import '../widgets/seerr_discovery_section_test.dart' show account;
import 'step_harness.dart';

class _User extends User {
  _User(this.configured);
  final bool configured;
  @override
  AccountModel? build() => account('a').copyWith(
      seerrCredentials: configured
          ? const SeerrCredentialsModel(
              serverUrl: 'https://seerr', apiKey: 'secret')
          : const SeerrCredentialsModel());
  @override
  void setSeerrServerUrl(String? value) {}
}

List<Override> _overrides({required bool configured}) => [
      userProvider.overrideWith(() => _User(configured)),
      seerrUserProvider.overrideWith(FakeSeerrUser.new),
      upcomingStoreProvider.overrideWith((ref) => null),
    ];

void main() {
  testWidgets('not configured: the connection form, no Prochainement',
      (tester) async {
    await mountStep(tester, const SeerrStep(),
        overrides: _overrides(configured: false));
    expect(find.byType(SeerrConnectionForm), findsOneWidget);
    expect(find.text('Prochainement'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('configured: Prochainement, then its region', (tester) async {
    final container = await mountStep(tester, const SeerrStep(),
        overrides: _overrides(configured: true));
    expect(find.text('Prochainement'), findsOneWidget);
    expect(find.text('Région des sorties'), findsNothing);
    await tapOn(tester, find.text('Prochainement'));
    expect(container.read(upcomingProvider).enabled, isTrue);
    expect(find.text('Région des sorties'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
