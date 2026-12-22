import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kinos/letterboxd/letterboxd_matching.dart';
import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/letterboxd/letterboxd_providers.dart';
import 'package:kinos/letterboxd/letterboxd_store.dart';
import 'package:kinos/models/account_model.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/models/syncing/sync_item.dart';
import 'package:kinos/models/syncing/sync_settings_model.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_history.dart';
import 'package:kinos/plex/plex_translator.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/connectivity_provider.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/shared_provider.dart';
import 'package:kinos/providers/sync_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/seerr/discovery_client.dart';
import 'package:kinos/stats/other_servers_backfill.dart';
import 'package:kinos/stats/viewing_backfill.dart';
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/stats/viewing_recorder.dart';
import 'package:kinos/stats/watch_date/watch_date.dart';
import 'package:kinos/stats/watch_date/watch_date_service.dart';

import '../profiles/kinos_profile_test.dart' show TestUser, account;
import 'plex_support.dart';

class _Online extends ConnectivityStatus {
  @override
  ConnectionState build() => ConnectionState.ethernet;
  @override
  Future<void> checkConnectivity({bool immediate = false}) async {}
}

class _Sync extends StateNotifier<SyncSettingsModel> implements SyncNotifier {
  _Sync() : super(SyncSettingsModel());
  @override
  Future<SyncedItem?> getSyncedItem(String? id) async => null;
  @override
  Future<void> updatePlaybackPosition(
      {String? itemId, required Duration position}) async {}
  @override
  Future<void> updatePlayedItem(String? itemId,
      {DateTime? datePlayed,
      required bool played,
      bool responseSuccessful = false}) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _home = account('a', 'moi', url: 'https://a.test');
final _plex = plexAccount();
const _server = 'plex-abc';

class _Accounts implements SharedUtility {
  @override
  Future<List<AccountModel>> getAccounts() async => [_home, _plex];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Search extends LetterboxdResolver {
  _Search(this.found)
      : super(DiscoveryClient(
            baseUrl: Uri.parse('https://seerr.test'), headers: const {}));
  final List<LetterboxdWork> found;
  int asked = 0;
  @override
  Future<List<LetterboxdWork>> searchTitle(String title) async {
    asked++;
    return found;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  late List<PlexJson> library;
  late List<PlexJson> history;
  late List<http.Request> sent;
  late _Search search;
  late bool historyFails;

  DateTime day(int d, [int hour = 21, int minute = 0]) =>
      DateTime(2026, 5, d, hour, minute);
  int stamp(DateTime at) => at.millisecondsSinceEpoch ~/ 1000;

  /// Un film du serveur, vu à ces dates.
  void film(String id, String title, List<DateTime> views,
      {int? tmdb, int year = 2001, String? original}) {
    library.add({
      'ratingKey': id,
      'type': 'movie',
      'title': title,
      'year': year,
      if (original != null) 'originalTitle': original,
      'duration': 6000000,
      if (views.isNotEmpty) 'viewCount': views.length,
      if (views.isNotEmpty) 'lastViewedAt': stamp(views.last),
      if (tmdb != null)
        'Guid': [
          {'id': 'tmdb://$tmdb'}
        ],
    });
    for (final at in views) {
      history.add({
        'ratingKey': id,
        'type': 'movie',
        'title': title,
        'originallyAvailableAt': '$year-02-03',
        'viewedAt': stamp(at),
        'accountID': 42,
      });
    }
  }

  void removed(String title, DateTime at, {int year = 2001}) => history.add({
        'type': 'movie',
        'title': title,
        'originallyAvailableAt': '$year-02-03',
        'viewedAt': stamp(at),
        'accountID': 42,
      });

  Future<void> start({bool plexOpen = true}) async {
    plugIn();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    sent = [];
    final answers = <String, Object>{
      '/accounts': 403,
      '/:/scrobble': (Uri uri) {
        // Plex note toujours l'instant du marquage.
        final item = library
            .firstWhere((i) => i['ratingKey'] == uri.queryParameters['key']);
        item['viewCount'] = 1;
        item['lastViewedAt'] = stamp(day(20));
        history.add({
          'ratingKey': item['ratingKey']!,
          'type': 'movie',
          'title': item['title']!,
          'viewedAt': stamp(day(20)),
          'accountID': 42,
        });
        return <String, Object>{};
      },
      '/status/sessions/history/all': (Uri _) => historyFails
          ? 500
          : <String, Object>{
              'Metadata': [
                ...history
              ]..sort((a, b) => (b['viewedAt'] as int) - (a['viewedAt'] as int))
            },
      '/library/sections/all': {
        'Directory': [
          {'key': '1', 'type': 'movie', 'title': 'Films'},
        ]
      },
      '/library/sections/1/all': (Uri uri) => <String, Object>{
            'Metadata': [
              for (final item in library)
                if (uri.queryParameters['unwatched'] != '0' ||
                    item['viewCount'] != null)
                  item
            ]
          },
      '*': (Uri uri) {
        final ids = uri.pathSegments.last.split(',').toSet();
        return <String, Object>{
          'Metadata': [
            for (final item in library)
              if (ids.contains(item['ratingKey'])) item
          ]
        };
      },
    };
    final api = await plexApi(answers, sent);
    container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      sharedUtilityProvider.overrideWithValue(_Accounts()),
      userProvider.overrideWith(() => TestUser(plexOpen ? _plex : _home)),
      connectivityStatusProvider.overrideWith(_Online.new),
      syncProvider.overrideWith((ref) => _Sync()),
      appDatabaseProvider
          .overrideWith((ref) => AppDatabase(ref, NativeDatabase.memory())),
      openPlexApiProvider.overrideWithValue(plexOpen ? api : null),
      accountApiProvider.overrideWithValue((_) => api),
      plexHistoryClientProvider.overrideWithValue((_) => PlexClient(
          server: () => (url: 'https://loin.test', token: 'jeton'),
          deviceId: 'appareil',
          wait: (_) async {},
          client: fakePlex(answers, sent))),
      plexRemovedClientProvider.overrideWithValue(search),
    ]);
    addTearDown(container.dispose);
    await container
        .read(profilesProvider.notifier)
        .save(KinosProfile.single(_home).copyWith(servers: [
          ProfileServer.of(_home),
          ProfileServer.of(_plex),
        ]));
  }

