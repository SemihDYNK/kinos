import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/screens/dashboard/thread_section.dart';
import 'package:kinos/stats/history/history_section.dart';
import 'package:kinos/stats/history/history_ticket.dart';
import 'package:kinos/stats/stats_screen.dart' show viewingEventsProvider;
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/upcoming/upcoming_providers.dart';
import 'package:kinos/widgets/shared/poster_halo.dart';

import '../widgets/seerr_discovery_section_test.dart' show shell, TestUser;

void main() {
  testWidgets('past seances are tickets: they light up, take the arrows, open',
      (tester) async {
    await initializeDateFormatting('fr');
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        appDatabaseProvider
            .overrideWith((ref) => AppDatabase(ref, NativeDatabase.memory())),
        userProvider.overrideWith(TestUser.new),
        upcomingAvailableProvider.overrideWith((ref) => false),
        viewingEventsProvider.overrideWith((ref) async => [
              for (var i = 1; i <= 20; i++)
                ViewingEvent(
                    identity: 'tmdb:movie:$i',
                    kind: 'movie',
                    title: 'Film $i',
                    at: now.subtract(Duration(days: i)))
            ]),
      ],
      child: shell(const ThreadSection(contentPadding: EdgeInsets.all(40))),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Votre fil'), findsOneWidget);
    expect(find.text('Hier'), findsOneWidget);
    // Les plus anciens, loin à gauche, attendent d'approcher.
    final tiles = find.byType(SeanceTile);
    expect(tiles, findsWidgets);
    expect(tiles.evaluate().length, lessThan(20));

    final last = tiles.last;
    bool lit() => PosterActive.of(tester
        .element(find.descendant(of: last, matching: find.byType(PosterHalo))));
    expect(lit(), isFalse);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(last));
    await tester.pump(const Duration(milliseconds: 500));
    expect(lit(), isTrue);
    await mouse.moveTo(Offset.zero);
    await tester.pump(const Duration(milliseconds: 500));
    expect(lit(), isFalse);

    final node = tester.widget<SeanceTile>(last).focusNode!..requestFocus();
    await tester.pump(const Duration(milliseconds: 500));
    expect(node.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(milliseconds: 500));
    expect(node.hasFocus, isFalse);
    expect(
        tester
            .widget<SeanceTile>(tiles.at(tiles.evaluate().length - 2))
            .focusNode!
            .hasFocus,
        isTrue);
    expect(find.byType(SeanceTicket), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
