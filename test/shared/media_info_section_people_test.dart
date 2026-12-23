import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/localization_delegates.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/models/seerr_credentials_model.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/details_screens/components/media_info_section.dart';
import 'package:kinos/theme/app_theme.dart';

import '../widgets/seerr_discovery_section_test.dart' show account;

class _User extends User {
  _User(this.seerr);
  final bool seerr;
  @override
  AccountModel? build() => seerr
      ? account('a')
      : account('a').copyWith(seerrCredentials: const SeerrCredentialsModel());
}

Future<void> _pump(WidgetTester tester, {required bool seerr}) async {
  await tester.pumpWidget(ProviderScope(
      overrides: [userProvider.overrideWith(() => _User(seerr))],
      child: MaterialApp(
          theme: buildAppTheme(),
          localizationsDelegates: KinosLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
              body: SingleChildScrollView(
                  child: MediaInfoSection(people: [
            Person(id: 'p', name: 'Marlon Brando')
          ], info: const [
            (label: 'Réalisation', value: 'Francis Ford Coppola')
          ], links: {
            'Réalisation': [Person(id: 'd', name: 'Francis Ford Coppola')]
          }, contentPadding: EdgeInsets.zero))))));
  await tester.pumpAndSettle();
}

void main() {
  Finder ring(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(FocusRing));

  testWidgets('with Seerr, people open their page', (tester) async {
    await _pump(tester, seerr: true);
    expect(ring('Marlon Brando'), findsOneWidget);
    expect(ring('Francis Ford Coppola'), findsOneWidget);
  });

  testWidgets('without Seerr, people are shown at the same place, inert',
      (tester) async {
    await _pump(tester, seerr: true);
    final place = tester.getRect(find.text('Marlon Brando'));
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, seerr: false);
    expect(tester.getRect(find.text('Marlon Brando')), place);
    expect(find.text('Francis Ford Coppola'), findsOneWidget);
    expect(find.byType(FocusRing), findsNothing);
  });
}
