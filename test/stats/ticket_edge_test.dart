import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:kinos/stats/history/award_paint.dart';
import 'package:kinos/stats/history/awards.dart';
import 'package:kinos/stats/history/history_model.dart';
import 'package:kinos/stats/history/history_ticket.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/theme/app_theme.dart';

void main() {
  setUpAll(() => initializeDateFormatting('fr'));

  // Une tuile réserve la place de l'anneau de focus : le ticket y est plus
  // petit que prévu, et sa tranche doit en faire tout le tour.
  for (final (special, prize) in [
    (SeanceSpecial.palme, SeancePrize.palme),
    (SeanceSpecial.cesar, SeancePrize.cesar),
  ]) {
    testWidgets('the ${special.name} edge follows the real size of the ticket',
        (tester) async {
      const full =
          Size(AppHistoryLayout.ticketWidth, AppHistoryLayout.ticketHeight);
      const real = Size(AppHistoryLayout.ticketWidth - 8,
          AppHistoryLayout.ticketHeight - 8);
      await tester.pumpWidget(MaterialApp(
        home: Center(
          child: SizedBox.fromSize(
            size: real,
            child: SeanceTicket(
              seance: Seance(
                event: ViewingEvent(
                    identity: 'tmdb:movie:1',
                    kind: 'movie',
                    title: 'Film',
                    at: DateTime(2026, 12, 12),
                    year: 1979,
                    sources: {ViewingSource.kinos}),
                venue: SeanceVenue.home,
                number: 2,
                special: special,
                specialDetail: '1979',
                prizes: [prize],
                awards: '1979',
              ),
              tint: const Color(0xFF803020),
              zones: const [],
              layout: TicketLayout.recto,
              size: full,
            ),
          ),
        ),
      ));
      final path = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((paint) => switch (paint.painter) {
                CrystalEdge(:final path) => path,
                BronzeEdge(:final path) => path,
                _ => null,
              })
          .nonNulls
          .single;
      expect(path.getBounds(), Offset.zero & real);
    });
  }
}
