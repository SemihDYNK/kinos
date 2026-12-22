import 'package:flutter/material.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/recommendations/adapters/justification_label.dart';
import 'package:kinos/screens/dashboard/thread_model.dart';
import 'package:kinos/screens/dashboard/thread_section.dart' show threadDay;
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/theme/palette_service.dart';
import 'package:kinos/upcoming/upcoming_models.dart';
import 'package:kinos/widgets/navigation_scaffold/components/side_navigation_bar.dart'
    show brandColors;

ViewingEvent film(int id, DateTime at,
        {DatePrecision precision = DatePrecision.day}) =>
    ViewingEvent(
        identity: 'tmdb:movie:$id',
        kind: 'movie',
        title: 'Film $id',
        at: at,
        precision: precision);

ViewingEvent episode(int number, DateTime at) => ViewingEvent(
    identity: 'e$number',
    kind: 'episode',
    title: 'É$number',
    seriesTitle: 'The Office',
    season: 1,
    episode: number,
    at: at);

UpcomingEntry entry(int id, DateTime? at, {bool followed = true}) =>
    UpcomingEntry(
        type: 'movie',
        id: id,
        title: 'Sortie $id',
        release: UpcomingRelease.theatrical,
        date: at,
        reasons: followed ? const ['A24'] : const []);

void main() {
  final day = DateTime(2026, 12, 20);
  test('episodes of one series on one day are one tile, undated ones are out',
      () {
    final past = threadPast([
      film(1, day.add(const Duration(hours: 22))),
      episode(3, day.add(const Duration(hours: 20))),
      episode(4, day.add(const Duration(hours: 21))),
      episode(2, day.subtract(const Duration(days: 1))),
      film(2, DateTime(2026, 11), precision: DatePrecision.month),
    ], {
      'tmdb:movie:1': KinosRating(9, at: day, source: RatingSource.kinos)
    });
    expect([for (final p in past) (p.event.identity, p.count)],
        [('e2', 1), ('e4', 2), ('tmdb:movie:1', 1)]);
    expect(past.last.rating, 9);
  });

  test('twenty at most, the latest ones, oldest first', () {
    final past = threadPast(
        [for (var i = 0; i < 30; i++) film(i, day.subtract(Duration(days: i)))],
        const {});
    expect(past.length, threadLimit);
    expect(past.last.event.identity, 'tmdb:movie:0');
    expect(past.first.event.identity, 'tmdb:movie:19');
    expect(threadPast(const [], const {}), isEmpty);
  });

  test('only followed titles still to come', () {
    final now = day.add(const Duration(hours: 15));
    final next = threadNext([
      entry(1, day.add(const Duration(days: 9))),
      entry(2, day),
      entry(3, day.subtract(const Duration(days: 1))),
      entry(4, null),
      entry(5, day.add(const Duration(days: 2)), followed: false),
    ], now);
    expect([for (final e in next) e.id], [2, 1]);
  });

  test('days read plainly', () async {
    await initializeDateFormatting('fr');
    String shown(DateTime at) => threadDay(at, day, 'fr');
    expect(shown(DateTime(2026, 12, 19, 23)), 'Hier');
    expect(shown(DateTime(2026, 12, 21)), 'Demain');
    expect(shown(DateTime(2026, 12, 14)), 'lun. 14 déc.');
    expect(shown(DateTime(2025, 12, 14)), '14 déc. 2025');
  });

  test('the row title tells the rating from 4 out of 5', () {
    expect(seedRowTitle('Collateral', rating: 10),
        'Après Collateral, noté 5 sur 5');
    expect(seedRowTitle('Heat', rating: 9), 'Après Heat, noté 4,5 sur 5');
    expect(seedRowTitle('Heat', rating: 7), 'Car vous avez aimé Heat');
    expect(seedRowTitle('Heat'), 'Car vous avez aimé Heat');
  });

  test('the logo stays readable in any film colour', () {
    for (final tint in const [
      Color(0xFF0A1A4A),
      Color(0xFF4A0A0A),
      Color(0xFF3A3A0A),
      Color(0xFF2A0A3A),
    ]) {
      final colors = brandColors(tint, null);
      for (final color in [colors.top, colors.bottom]) {
        expect(contrastRatio(color, AppNavigation.brandGround),
            greaterThanOrEqualTo(AppNavigation.brandContrast));
      }
    }
  });
}
