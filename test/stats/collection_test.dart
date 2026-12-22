import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:kinos/stats/history/collection_pile.dart';
import 'package:kinos/stats/history/collection_screen.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout.dart';
import 'package:kinos/util/adaptive_layout/adaptive_layout_model.dart';
import 'package:kinos/util/poster_defaults.dart';
import 'package:kinos/stats/history/history_model.dart';
import 'package:kinos/stats/history/history_section.dart' show SeanceTile;
import 'package:kinos/stats/history/seance_cache.dart';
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

  test('une saison fait une pile, la fin de saison devant', () {
    Seance episode(int number, {SeanceSpecial? special}) => Seance(
        event: ViewingEvent(
            identity: 'jellyfin:e$number',
            kind: 'episode',
            title: 'Épisode $number',
            seriesTitle: 'Lanterns',
            season: 1,
            episode: number,
            at: DateTime(2026, 1, number),
            sources: const {ViewingSource.jellyfin}),
        venue: SeanceVenue.home,
        number: 1,
        special: special);

    final film = _seance();
    final cells = collectionPiles([
      episode(5),
      film,
      episode(4, special: SeanceSpecial.seasonFinale),
      episode(3),
    ], (s) => s);
    expect(cells.map((c) => c.length), [3, 1]);
    expect(cells.first.first.special, SeanceSpecial.seasonFinale);
    expect(collectionPileKey(episode(1, special: SeanceSpecial.seriesFinale)),
        isNull);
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

  testWidgets('la pile s\'ouvre sur ses épisodes, Échap la referme',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final events = [
      for (var i = 1; i <= 3; i++)
        ViewingEvent(
            identity: 'letterboxd:e$i',
            kind: 'episode',
            title: 'Épisode $i',
            seriesTitle: 'Lanterns',
            season: 1,
            episode: i,
            at: DateTime(2026, 1, i),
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
    expect(find.text('3 épisodes'), findsOneWidget);
    expect(find.text('3 tickets'), findsOneWidget);

    // Le ticket de devant ouvre la pile.
    final front = tester.widget<SeanceTile>(find.byWidgetPredicate(
        (w) => w is SeanceTile && w.openLabel == 'Ouvrir la pile'));
    front.onOpen();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Lanterns · Saison 1'), findsOneWidget);
    expect(find.text('Épisode 2'), findsOneWidget);
    // La grille reste derrière, sa case vidée.
    expect(find.text('Collection'), findsOneWidget);
    expect(
        tester
            .widget<Visibility>(find
                .ancestor(
                    of: find.text('3 épisodes'),
                    matching: find.byType(Visibility))
                .first)
            .visible,
        isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Lanterns · Saison 1'), findsNothing);
    expect(find.text('3 épisodes'), findsOneWidget);

    // Un clic à côté referme aussi.
    front.onOpen();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(PileSpread), findsOneWidget);
    await tester.tapAt(const Offset(1550, 960));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byType(PileSpread), findsNothing);
    // Le temps de lecture des séances tourne toujours.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('lues par paquets, puis rouvertes depuis le disque sans relire',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = _Store();
    final events = [
      for (var i = 0; i < 100; i++)
        ViewingEvent(
            identity: 'tmdb:movie:${i + 1}',
            kind: 'movie',
            title: 'Film ${i + 1}',
            at: DateTime(2026, 1, 1).add(Duration(days: i)),
            tmdbId: i + 1,
            sources: const {ViewingSource.letterboxd}),
    ];
    Widget page() => ProviderScope(
          key: UniqueKey(),
          overrides: [
            viewingEventsProvider.overrideWith((ref) async => events),
            seanceCacheStoreProvider.overrideWithValue(store),
          ],
          child: const AdaptiveLayout(
              data: _layout, child: MaterialApp(home: CollectionScreen())),
        );

    await tester.pumpWidget(page());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Lecture des séances… 40 / 100'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 750));
    }
    expect(find.text('100 tickets'), findsOneWidget);
    expect(store.entries.length, 100);
    expect(store.writes, 3);

    await tester.pumpWidget(page());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('100 tickets'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 750));
    expect(store.writes, 3);
    await tester.pumpWidget(const SizedBox());
  });
}

class _Store implements SeanceCacheStore {
  final entries = <String, CachedSeance>{};
  var writes = 0;

  @override
  Future<Map<String, CachedSeance>> all() async => {...entries};

  @override
  Future<void> addAll(Map<String, CachedSeance> added) async {
    writes++;
    entries.addAll(added);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
