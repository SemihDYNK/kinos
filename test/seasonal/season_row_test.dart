import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/providers/recommendation_providers.dart';
import 'package:kinos/recommendations/seerr/discovery_cache.dart';
import 'package:kinos/recommendations/seerr/discovery_providers.dart';
import 'package:kinos/seasonal/season.dart';
import 'package:kinos/seasonal/season_requests.dart';
import 'package:kinos/seasonal/season_row.dart';

import '../recommendations/discovery_connection_test.dart' show Profile;

void main() {
  test('un titre demandé quitte la rangée et sa copie sur disque', () async {
    final container = ProviderContainer(overrides: [
      userProvider.overrideWith(Profile.new),
      appDatabaseProvider
          .overrideWith((ref) => AppDatabase(ref, NativeDatabase.memory())),
      unwatchedLibraryProvider.overrideWith((ref) async => []),
      playedItemsProvider.overrideWith((ref) async => []),
    ]);
    addTearDown(container.dispose);
    final db = container.read(appDatabaseProvider);
    addTearDown(db.close);

    const key = 'requests:christmas:fr:https://seerr';
    final cache =
        DiscoveryCache(db, 'season:server:user', const Duration(days: 7));
    const SeasonRequest first =
        (tmdbId: 1, title: 'Un', year: 1990, posterPath: null);
    const SeasonRequest second =
        (tmdbId: 2, title: 'Deux', year: 2003, posterPath: null);
    await cache.write(key, encodeSeasonRequests([first, second]));

    final provider =
        seasonRowProvider((season: Season.christmas, language: 'fr'));
    final row = container.listen(provider, (_, __) {});
    addTearDown(row.close);
    List<int> shown() =>
        [for (final film in row.read().requireValue.requests) film.tmdbId];
    await container.read(provider.future);
    expect(shown(), [1, 2]);

    container
        .read(discoveryRequestedProvider(
                discoveryAccountScope('server', 'user', 'https://seerr'))
            .notifier)
        .state = {'tmdb:movie:1'};
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(shown(), [2]);
    expect(decodeSeasonRequests(await cache.read(key)), [second]);
  });
}