  setUp(() {
    library = [];
    history = [];
    historyFails = false;
    search = _Search(const []);
  });

  ViewingLogStore log() => container.read(viewingLogStoreProvider)!;
  Future<void> rebuild() => container.read(viewingBackfillProvider).rebuild();
  Future<void> others() =>
      container.read(otherServersBackfillProvider).run(force: true);
  Future<List<(String, DateTime)>> journal() async {
    final events = await log().all();
    return [for (final e in events) (e.title, e.at)]
      ..sort((a, b) => a.$2.compareTo(b.$2));
  }

  Future<void> letterboxd(List<LetterboxdRecord> records) => LetterboxdStore(
          container.read(appDatabaseProvider),
          container.read(letterboxdScopeProvider)!)
      .save(LetterboxdSnapshot(records: records));
  LetterboxdRecord record(String title,
          {int year = 2001,
          List<DateTime> dates = const [],
          int? tmdb,
          List<String> aliases = const []}) =>
      LetterboxdRecord(
          LetterboxdFilm(
              uri: 'https://letterboxd.com/film/${title.hashCode}/',
              title: title,
              year: year,
              viewings: dates),
          work: tmdb == null && aliases.isEmpty
              ? null
              : LetterboxdWork(
                  title: title,
                  year: year,
                  tmdbId: tmdb,
                  // Reconnu dans une bibliothèque, sans TMDB.
                  jellyfinId: tmdb == null ? 'x' : null,
                  aliases: aliases,
                  traits: const []));

