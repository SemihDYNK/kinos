import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/anilist/anilist_runtime.dart';
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart' show UserPolicy;
import 'package:kinos/arr/providers/arr_providers.dart';
import 'package:kinos/l10n/generated/app_localizations.dart';
import 'package:kinos/letterboxd/letterboxd_providers.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/onboarding/onboarding_dialog.dart';
import 'package:kinos/onboarding/onboarding_status.dart';
import 'package:kinos/onboarding/onboarding_steps.dart';
import 'package:kinos/onboarding/onboarding_strings.dart';
import 'package:kinos/providers/dashboard/hero_items_provider.dart';
import 'package:kinos/providers/cultures_provider.dart';
import 'package:kinos/providers/incognito_mode_provider.dart';
import 'package:kinos/providers/seerr_user_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/upcoming/upcoming_providers.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/seerr_discovery_section_test.dart' show account;
import '../widgets/side_navigation_style_test.dart' show FakeArrStore;
import 'step_harness.dart' show FakeCultures, FakeSeerrUser, desktopLayout;

/// Un profil administrateur ou non, qui peut changer.
class OnboardingUser extends User {
  OnboardingUser({this.admin = false});
  final bool admin;
  @override
  AccountModel? build() => account('a').copyWith(
      policy: admin
          ? const UserPolicy(
              isAdministrator: true,
              authenticationProviderId: '',
              passwordResetProviderId: '')
          : null);
  void change(String id) => state = account(id);
}

void main() {
  late ProviderContainer container;
  bool? result;

  Future<void> mount(WidgetTester tester,
      {Set<OnboardingStep> configured = const {},
      bool admin = false,
      Size size = const Size(1280, 800)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    container = ProviderContainer(overrides: [
      userProvider.overrideWith(() => OnboardingUser(admin: admin)),
      heroItemsProvider.overrideWith((ref) async => []),
      seerrUserProvider.overrideWith(FakeSeerrUser.new),
      upcomingStoreProvider.overrideWith((ref) => null),
      culturesProvider.overrideWith(FakeCultures.new),
      letterboxdScopeProvider.overrideWith((ref) => null),
      anilistConnectionProvider.overrideWith((ref) async => null),
      incognitoProvider.overrideWithValue(false),
      arrCredentialsStoreProvider
          .overrideWithValue(const FakeArrStore(configured: false)),
      onboardingConfiguredProvider.overrideWith((ref) => configured),
      sharedPreferencesProvider
          .overrideWithValue(await SharedPreferences.getInstance()),
    ]);
    addTearDown(container.dispose);
    result = null;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(),
        // Comme dans l'app : la disposition adaptative couvre aussi les
        // fenêtres.
        builder: (context, child) => AdaptiveLayout(
            data: desktopLayout, child: child ?? const SizedBox.shrink()),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async =>
                        result = await showOnboardingDialog(context),
                    child: const Text('Open')))),
      ),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  Future<void> jump(WidgetTester tester, OnboardingStep step) async {
    final cell = find.byKey(ValueKey('onboarding-rail-${step.name}'));
    await tester.ensureVisible(cell);
    await tester.tap(cell);
    await tester.pumpAndSettle();
  }

  const welcome = 'Réglons Kinos à votre goût';

  testWidgets('Commencer, Retour, Passer, Suivant move between steps',
      (tester) async {
    await mount(tester);
    expect(find.text(welcome), findsOneWidget);
    expect(find.text('Passer'), findsNothing);
    await tap(tester, 'Retour');
    expect(find.text(welcome), findsOneWidget);
    await tap(tester, 'Commencer');
    // Le titre de l'étape et sa cellule dans la liste.
    expect(find.text('Apparence'), findsNWidgets(2));
    await tap(tester, 'Passer');
    expect(find.text('Lecture'), findsNWidgets(2));
    await tap(tester, 'Suivant');
    expect(find.text('Seerr'), findsNWidgets(2));
    await tap(tester, 'Retour');
    expect(find.text('Lecture'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the rail jumps to a step', (tester) async {
    await mount(tester);
    await jump(tester, OnboardingStep.anilist);
    expect(find.text('AniList'), findsNWidgets(2));
  });

  testWidgets('Terminer returns true', (tester) async {
    await mount(tester);
    await jump(tester, OnboardingStep.done);
    await tap(tester, 'Terminer');
    expect(result, isTrue);
  });

  testWidgets('Quitter asks first', (tester) async {
    await mount(tester);
    await tap(tester, 'Quitter le tutoriel');
    expect(find.text('Quitter le tutoriel ?'), findsOneWidget);
    await tap(tester, 'Continuer');
    expect(find.text(welcome), findsOneWidget);
    expect(result, isNull);
    await tap(tester, 'Quitter le tutoriel');
    await tap(tester, 'Quitter');
    expect(result, isTrue);
  });

  testWidgets('Escape asks the same', (tester) async {
    await mount(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Quitter le tutoriel ?'), findsOneWidget);
    expect(result, isNull);
  });

  testWidgets('a profile change closes it with false', (tester) async {
    await mount(tester);
    await tap(tester, 'Quitter le tutoriel');
    (container.read(userProvider.notifier) as OnboardingUser).change('b');
    await tester.pumpAndSettle();
    expect(find.text('Quitter le tutoriel ?'), findsNothing);
    expect(find.text(welcome), findsNothing);
    expect(result, isFalse);
  });

  testWidgets('Enter alone walks the steps, focus staying on Suivant',
      (tester) async {
    await mount(tester);
    // Le focus part sur « Commencer » ; la phrase d'une étape ne se lit que
    // dans son contenu, jamais dans la liste.
    for (final lead in [
      OnboardingStrings.appearanceLead,
      OnboardingStrings.playbackLead,
      OnboardingStrings.seerrLead,
    ]) {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text(lead), findsOneWidget);
    }
    // À gauche de « Suivant » : « Passer ».
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text(OnboardingStrings.seerrLead), findsNothing);
    expect(find.text('Letterboxd'), findsNWidgets(2));
    // Le temps de l'écriture différée des réglages.
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('reaching the last step from Passer keeps a focused button',
      (tester) async {
    await mount(tester);
    await jump(tester, OnboardingStep.anilist);
    await tap(tester, 'Passer');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('no overflow at 900×600', (tester) async {
    await mount(tester, admin: true, size: const Size(900, 600));
    for (final step in onboardingSteps(isAdmin: true)) {
      await jump(tester, step);
      expect(tester.takeException(), isNull, reason: step.name);
    }
  });

  testWidgets('the summary offers Configurer for unconfigured services only',
      (tester) async {
    await mount(tester, configured: {OnboardingStep.seerr});
    await jump(tester, OnboardingStep.done);
    // Letterboxd et AniList ; profil sans droits d'administration.
    expect(find.text('Configurer'), findsNWidgets(2));
    expect(find.text('Actif'), findsOneWidget);
    await tester.tap(find.text('Configurer').first);
    await tester.pumpAndSettle();
    expect(find.text('Letterboxd'), findsNWidgets(2));
  });
}
