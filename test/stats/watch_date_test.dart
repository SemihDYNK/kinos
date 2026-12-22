import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:kinos/stats/viewing_backfill.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/stats/viewing_stats.dart';
import 'package:kinos/stats/watch_date/watch_date.dart';
import 'package:kinos/stats/watch_date/watch_date_menu.dart';

ViewingEvent _event(String id, DateTime at,
        {String kind = 'episode',
        DatePrecision precision = DatePrecision.day,
        Set<ViewingSource> sources = const {ViewingSource.jellyfin}}) =>
    ViewingEvent(
        identity: id,
        kind: kind,
        title: id,
        seriesTitle: kind == 'episode' ? 'Série' : null,
        at: at,
        runtimeSeconds: 3000,
        sources: sources,
        precision: precision);

void main() {
  group('spreadDays', () {
    test('spreads episodes in order from the first to the last day', () {
      final days = spreadDays(DateTime(2024, 3, 1), DateTime(2024, 3, 11), 6);
      expect(days.first, DateTime(2024, 3, 1, 12));
      expect(days.last, DateTime(2024, 3, 11, 12));
      expect(days, orderedEquals([...days]..sort()));
      expect(days.map((d) => d.day), [1, 3, 5, 7, 9, 11]);
    });

    test('a single day or a single episode stays on the start', () {
      expect(spreadDays(DateTime(2024, 3, 1), DateTime(2024, 3, 1), 3),
          List.filled(3, DateTime(2024, 3, 1, 12)));
      expect(spreadDays(DateTime(2024, 3, 1), DateTime(2024, 5, 1), 1),
          [DateTime(2024, 3, 1, 12)]);
    });
  });

  group('withMark', () {
    final lastPlayed = DateTime(2019, 1, 1, 12).toUtc();
    final event = _event('jellyfin:1', DateTime(2019, 1, 1, 12));

    test('takes the chosen precision when Jellyfin still has the date', () {
      final marked = withMark(
          event,
          lastPlayed,
          WatchMark(
              sent: DateTime(2019, 1, 1, 12), precision: DatePrecision.year))!;
      expect(marked.precision, DatePrecision.year);
      expect(marked.knowsMonth, isFalse);
      expect(marked.knowsDay, isFalse);
    });

    test('an unknown date keeps the title out of the journal', () {
      expect(
          withMark(event, lastPlayed,
              WatchMark(sent: DateTime(2019, 1, 1, 12), precision: null)),
          isNull);
    });

    test('a later viewing in Jellyfin wins over an old mark', () {
      final later = DateTime(2026, 12, 1, 21).toUtc();
      final kept = withMark(_event('jellyfin:1', DateTime(2026, 12, 1, 21)),
          later, WatchMark(sent: DateTime(2019, 1, 1, 12), precision: null));
      expect(kept, isNotNull);
      expect(kept!.precision, DatePrecision.day);
    });

    test('a server that ignores the date: matched by the one it kept', () {
      final kept = DateTime(2026, 12, 1, 21);
      final mark = WatchMark.fromJson(WatchMark(
              sent: DateTime(2019, 1, 1, 12),
              precision: DatePrecision.year,
              kept: kept)
          .toJson())!;
      expect(mark.matches(kept.toUtc()), isTrue);
      expect(mark.matches(DateTime(2019, 1, 1, 12)), isFalse);
      expect(withMark(_event('jellyfin:1', kept), kept, mark)!.at,
          DateTime(2019, 1, 1, 12));
    });

    test('a mark survives the JSON round trip', () {
      final mark = WatchMark.fromJson(WatchMark(
              sent: DateTime(2020, 5, 1, 12), precision: DatePrecision.month)
          .toJson())!;
      expect(mark.precision, DatePrecision.month);
      expect(mark.sent, DateTime(2020, 5, 1, 12));
      expect(
          WatchMark.fromJson(
                  WatchMark(sent: DateTime(2020), precision: null).toJson())!
              .precision,
          isNull);
    });
  });

  test('a viewing event keeps its precision through JSON and merges finer', () {
    final month = _event('tmdb:movie:1', DateTime(2024, 12, 1, 12),
        kind: 'movie', precision: DatePrecision.month);
    expect(
        ViewingEvent.fromJson(month.toJson())!.precision, DatePrecision.month);
    final day = _event('tmdb:movie:1', DateTime(2024, 12, 1, 20),
        kind: 'movie', sources: const {ViewingSource.kinos});
    final merged = month.merge(day);
    expect(merged.precision, DatePrecision.day);
    expect(merged.at, DateTime(2024, 12, 1, 20));
  });

  test('Letterboxd films leave out their Jellyfin-only viewings', () {
    final jellyfin = [
      _event('tmdb:movie:1', DateTime(2026, 12, 1), kind: 'movie'),
      _event('tmdb:movie:2', DateTime(2026, 12, 1), kind: 'movie'),
    ];
    final letterboxd = [
      _event('tmdb:movie:1', DateTime(2021, 3, 4),
          kind: 'movie', sources: const {ViewingSource.letterboxd}),
    ];
    expect(withoutLetterboxdFilms(jellyfin, letterboxd).map((e) => e.identity),
        ['tmdb:movie:2']);
  });

  group('stats with imprecise dates', () {
    final events = [
      // Une saison « vue en 2019 » : 10 épisodes datés du 1er janvier.
      for (var i = 0; i < 10; i++)
        _event('jellyfin:y$i', DateTime(2019, 1, 1, 12),
            precision: DatePrecision.year),
      // Trois épisodes « vus en mars 2019 ».
      for (var i = 0; i < 3; i++)
        _event('jellyfin:m$i', DateTime(2019, 3, 1, 12),
            precision: DatePrecision.month),
      _event('jellyfin:d', DateTime(2019, 3, 20, 21)),
    ];

    test('a year-only viewing counts in the year, not in its months', () {
      final stats =
          computeStats(events, const {}, const StatsPeriod(year: 2019));
      expect(stats.episodes, 14);
      expect(stats.buckets[0], 0, reason: 'janvier ne reçoit rien');
      expect(stats.buckets[2], 4 * 3000);
      expect(stats.busiestDay?.day, DateTime(2019, 3, 20));
      expect(stats.longestNight, isNull,
          reason: "pas de soirée de 10 épisodes le 1er janvier");
    });

    test('a month period leaves out the year-only viewings', () {
      final january = computeStats(
          events, const {}, const StatsPeriod(year: 2019, month: 1));
      expect(january.episodes, 0);
      final march = computeStats(
          events, const {}, const StatsPeriod(year: 2019, month: 3));
      expect(march.episodes, 4);
      expect(march.buckets[0], 0, reason: 'le 1er mars ne reçoit rien');
      expect(march.buckets[19], 3000);
    });
  });

  group('WatchDateDialog', () {
    setUpAll(() => initializeDateFormatting('fr'));

    // Ouvre la fenêtre ; ce qu'elle renvoie arrive dans [results].
    Future<List<WatchDate?>> open(WidgetTester tester,
        {bool container = false}) async {
      final results = <WatchDate?>[];
      await tester.pumpWidget(MaterialApp(
          home: Builder(
              builder: (context) => TextButton(
                  onPressed: () async => results.add(
                      await showDialog<WatchDate>(
                          context: context,
                          builder: (_) =>
                              WatchDateDialog(container: container))),
                  child: const Text('ouvrir')))));
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      return results;
    }

    testWidgets('a month is picked in the grid, then confirmed',
        (tester) async {
      final results = await open(tester);
      expect(find.text('Période'), findsNothing);
      await tester.tap(find.text('Mois'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('mars'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Valider'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Valider'));
      await tester.pumpAndSettle();
      final month = results.single as WatchInMonth;
      expect((month.year, month.month), (DateTime.now().year - 1, 3));
    });

    testWidgets('a series offers a period; « Je ne sais plus » answers',
        (tester) async {
      final results = await open(tester, container: true);
      expect(find.text('Période'), findsOneWidget);
      await tester.ensureVisible(find.text('Je ne sais plus'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Je ne sais plus'));
      await tester.pumpAndSettle();
      expect(results.single, isA<WatchUnknown>());
    });
  });
}