  group('les séances de Plex', () {
    test('trois vues : trois séances, la dernière comptée une fois', () async {
      film('10', 'Le Phare', [day(2), day(9), day(16)], tmdb: 1);
      await start();
      await rebuild();
      expect(await journal(),
          [('Le Phare', day(2)), ('Le Phare', day(9)), ('Le Phare', day(16))]);
      final events = await log().all();
      expect({for (final e in events) e.identity}, {'tmdb:movie:1'});
      expect({for (final e in events) e.jellyfinId}, {'10'});
      expect({for (final e in events) e.servers.single}, {_server});
      // Relire ne change rien.
      await rebuild();
      expect(await journal(), hasLength(3));
    });

    test('date corrigée à la main : la dernière bouge, les autres restent',
        () async {
      film('10', 'Le Phare', [day(2), day(16)], tmdb: 1);
      await start();
      await container.read(watchMarkStoreProvider)!.putAll({
        // Plex a noté l'instant du marquage, pas la date choisie.
        '10': WatchMark(
            sent: DateTime(2026, 4, 1, 12),
            precision: DatePrecision.day,
            kept: day(16)),
      }, serverKey: _server);
      await rebuild();
      expect([for (final (_, at) in await journal()) (at.month, at.day)],
          [(4, 1), (5, 2)]);
    });

    test('marqué à une date choisie, puis revu : la date choisie reste',
        () async {
      film('10', 'Le Phare', [day(2), day(16)], tmdb: 1);
      await start();
      await container.read(watchMarkStoreProvider)!.putAll({
        '10': WatchMark(
            sent: DateTime(2020, 4, 1, 12),
            precision: DatePrecision.day,
            kept: day(2)),
      }, serverKey: _server);
      await rebuild();
      expect([for (final (_, at) in await journal()) at],
          [DateTime(2020, 4, 1, 12), day(16)]);
    });

    test('marquer « vu en 2020 » : la séance est en 2020', () async {
      film('10', 'Le Phare', const [], tmdb: 1);
      await start();
      final item = (await container
              .read(jellyApiProvider)
              .usersUserIdItemsItemIdGet(itemId: '10'))
          .body!;
      final data = await container
          .read(watchDateServiceProvider)
          .mark(item, WatchOn(DateTime(2020, 4, 1)));
      expect(data!.played, isTrue);
      await container.read(viewingBackfillProvider).refresh(item);
      expect(await journal(), [('Le Phare', DateTime(2020, 4, 1, 12))]);
      await rebuild();
      expect(await journal(), [('Le Phare', DateTime(2020, 4, 1, 12))]);
    });

    test('démarqué à la main : plus aucune séance', () async {
      film('10', 'Le Phare', [day(2), day(16)], tmdb: 1);
      library.single
        ..remove('viewCount')
        ..remove('lastViewedAt');
      await start();
      await rebuild();
      expect(await journal(), isEmpty);
    });

    test(
        'le même film sur Jellyfin : le même jour une séance, à cinq jours '
        'deux', () async {
      film('10', 'Le Phare', [day(9)], tmdb: 1);
      await start();
      ViewingEvent jellyfin(DateTime at) => ViewingEvent(
          identity: 'tmdb:movie:1',
          kind: 'movie',
          title: 'Le Phare',
          at: at,
          sources: const {ViewingSource.jellyfin},
          servers: const {''},
          jellyfinId: 'x',
          tmdbId: 1);
      await log().add(jellyfin(day(9, 20)));
      await rebuild();
      expect(await journal(), hasLength(1));
      expect((await log().all()).single.servers, {'', _server});
      await log().add(jellyfin(day(14)));
      await rebuild();
      expect(await journal(), hasLength(2));
    });

    test('regardé dans Kinos à 23 h 50, noté par Plex à 0 h 20 : une séance',
        () async {
      film('10', 'Le Phare', [day(1), day(10, 0, 20), day(20)], tmdb: 1);
      await start();
      await log().add(ViewingEvent(
          identity: 'tmdb:movie:1',
          kind: 'movie',
          title: 'Le Phare',
          at: day(9, 23, 50),
          watchedSeconds: 5000,
          sources: const {ViewingSource.kinos},
          servers: const {_server},
          jellyfinId: '10',
          jellyfinServer: _server,
          tmdbId: 1));
      await rebuild();
      expect([for (final (_, at) in await journal()) at],
          [day(1), day(9, 23, 50), day(20)]);
    });

    test('historique en échec : rien n’est retiré du journal', () async {
      film('10', 'Le Phare', [day(2), day(9)], tmdb: 1);
      await start();
      await rebuild();
      historyFails = true;
      await rebuild();
      expect(await journal(), hasLength(2));
    });

    test('marquer un titre garde ses séances d’avant', () async {
      film('10', 'Le Phare', [day(2), day(9)], tmdb: 1);
      film('11', 'Rivage', [day(3)], tmdb: 2);
      await start();
      await rebuild();
      final item = (await container
              .read(jellyApiProvider)
              .usersUserIdItemsItemIdGet(itemId: '10'))
          .body!;
      await container.read(viewingBackfillProvider).refresh(item);
      expect([for (final (title, _) in await journal()) title],
          ['Le Phare', 'Rivage', 'Le Phare']);
    });

    test('un serveur Plex inactif se lit pareil', () async {
      film('10', 'Le Phare', [day(2), day(9)], tmdb: 1);
      removed('Rivage', day(4));
      await start(plexOpen: false);
      await log().add(ViewingEvent(
          identity: 'jellyfin:x',
          kind: 'movie',
          title: 'Ailleurs',
          at: day(1),
          sources: const {ViewingSource.jellyfin},
          servers: const {''},
          jellyfinId: 'x'));
      await others();
      expect([for (final (title, _) in await journal()) title],
          ['Ailleurs', 'Le Phare', 'Rivage', 'Le Phare']);
    });
  });

