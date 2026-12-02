import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kinos/letterboxd/friends/letterboxd_friends_parser.dart';
import 'package:kinos/letterboxd/letterboxd_providers.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/stats/stats_screen.dart'
    show statsPersonProvider, statsPortraitProvider;
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/stats/wrapped/film_facts.dart';
import 'package:kinos/stats/wrapped/wrapped_data.dart';
import 'package:kinos/stats/wrapped/wrapped_media.dart';
import 'package:kinos/stats/wrapped/wrapped_motion.dart';
import 'package:kinos/stats/wrapped/wikiquote.dart';
import 'package:kinos/stats/wrapped/wrapped_audio.dart';
import 'package:kinos/stats/wrapped/wrapped_canvas.dart';
import 'package:kinos/stats/wrapped/wrapped_export.dart';
import 'package:kinos/stats/wrapped/wrapped_providers.dart';
import 'package:kinos/stats/wrapped/wrapped_quotes.dart';
import 'package:kinos/stats/wrapped/wrapped_screen.dart';
import 'package:kinos/stats/wrapped/wrapped_slides.dart';
import 'package:kinos/theme/app_theme.dart';

const year = 2026;

ViewingEvent film(int n, DateTime at,
        {String genre = 'Thriller', String director = 'Akira Kurosawa'}) =>
    ViewingEvent(
        identity: 'tmdb:movie:$n',
        kind: 'movie',
        title: 'Film $n',
        at: at,
        runtimeSeconds: 6000,
        sources: n == 3
            ? const {ViewingSource.letterboxd}
            : const {ViewingSource.kinos},
        jellyfinId: n == 3 ? null : 'j$n',
        tmdbId: n,
        year: 1950 + n * 5,
        genres: [genre],
        directors: [director],
        cast: const ['Toshiro Mifune']);

ViewingEvent episode(String series, int n, DateTime at) => ViewingEvent(
    identity: 'jellyfin:$series$n',
    kind: 'episode',
    title: 'Épisode $n',
    seriesTitle: series,
    at: at,
    runtimeSeconds: 2400,
    jellyfinId: '$series$n',
    genres: const ['Drame']);

final episodes = [
  for (var n = 1; n <= 4; n++)
    episode('Severance', n, DateTime(year, 2, 8, 20 + n)),
  episode('Andor', 1, DateTime(year, 3, 1)),
];

final events = [
  for (var n = 1; n <= 12; n++)
    film(n, DateTime(year, n <= 6 ? 7 : n - 6, n <= 6 ? 10 + n : 3),
        genre: n.isEven ? 'Drame' : 'Thriller'),
  ...episodes,
];

final ratings = {
  for (var n = 1; n <= 12; n++)
    'tmdb:movie:$n': KinosRating(n == 2 ? 2 : 6 + n % 5,
        at: DateTime(year), source: RatingSource.kinos),
};

WrappedData data() => computeWrapped(events, ratings, year, facts: {
      2: const FilmFacts(publicRating: 8.4, votes: 4000),
    }, friends: {
      'two': [
        (friend: const LetterboxdFriend(username: 'a', name: 'Aya'), rating: 9),
        (
          friend: const LetterboxdFriend(username: 'b', name: 'Ben'),
          rating: 10
        ),
      ],
    }, slugs: {
      'tmdb:movie:2': 'two'
    });

