import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/onboarding/intro_preview.dart';
import 'package:kinos/screens/shared/classic/startup_curtain.dart' as classic;
import 'package:kinos/screens/shared/startup_curtain.dart';
import 'package:kinos/services/startup_session.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/update_intro/update_intro.dart';
import 'package:kinos/update_intro/update_intro_films.dart';

void main() {
  // Le temps des tests avance par grands sauts : sans plafond par image.
  setUp(() {
    for (final set in [
      () => StartupCurtain.frameCap = null,
      () => StartupCurtain.settleMax = Duration.zero,
      () => classic.StartupCurtain.frameCap = null,
      () => classic.StartupCurtain.settleMax = Duration.zero,
    ]) {
      set();
    }
  });
  tearDown(() {
    StartupCurtain.frameCap = AppDurations.startupFrameCap;
    StartupCurtain.settleMax = AppDurations.startupSettleMax;
    classic.StartupCurtain.frameCap = AppDurations.startupFrameCap;
    classic.StartupCurtain.settleMax = AppDurations.startupSettleMax;
  });

  late BuildContext context;
  Future<void> mount(WidgetTester tester) => tester.pumpWidget(ProviderScope(
          overrides: [
            updateIntroFilmsProvider
                .overrideWith((ref, brief) async => UpdateIntroFilms.none),
          ],
          child: MaterialApp(home: Builder(builder: (c) {
            context = c;
            return const Scaffold(body: Text('dessous'));
          }))));

  // Le trait d'attente et l'aurore tournent sans fin : pas de pumpAndSettle.
  Future<void> playOut(WidgetTester tester) async {
    bool playing() => find
        .byWidgetPredicate(
            (w) => w is StartupCurtain || w is classic.StartupCurtain)
        .evaluate()
        .isNotEmpty;
    for (var i = 0; i < 40 && playing(); i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    // Les sons et le trait d'attente finissent leurs minuteries.
    await tester.pump(AppDurations.startupLoadTimeout);
  }

  Future<void> show(StartupIntroStyle style, void Function() done,
          {bool brief = false}) =>
      showIntroPreview(context, style: style, sound: false, brief: brief)
          .then((_) => done());

  testWidgets('plays the intro then leaves the screen', (tester) async {
    await mount(tester);
    var done = false;
    show(StartupIntroStyle.aurora, () => done = true);
    await tester.pump();
    expect(find.byType(classic.StartupCurtain), findsOneWidget);
    await playOut(tester);
    expect(find.byType(classic.StartupCurtain), findsNothing);
    expect(done, isTrue);
    expect(find.text('dessous'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a second call while playing does nothing', (tester) async {
    await mount(tester);
    show(StartupIntroStyle.aurora, () {});
    show(StartupIntroStyle.aurora, () {});
    await tester.pump();
    expect(find.byType(classic.StartupCurtain), findsOneWidget);
    await playOut(tester);
    expect(find.byType(classic.StartupCurtain), findsNothing);
  });

  testWidgets('keys and clicks never reach the page below', (tester) async {
    var escapes = 0, clicks = 0;
    await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => escapes++
      },
      child: Builder(builder: (c) {
        context = c;
        return Scaffold(
            body: TextButton(
                autofocus: true,
                onPressed: () => clicks++,
                child: const Text('dessous')));
      }),
    ))));
    await tester.pump();
    show(StartupIntroStyle.aurora, () {});
    await tester.pump();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.tapAt(tester.getCenter(find.text('dessous')));
    await tester.pump();
    expect(escapes, 0);
    expect(clicks, 0);
    await playOut(tester);
    expect(tester.takeException(), isNull);
  });

  for (final brief in [true, false]) {
    testWidgets('the 1.0 style plays its ${brief ? 'short' : 'full'} version',
        (tester) async {
      UpdateIntro.frameCap = null;
      addTearDown(() => UpdateIntro.frameCap = AppUpdateIntro.frameCap);
      await mount(tester);
      var done = false;
      show(StartupIntroStyle.films, () => done = true, brief: brief);
      await tester.pump();
      expect(tester.widget<UpdateIntro>(find.byType(UpdateIntro)).brief, brief);
      for (var i = 0; i < 300 && !done; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(done, isTrue);
      expect(find.byType(UpdateIntro), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
