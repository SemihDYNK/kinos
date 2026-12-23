import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/update_intro/update_intro.dart';
import 'package:kinos/update_intro/update_intro_films.dart';

class _Cues implements UpdateIntroCues {
  final calls = <String>[];
  @override
  void note(int index) => calls.add('note $index');
  @override
  void rise(Duration length) => calls.add('rise');
  @override
  void hush() => calls.add('hush');
  @override
  void impact() => calls.add('impact');
  @override
  void skip() => calls.add('skip');
}

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  setUp(() => UpdateIntro.frameCap = null);
  tearDown(() => UpdateIntro.frameCap = AppUpdateIntro.frameCap);

  final three = UpdateIntroFilms(films: [
    for (var i = 0; i < 3; i++)
      IntroFilm('Film $i',
          at: DateTime(2020, 1, 13 + i), color: const Color(0xFF885533))
  ]);
  final many = UpdateIntroFilms(films: [
    for (var i = 0; i < 519; i++)
      IntroFilm('Film $i',
          at: DateTime(2020).add(Duration(days: i)),
          color: const Color(0xFF336688))
  ]);

  var opened = 0, done = 0, below = 0, keysBelow = 0;

  Future<void> mount(WidgetTester tester, Future<UpdateIntroFilms> films,
      {_Cues? cues,
      Future<UpdateIntroCues?>? later,
      bool reduced = false}) async {
    opened = done = below = keysBelow = 0;
    var shown = true;
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: StatefulBuilder(
                builder: (context, set) => Stack(children: [
                      Focus(
                          autofocus: true,
                          onKeyEvent: (_, __) {
                            keysBelow++;
                            return KeyEventResult.handled;
                          },
                          child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => below++,
                              child: const SizedBox.expand(
                                  child: Text('accueil')))),
                      if (shown)
                        Positioned.fill(
                            child: UpdateIntro(
                          films: films,
                          tint: const Color(0xFF3B1F55),
                          cues: later ??
                              (cues == null ? null : Future.value(cues)),
                          onOpening: () => opened++,
                          onDone: () {
                            done++;
                            set(() => shown = false);
                          },
                        )),
                    ])))));
    await tester.pump();
  }

  Future<void> run(WidgetTester tester, double seconds) async {
    for (var t = 0.0; t < seconds && done == 0; t += .1) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  for (final (name, films) in [
    ('a full journal', many),
    ('three films', three),
    ('nothing at all', UpdateIntroFilms.none),
  ]) {
    testWidgets('$name: starts at once, then opens the home once',
        (tester) async {
      final cues = _Cues();
      await mount(tester, Future.value(films), cues: cues);
      await run(tester, .3);
      expect(cues.calls, ['note 0'],
          reason: 'la première ligne, tout de suite');
      expect(opened, 0);
      await run(tester, 40);
      expect((opened, done), (1, 1));
      expect(find.byType(UpdateIntro), findsNothing);
      expect(cues.calls.first, 'note 0');
      expect(cues.calls.toSet(), hasLength(cues.calls.length),
          reason: 'chaque son une seule fois');
      expect(cues.calls.where((c) => !c.startsWith('note')),
          ['rise', 'hush', 'impact']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the first line waits for its sound, but not for ever',
      (tester) async {
    final cues = _Cues(), slow = Completer<UpdateIntroCues?>();
    await mount(tester, Future.value(three), later: slow.future);
    await run(tester, 1);
    slow.complete(cues);
    await run(tester, .3);
    expect(cues.calls, ['note 0']);
    await tester.pumpWidget(const SizedBox());

    await mount(tester, Future.value(three),
        later: Completer<UpdateIntroCues?>().future);
    await run(tester, 40);
    expect((opened, done), (1, 1));
  });

  testWidgets('a click skips everything', (tester) async {
    final cues = _Cues();
    await mount(tester, Future.value(three), cues: cues);
    await run(tester, 2);
    await tester.tapAt(const Offset(200, 200));
    await tester.pump();
    expect(opened, 1);
    await tester.pump(AppUpdateIntro.skipFade * 2);
    await tester.pump();
    expect(done, 1);
    expect(below, 0);
    expect(cues.calls.last, 'skip');
    await tester.pump(const Duration(seconds: 1));
    expect(done, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a key skips it, never reaches the home, then returns to it',
      (tester) async {
    await mount(tester, Future.value(three));
    await run(tester, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(keysBelow, 0);
    await tester.pump();
    await tester.pump(AppUpdateIntro.skipFade * 2);
    await tester.pump();
    expect(done, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(keysBelow, greaterThan(0));
  });

  testWidgets('never waits long for a journal that does not come',
      (tester) async {
    final never = Completer<UpdateIntroFilms>();
    await mount(tester, never.future);
    await tester.pump(AppUpdateIntro.filmsBudget);
    await run(tester, 40);
    expect(done, 1);
    never.complete(three);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a journal in error still opens the home', (tester) async {
    final failed = Completer<UpdateIntroFilms>();
    await mount(tester, failed.future);
    failed.future.ignore();
    failed.completeError(StateError('disque'));
    await tester.pump();
    await run(tester, 40);
    expect(done, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion shows the word briefly, in silence',
      (tester) async {
    final cues = _Cues();
    await mount(tester, Future.value(many), cues: cues, reduced: true);
    await tester.pump();
    await run(tester, 4);
    expect((opened, done), (1, 1));
    expect(cues.calls, isEmpty);
  });

  testWidgets('a machine that cannot keep up goes straight to the impact',
      (tester) async {
    UpdateIntro.frameCap = AppUpdateIntro.frameCap;
    final cues = _Cues();
    await mount(tester, Future.value(many), cues: cues);
    await tester.pump();
    var spent = 0;
    while (done == 0 && spent < 60) {
      await tester.pump(const Duration(milliseconds: 250));
      spent++;
    }
    expect((opened, done), (1, 1));
    expect(spent * .25, lessThan(7));
    expect(cues.calls, ['note 0', 'hush', 'impact']);
  });

  group('the short one, at each start', () {
    late StateSetter set;
    var ready = false, shown = true;

    Future<void> start(WidgetTester tester, {_Cues? cues}) async {
      opened = done = 0;
      ready = false;
      shown = true;
      await tester
          .pumpWidget(MaterialApp(home: StatefulBuilder(builder: (context, s) {
        set = s;
        return Stack(children: [
          const Text('accueil'),
          if (shown)
            Positioned.fill(
                child: UpdateIntro(
              brief: true,
              ready: ready,
              films: Future.value(many),
              tint: null,
              cues: Future.value(cues),
              onOpening: () => opened++,
              onDone: () {
                done++;
                set(() => shown = false);
              },
            )),
        ]);
      })));
      await tester.pump();
    }

    testWidgets('stays on the word until the home is there', (tester) async {
      final cues = _Cues();
      await start(tester, cues: cues);
      await run(tester, 12);
      expect((opened, done), (0, 0));
      expect(cues.calls.where((c) => !c.startsWith('note')),
          ['rise', 'hush', 'impact']);
      set(() => ready = true);
      await run(tester, 3);
      expect((opened, done), (1, 1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a home that never comes does not trap anyone', (tester) async {
      await start(tester);
      await run(tester, AppDurations.startupLoadTimeout.inSeconds * 2 + 15);
      expect((opened, done), (1, 1));
    });

    testWidgets('the key that launched Kinos does not skip it', (tester) async {
      final cues = _Cues();
      await start(tester, cues: cues);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await run(tester, 5);
      expect(opened, 0);
      expect(cues.calls, isNot(contains('skip')));
      expect(cues.calls, contains('rise'));
      set(() => ready = true);
      await run(tester, 6);
      expect((opened, done), (1, 1));
    });

    testWidgets('skipped too early, it opens as soon as it can',
        (tester) async {
      final cues = _Cues();
      await start(tester, cues: cues);
      await run(tester, 2);
      await tester.tapAt(const Offset(200, 200));
      await run(tester, 3);
      expect((opened, done), (0, 0));
      expect(cues.calls.last, 'skip');
      set(() => ready = true);
      await run(tester, 2);
      expect((opened, done), (1, 1));
      expect(cues.calls.where((c) => c == 'skip'), hasLength(1));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('one hiccup changes nothing', (tester) async {
    UpdateIntro.frameCap = AppUpdateIntro.frameCap;
    await mount(tester, Future.value(many));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    for (var i = 0; i < 400; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(opened, 0);
    await tester.tapAt(const Offset(200, 200));
    await tester.pump();
    await tester.pump(AppUpdateIntro.skipFade * 2);
    await tester.pump();
    expect(done, 1);
  });
}