  group('titres retirés', () {
    test('trouvé sur TMDB, une fois pour toutes', () async {
      search = _Search([
        const LetterboxdWork(title: 'Rivage', year: 2001, tmdbId: 9, traits: [])
      ]);
      removed('Rivage', day(4));
      await start();
      await rebuild();
      await rebuild();
      final event = (await log().all()).single;
      expect((event.identity, event.jellyfinId), ('tmdb:movie:9', null));
      expect(search.asked, 1);
    });

    test('deux films du même nom : gardé, avec son titre seul', () async {
      search = _Search([
        for (final id in [1, 2])
          LetterboxdWork(
              title: 'Rivage', year: 2001, tmdbId: id, traits: const [])
      ]);
      removed('Rivage', day(4));
      await start();
      await rebuild();
      final event = (await log().all()).single;
      expect((event.title, event.tmdbId, event.year), ('Rivage', null, 2001));
      expect(event.localKey, isNull);
    });
  });

  group('le journal Letterboxd l’emporte', () {
    test('vu trois fois sur Plex à d’autres dates : seulement ses dates',
        () async {
      film('10', 'Le Phare', [day(2), day(9), day(16)], tmdb: 1);
      await start();
      await letterboxd([
        record('The Lighthouse', tmdb: 1, dates: [DateTime(2025, 1, 5)])
      ]);
      await rebuild();
      expect(
          [for (final (_, at) in await journal()) at], [DateTime(2025, 1, 5)]);
    });

    test('un titre français, l’autre anglais, sans TMDB d’un côté', () async {
      film('10', 'Le Phare', [day(2)], original: 'The Lighthouse');
      film('11', 'Le Grand Rivage', [day(3)], tmdb: 2);
      removed('Nuit blanche', day(4));
      await start();
      await letterboxd([
        record('The Lighthouse', tmdb: 1, dates: [DateTime(2025, 1, 5)]),
        record('The Great Shore',
            aliases: ['Le Grand Rivage'], dates: [DateTime(2025, 1, 6)]),
        record('Nuit blanche', dates: [DateTime(2025, 1, 7)]),
      ]);
      await rebuild();
      expect(
          [for (final (_, at) in await journal()) at.year], [2025, 2025, 2025]);
    });

    test('à un an près sans TMDB ; deux TMDB différents sont deux films',
        () async {
      film('10', 'Rivage', [day(2)], year: 2001);
      film('11', 'Brume', [day(3)], year: 2001);
      film('12', 'Vertige', [day(4)], tmdb: 5);
      await start();
      await letterboxd([
        record('Rivage', year: 2002, dates: [DateTime(2025, 1, 5)]),
        record('Brume', year: 2004, dates: [DateTime(2025, 1, 6)]),
        record('Vertige', tmdb: 6, dates: [DateTime(2025, 1, 7)]),
      ]);
      await rebuild();
      expect([
        for (final (title, at) in await journal()) (title, at.year)
      ], [
        ('Rivage', 2025),
        ('Brume', 2025),
        ('Vertige', 2025),
        ('Brume', 2026),
        ('Vertige', 2026),
      ]);
    });

    test('coché vu sans date : la séance de Plex est gardée', () async {
      film('10', 'Le Phare', [day(2)], tmdb: 1);
      await start();
      await letterboxd([record('Le Phare', tmdb: 1)]);
      await rebuild();
      expect(await journal(), [('Le Phare', day(2))]);
    });

    test('importé avant ou après Plex : le même journal', () async {
      film('10', 'Le Phare', [day(2)], original: 'The Lighthouse');
      film('11', 'Brume', [day(3), day(8)]);
      final records = [
        record('The Lighthouse', tmdb: 1, dates: [DateTime(2025, 1, 5)])
      ];
      final results = <List<(String, DateTime)>>[];
      for (final before in [true, false]) {
        // Plex est inactif : son relevé dort dans le journal quand
        // l'import arrive.
        await start(plexOpen: false);
        if (before) await letterboxd(records);
        await others();
        if (!before) await letterboxd(records);
        final snapshot = LetterboxdSnapshot(records: records);
        await log().replaceServer('',
            before: await log().all(),
            jellyfin: const [],
            letterboxd: letterboxdViewings(snapshot),
            snapshot: snapshot);
        results.add(await journal());
      }
      expect(results.first, results.last);
      expect([for (final (title, _) in results.first) title],
          ['The Lighthouse', 'Brume', 'Brume']);
    });
  });
}
