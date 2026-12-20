import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:kinos/stats/history/collection_screen.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/poster_defaults.dart';
import 'package:kinos/stats/history/history_model.dart';
import 'package:kinos/stats/history/history_section.dart' show SeanceTile;
import 'package:kinos/stats/stats_screen.dart' show viewingEventsProvider;
import 'package:kinos/stats/viewing_log.dart';

const _layout = AdaptiveLayoutModel(
  viewSize: ViewSize.desktop,
  layoutMode: LayoutMode.single,
  inputDevice: InputDevice.pointer,
  platform: TargetPlatform.linux,
  isDesktop: true,
  posterDefaults: PosterDefaults(size: 150, ratio: 1.5),
  controller: {},
  sideBarWidth: 0,
  topBarHeight: 0,
  statusBarHeight: 0,
);

Seance _seance(
        {SeanceSpecial? special,
        int? rating,
        SeanceVenue venue = SeanceVenue.home}) =>
    Seance(
        event: ViewingEvent(
            identity: 'tmdb:movie:1',
            kind: 'movie',
            title: 'Dune',
            at: DateTime(2026, 1, 1),
            tmdbId: 1,
            sources: const {ViewingSource.letterboxd}),
        venue: venue,
        number: 1,
        special: special,
        rating: rating);

void main() {
  setUpAll(() => initializeDateFormatting('fr'));

  group('rareté', () {
    test('la matière la plus rare d\'abord, le 5/5 devant à matière égale', () {
      final ranks = [
        _seance(special: SeanceSpecial.seriesFinale, rating: 10),
        _seance(special: SeanceSpecial.seriesFinale),
        _seance(special: SeanceSpecial.preview),
        _seance(special: SeanceSpecial.classic),
        _seance(rating: 10),
        _seance(),
      ].map(collectionRank).toList();
      expect(ranks, [...ranks]..sort());
      expect(ranks.toSet().length, ranks.length);
    });

    test('un ticket à matière passe devant un 5/5 sans matière', () {
      expect(collectionRank(_seance(special: SeanceSpecial.classic)),
          lessThan(collectionRank(_seance(rating: 10))));
    });
  });

  test('le lieu filtre', () {
    final cinema = _seance(venue: SeanceVenue.cinema);
    expect(CollectionWhere.all.accepts(cinema), isTrue);
    expect(CollectionWhere.cinema.accepts(cinema), isTrue);
    expect(CollectionWhere.home.accepts(cinema), isFalse);
    expect(CollectionWhere.elsewhere.accepts(cinema), isFalse);
  });

  testWidgets('la page se monte sans journal', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        viewingEventsProvider.overrideWith((ref) async => const []),
      ],
      child: const AdaptiveLayout(
          data: _layout, child: MaterialApp(home: CollectionScreen())),
    ));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Collection'), findsOneWidget);
    expect(find.text('Aucune séance dans le journal.'), findsOneWidget);
  });

  testWidgets('une grille de tickets, des filtres et un tri', (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final events = [
      for (var i = 0; i < 12; i++)
        ViewingEvent(
            identity: 'tmdb:movie:${i + 1}',
            kind: 'movie',
            title: 'Film ${i + 1}',
            at: DateTime(2026, 1, 1 + i),
            tmdbId: i + 1,
            sources: const {ViewingSource.letterboxd}),
    ];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        viewingEventsProvider.overrideWith((ref) async => events),
      ],
      child: const AdaptiveLayout(
          data: _layout, child: MaterialApp(home: CollectionScreen())),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SeanceTile), findsWidgets);
    // De six à huit colonnes sur une fenêtre de 1600 px.
    final lefts = {
      for (final e in find.byType(SeanceTile).evaluate())
        tester.getRect(find.byWidget(e.widget)).left.round()
    };
    expect(lefts.length, inInclusiveRange(6, 8));
    expect(find.text('Plus récents'), findsOneWidget);
    expect(find.text('12 tickets'), findsOneWidget);
  });
}
