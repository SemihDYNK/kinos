import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/letterboxd/home/letterboxd_home_providers.dart';
import 'package:kinos/letterboxd/home/letterboxd_home_sections.dart';
import 'package:kinos/letterboxd/letterboxd_providers.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/providers/connectivity_provider.dart'
    show offlineStateProvider;
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';

import '../../widgets/seerr_discovery_section_test.dart' show TestUser;
import '../../widgets/support/page_shell.dart';
import 'letterboxd_watchlist_screen_test.dart' show entry;

void main() {
  for (final offline in [false, true]) {
    testWidgets('the slot sits under the watchlist, offline=$offline',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = RecordingRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          userProvider.overrideWith(TestUser.new),
          letterboxdScopeProvider.overrideWithValue(null),
          offlineStateProvider.overrideWithValue(offline),
          appDatabaseProvider
              .overrideWith((ref) => AppDatabase(ref, NativeDatabase.memory())),
          letterboxdHomeRowsProvider
              .overrideWith((ref) async => LetterboxdHomeRows(
                    watchlistLibrary: [entry('owned', owned: true)],
                    watchlistRequest: [entry('wanted')],
                    top: [entry('top', owned: true)],
                  )),
        ],
        child: pageShell(
            const Scaffold(
              body: CustomScrollView(slivers: [
                LetterboxdHomeSections(
                  contentPadding: EdgeInsets.zero,
                  belowWatchlist:
                      SliverToBoxAdapter(child: Text('Après un film')),
                ),
              ]),
            ),
            router),
      ));
      await tester.pumpAndSettle();
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      if (offline) {
        expect(find.text('Après un film'), findsOneWidget);
        expect(find.text('Votre watchlist'), findsNothing);
      } else {
        expect(top('Votre watchlist'), lessThan(top('Après un film')));
        expect(top('Watchlist · à demander'), lessThan(top('Après un film')));
        expect(top('Après un film'),
            lessThan(top('Les grands films de Letterboxd')));
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