void main() {
  setUpAll(() => initializeDateFormatting('fr'));

  test('the Wrapped of the current year opens on 24 December', () {
    expect(wrappedAvailable(2026, now: DateTime(2026, 11, 22)), isFalse);
    expect(wrappedAvailable(2026, now: DateTime(2026, 12, 23)), isFalse);
    expect(wrappedAvailable(2026, now: DateTime(2026, 12, 24)), isTrue);
    expect(wrappedAvailable(2025, now: DateTime(2026, 3, 1)), isTrue);
  });

  testWidgets('every slide plays, from the opening to the recap',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final wrapped = data();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        letterboxdScopeProvider.overrideWith((ref) => null),
        kinosRatingStoreProvider.overrideWith((ref) => null),
        statsPortraitProvider.overrideWith((ref, name) async => null),
        wrappedDataProvider(year).overrideWith((ref) async => wrapped),
        wrappedArtProvider(year).overrideWith((ref) async => const {}),
        wrappedTintsProvider(year)
            .overrideWith((ref) => Stream.value(const {})),
        wrappedSoundProvider.overrideWith((ref) => false),
        wrappedQuoteProvider.overrideWith((ref, key) async => key
                .startsWith('director')
            ? const WrappedQuote('Je rêve pour gagner ma vie.', language: 'fr')
            : const WrappedQuote("The name's Bond. James Bond.",
                language: 'en', film: 'Casino Royale', role: 'James Bond')),
      ],
      child: MaterialApp(
          theme: buildAppTheme(), home: const YearWrappedScreen(year: year)),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Votre année'), findsOneWidget);
    // Manuel par défaut : la diapo reste après son mouvement.
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('Votre année'), findsOneWidget);
    // Espace lance la lecture automatique : la diapo finie passe aussitôt.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('ACTE I'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(seconds: 3));

    final seen = <String>{};
    for (var i = 0; i < 30; i++) {
      // Jusqu'à la fin de la diapo : tous ses textes sont posés.
      await tester.pump(const Duration(seconds: 7));
      await tester.pump(const Duration(seconds: 7));
      for (final label in [
        'ACTE I',
        'HEURES DEVANT L\'ÉCRAN',
        'Vos réalisateurs',
        'VOS AMIS NE SONT PAS D\'ACCORD',
        'À CONTRE-COURANT',
        'VOTRE VOYAGE DANS LE TEMPS',
        'HORS DE CHEZ VOUS',
        'VOS SÉRIES',
        'VOTRE PROFIL DE SPECTATEUR',
        'VOTRE FILM DE L\'ANNÉE',
        'SÉRIE DE L\'ANNÉE',
      ]) {
        if (find.text(label).evaluate().isNotEmpty) seen.add(label);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(seconds: 2));
    }
    expect(tester.takeException(), isNull);
    expect(seen.length, 11, reason: 'seen: $seen');
  });

  testWidgets('the aura holds outside any slide clock', (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: const WrappedAura(tint: AppColors.heroFallback)));
    // Le grain se charge en arrière-plan, puis se peint.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a year of series only still plays', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final wrapped = computeWrapped(episodes, const {}, year);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        letterboxdScopeProvider.overrideWith((ref) => null),
        kinosRatingStoreProvider.overrideWith((ref) => null),
        statsPortraitProvider.overrideWith((ref, name) async => null),
        wrappedDataProvider(year).overrideWith((ref) async => wrapped),
        wrappedArtProvider(year).overrideWith((ref) async => const {}),
        wrappedTintsProvider(year)
            .overrideWith((ref) => Stream.value(const {})),
        wrappedSoundProvider.overrideWith((ref) => false),
      ],
      child: MaterialApp(
          theme: buildAppTheme(), home: const YearWrappedScreen(year: year)),
    ));
    var series = false;
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(seconds: 6));
      series |= find.text('VOS SÉRIES').evaluate().isNotEmpty;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(seconds: 2));
    }
    expect(tester.takeException(), isNull);
    expect(series, isTrue);
  });

  testWidgets('the stories and the slides export as PNG', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        letterboxdScopeProvider.overrideWith((ref) => null),
        kinosRatingStoreProvider.overrideWith((ref) => null),
        statsPortraitProvider.overrideWith((ref, name) async => null),
        // Pas de réseau en test : ni Wikiquote, ni recherche de personnes.
        wrappedQuoteProvider.overrideWith((ref, key) async => null),
        statsPersonProvider.overrideWith((ref, name) async => null),
      ],
      child: MaterialApp(
          theme: buildAppTheme(),
          home: Builder(builder: (c) {
            context = c;
            return const SizedBox();
          })),
    ));
    final w = WrappedInputs(
        data: data(), art: const {}, tints: const {}, ratings: ratings);
    final pages = wrappedExportPages(w.withName('Semih'), const [],
        stories: true, screens: false);
    expect(pages.first.file, 'story-1-recap');
    expect(pages.every((p) => p.story), isTrue);
    // Les vraies entrées-sorties passent par runAsync : dans le temps
    // simulé du test, elles ne se terminent jamais.
    final dir =
        (await tester.runAsync(() => Directory.systemTemp.createTemp('w')))!;
    addTearDown(() => dir.deleteSync(recursive: true));
    final files = await tester
        .runAsync(() => exportWrapped(context, dir: dir, pages: pages));
    expect(files!.length, pages.length);
    expect(tester.takeException(), isNull, reason: 'stories');
    expect(files.first.uri.pathSegments.last, 'story-1-recap.png');
    for (final file in files) {
      final codec = await tester.runAsync(
          () async => ui.instantiateImageCodec(await file.readAsBytes()));
      final frame = await tester.runAsync(() => codec!.getNextFrame());
      expect((frame!.image.width, frame.image.height), (1080, 1920),
          reason: file.path);
    }

    // Toutes les diapos s'exportent à l'écran (16:9), dans leur état final.
    final all = wrappedExportPages(w, buildWrappedSlides(w),
        stories: false, screens: true);
    for (final page in all) {
      final out = await tester
          .runAsync(() => exportWrapped(context, dir: dir, pages: [page]));
      expect(tester.takeException(), isNull, reason: page.file);
      final codec = await tester.runAsync(
          () async => ui.instantiateImageCodec(await out!.first.readAsBytes()));
      final frame = await tester.runAsync(() => codec!.getNextFrame());
      expect((frame!.image.width, frame.image.height), (1920, 1080),
          reason: page.file);
    }
  });
}
