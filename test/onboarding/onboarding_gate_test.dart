import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/onboarding/onboarding_gate.dart';
import 'package:kinos/onboarding/onboarding_store.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/shared/startup_home.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/seerr_discovery_section_test.dart' show account;

class _User extends User {
  @override
  AccountModel? build() => account('a');
  void change(String? id) => state = id == null ? null : account(id);
}

void main() {
  bool due({
    bool loggedIn = true,
    bool seen = false,
    bool pageReady = true,
    StartupCurtainPhase curtain = StartupCurtainPhase.none,
    bool offline = false,
    bool locked = false,
    bool newWindow = false,
    bool onDashboard = true,
  }) =>
      shouldShowOnboarding(
          loggedIn: loggedIn,
          seen: seen,
          pageReady: pageReady,
          curtain: curtain,
          offline: offline,
          locked: locked,
          newWindow: newWindow,
          onDashboard: onDashboard);

  test('shown only when every condition holds', () {
    expect(due(), isTrue);
    expect(due(loggedIn: false), isFalse);
    expect(due(seen: true), isFalse);
    expect(due(pageReady: false), isFalse);
    expect(due(curtain: StartupCurtainPhase.covering), isFalse);
    expect(due(curtain: StartupCurtainPhase.opening), isFalse);
    expect(due(offline: true), isFalse);
    expect(due(locked: true), isFalse);
    expect(due(newWindow: true), isFalse);
    expect(due(onDashboard: false), isFalse);
  });

  late ProviderContainer container;
  late SharedPreferences preferences;
  late int opened;
  late bool result;

  Future<void> mount(WidgetTester tester,
      {bool onDashboard = true, Map<String, Object> values = const {}}) async {
    SharedPreferences.setMockInitialValues(values);
    preferences = await SharedPreferences.getInstance();
    container = ProviderContainer(overrides: [
      userProvider.overrideWith(_User.new),
      sharedPreferencesProvider.overrideWithValue(preferences),
      offlineStateProvider.overrideWithValue(false),
      startupPageReadyProvider.overrideWith((ref) => true),
    ]);
    addTearDown(container.dispose);
    opened = 0;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: OnboardingGate(
          onDashboard: onDashboard,
          open: (_) async {
            opened++;
            return result;
          },
          child: const Text('accueil'),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  bool seen(String user) => OnboardingStore(preferences).seen('server', user);

  testWidgets('opens once and marks the profile seen', (tester) async {
    result = true;
    await mount(tester);
    expect(opened, 1);
    expect(seen('a'), isTrue);
    (container.read(userProvider.notifier) as _User).change('a');
    await tester.pumpAndSettle();
    expect(opened, 1);
  });

  testWidgets('another unseen profile gets it too', (tester) async {
    result = true;
    await mount(tester);
    (container.read(userProvider.notifier) as _User).change('b');
    await tester.pumpAndSettle();
    expect(opened, 2);
    expect(seen('b'), isTrue);
  });

  testWidgets('closed by a profile change: not marked, offered again',
      (tester) async {
    result = false;
    await mount(tester);
    expect(seen('a'), isFalse);
    (container.read(userProvider.notifier) as _User).change(null);
    await tester.pumpAndSettle();
    (container.read(userProvider.notifier) as _User).change('a');
    await tester.pumpAndSettle();
    expect(opened, 2);
  });

  testWidgets('stays closed away from the home page or when seen',
      (tester) async {
    result = true;
    await mount(tester, onDashboard: false);
    expect(opened, 0);
    await mount(tester, values: {OnboardingStore.key('server', 'a'): true});
    expect(opened, 0);
  });

  testWidgets('replaying from the settings marks it seen', (tester) async {
    result = true;
    await mount(tester, onDashboard: false);
    late WidgetRef ref;
    late BuildContext context;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: Consumer(builder: (c, r, _) {
        context = c;
        ref = r;
        return const SizedBox();
      })),
    ));
    await replayOnboarding(context, ref, open: (_) async => true);
    expect(seen('a'), isTrue);
  });

  testWidgets('does not open over a page pushed above the home',
      (tester) async {
    result = true;
    await mount(tester, values: {OnboardingStore.key('server', 'a'): true});
    Navigator.of(tester.element(find.text('accueil')))
        .push(MaterialPageRoute<void>(builder: (_) => const Text('lecture')));
    await tester.pumpAndSettle();
    (container.read(userProvider.notifier) as _User).change('b');
    await tester.pumpAndSettle();
    expect(opened, 0);
    Navigator.of(tester.element(find.text('lecture'))).pop();
    await tester.pumpAndSettle();
    expect(opened, 1);
  });
}
