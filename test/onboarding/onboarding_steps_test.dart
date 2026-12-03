import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/anilist/anilist_runtime.dart';
import 'package:kinos/arr/providers/arr_providers.dart';
import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart';
import 'package:kinos/onboarding/onboarding_status.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/onboarding/onboarding_steps.dart';
import 'package:kinos/onboarding/onboarding_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/seerr_discovery_section_test.dart' show TestUser;
import '../widgets/side_navigation_style_test.dart' show FakeArrStore;

void main() {
  test('an admin gets the eight steps in order', () {
    expect(onboardingSteps(isAdmin: true), OnboardingStep.values);
    expect(OnboardingStep.values.length, 8);
  });

  test('a plain profile has no arr step', () {
    final steps = onboardingSteps(isAdmin: false);
    expect(steps, isNot(contains(OnboardingStep.arr)));
    expect(steps.length, 7);
  });

  test('a skipped service is not checked', () {
    expect(
        onboardingChecked(OnboardingStep.seerr,
            visited: {OnboardingStep.seerr}, configured: {}),
        isFalse);
    expect(
        onboardingChecked(OnboardingStep.seerr,
            visited: {}, configured: {OnboardingStep.seerr}),
        isTrue);
  });

  test('a passed non-service step is checked', () {
    expect(
        onboardingChecked(OnboardingStep.appearance,
            visited: {OnboardingStep.appearance}, configured: {}),
        isTrue);
    expect(
        onboardingChecked(OnboardingStep.appearance,
            visited: {}, configured: {}),
        isFalse);
  });

  test('seen is per profile', () async {
    SharedPreferences.setMockInitialValues({});
    final store = OnboardingStore(await SharedPreferences.getInstance());
    expect(OnboardingStore.key('s', 'u'), 'onboarding:v1:s:u');
    expect(store.seen('s', 'u'), isFalse);
    await store.markSeen('s', 'u');
    expect(store.seen('s', 'u'), isTrue);
    expect(store.seen('s', 'v'), isFalse);
    expect(store.seen('t', 'u'), isFalse);
  });

  test('configured services', () async {
    final container = ProviderContainer(overrides: [
      userProvider.overrideWith(TestUser.new),
      arrCredentialsStoreProvider.overrideWithValue(const FakeArrStore()),
      letterboxdFriendsAccountProvider.overrideWith((ref) async => null),
      anilistConnectionProvider.overrideWith((ref) async => throw 'offline'),
    ]);
    addTearDown(container.dispose);
    final sub = container.listen(onboardingConfiguredProvider, (_, __) {});
    await Future<void>.delayed(Duration.zero);
    expect(sub.read(), {OnboardingStep.seerr, OnboardingStep.arr});
  });
}
