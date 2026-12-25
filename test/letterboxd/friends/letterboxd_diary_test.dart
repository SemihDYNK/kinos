import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/letterboxd/friends/letterboxd_diary.dart';
import 'package:kinos/letterboxd/friends/letterboxd_friends_store.dart';
import 'package:kinos/letterboxd/friends/letterboxd_friends_sync.dart';
import 'package:kinos/letterboxd/friends/letterboxd_reviews.dart';
import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/letterboxd/letterboxd_store.dart';
import 'package:kinos/models/syncing/database_item.dart';

// Extrait fidèle au flux RSS de letterboxd.com (novembre 2026).
String item(String guid, String slug, String title, String date,
        {int? tmdb,
        String? rating,
        bool rewatch = false,
        String description = '<p>x</p>'}) =>
    '<item> <title>$title</title> '
    '<link>https://letterboxd.com/me/film/$slug/</link> '
    '<guid isPermaLink="false">$guid</guid> '
    '<letterboxd:watchedDate>$date</letterboxd:watchedDate> '
    '<letterboxd:rewatch>${rewatch ? 'Yes' : 'No'}</letterboxd:rewatch> '
    '<letterboxd:filmTitle>$title</letterboxd:filmTitle> '
    '<letterboxd:filmYear>2025</letterboxd:filmYear> '
    '${rating == null ? '' : '<letterboxd:memberRating>$rating</letterboxd:memberRating> '}'
    '${tmdb == null ? '' : '<tmdb:movieId>$tmdb</tmdb:movieId> '}'
    '<description><![CDATA[ $description ]]></description> </item>';

String feed(List<String> items) =>
    '<?xml version="1.0"?><rss><channel><title>Letterboxd - me</title>'
    '${items.join()}'
    // Une liste publiée : pas une entrée du journal.
    '<item> <title>Ma liste</title> <link>https://letterboxd.com/me/list/x/</link> '
    '<guid isPermaLink="false">letterboxd-list-1</guid> </item>'
    '</channel></rss>';

class FakeLibrary implements LetterboxdDiaryLibrary {
  FakeLibrary(this.library);
  final Map<int, LetterboxdLibraryMovie> library;
  final marked = <(String, DateTime)>[];

  /// Les films que le serveur refuse de marquer.
  final refused = <String>{};

  /// Ceux qu'il n'arrive pas à marquer pour l'instant.
  final failing = <String>{};
  final asked = <String>[];

  @override
  Future<Map<int, LetterboxdLibraryMovie>> movies(Set<int> tmdbIds) async => {
        for (final e in library.entries)
          if (tmdbIds.contains(e.key)) e.key: e.value
      };

  @override
  Future<List<LetterboxdWork>> works(List<String> ids) async => [
        for (final e in library.entries)
          if (ids.contains(e.value.id))
            LetterboxdWork(
                title: 'J${e.key}',
                tmdbId: e.key,
                jellyfinId: e.value.id,
                traits: const [])
      ];

  @override
  Future<void> markPlayed(String id, DateTime watchedOn) async {
    asked.add(id);
    if (refused.contains(id)) throw const LetterboxdFilmRefused();
    if (failing.contains(id)) throw const LetterboxdFilmRefused(again: true);
    marked.add((id, watchedOn));
  }
}

void main() {
  test('parses diary entries and skips lists', () {
    final entries = parseLetterboxdDiary(feed([
      item('letterboxd-review-2', 'the-film-2025', 'Tom &amp; Jerry',
          '2026-11-17',
          tmdb: 42, rating: '3.5', rewatch: true),
      item('letterboxd-watch-1', 'other', 'Other', '2026-11-10'),
    ]));
    expect(entries.length, 2);
    final first = entries.first;
    expect(first.id, 'letterboxd-review-2');
    expect(first.uri, 'https://letterboxd.com/film/the-film-2025/');
    expect(first.title, 'Tom & Jerry');
    expect(first.year, 2025);
    expect(first.tmdbId, 42);
    expect(first.rating, 3.5);
    expect(first.rewatch, isTrue);
    expect(first.watchedOn, DateTime(2026, 11, 17));
    expect(entries.last.rating, isNull);
    expect(entries.last.tmdbId, isNull);
  });

  test('merge adds new films and counts a later viewing once', () {
    final snapshot = LetterboxdSnapshot(records: [
      LetterboxdRecord(LetterboxdFilm(
          uri: 'https://letterboxd.com/film/known/',
          title: 'Known',
          rating: 3,
          watchedAt: DateTime(2026, 11, 1))),
    ]);
    LetterboxdDiaryEntry entry(String slug, DateTime on, {double? rating}) =>
        LetterboxdDiaryEntry(
            id: '$slug$on',
            slug: slug,
            title: slug,
            watchedOn: on,
            rating: rating,
            tmdbId: 7);
    const work = LetterboxdWork(title: 'W', tmdbId: 7, traits: []);
    final merged = mergeLetterboxdDiary(
        snapshot,
        [
          // Déjà dans l'export : pas un nouveau visionnage.
          entry('known', DateTime(2026, 11, 1)),
          entry('known', DateTime(2026, 11, 12), rating: 4.5),
          entry('new', DateTime(2026, 11, 15), rating: 2),
        ],
        {7: work},
        now: DateTime(2026, 11, 18));
    final known = merged.records.first;
    expect(known.film.watches, 2);
    expect(known.film.rating, 4.5);
    expect(known.film.watchedAt, DateTime(2026, 11, 12));
    expect(known.work, same(work));
    final added = merged.records.last;
    expect(added.film.uri, 'https://letterboxd.com/film/new/');
    expect(added.film.rating, 2);
    expect(added.film.ratedAt, DateTime(2026, 11, 15));
    expect(merged.records.length, 2);
    // Le résultat reste lisible par le stockage de l'import.
    LetterboxdSnapshot.fromJson(merged.toJson());
  });

  test('a viewing the export has under its short address is not added twice',
      () {
    LetterboxdRecord exported(String title, {int? tmdb}) => LetterboxdRecord(
        LetterboxdFilm(
            uri: 'https://boxd.it/a',
            title: title,
            year: 2025,
            watchedAt: DateTime(2026, 11, 1),
            viewings: [DateTime(2026, 11, 1)]),
        work: tmdb == null
            ? null
            : LetterboxdWork(title: title, tmdbId: tmdb, traits: const []));
    LetterboxdDiaryEntry entry(DateTime on) => LetterboxdDiaryEntry(
        id: '$on',
        slug: 'se7en',
        title: 'Se7en',
        year: 2025,
        tmdbId: 807,
        watchedOn: on);
    List<LetterboxdRecord> merged(LetterboxdRecord known, DateTime on) =>
        mergeLetterboxdDiary(LetterboxdSnapshot(records: [known]), [entry(on)],
                const {},
                now: DateTime(2026, 11, 18))
            .records;
    // Reconnu à son titre, ou à sa fiche si le titre change.
    expect(merged(exported('Se7en'), DateTime(2026, 11, 1)), hasLength(1));
    expect(merged(exported('Seven', tmdb: 807), DateTime(2026, 11, 1)),
        hasLength(1));
    // Un autre film du même titre, ou un autre jour : une séance de plus.
    expect(merged(exported('Se7en', tmdb: 9), DateTime(2026, 11, 1)),
        hasLength(2));
    final later = merged(exported('Se7en'), DateTime(2026, 11, 9));
    expect(later, hasLength(2));
    expect(later.last.film.viewings, [DateTime(2026, 11, 9)]);
  });

  group('sync', () {
    late AppDatabase db;
    late ProviderContainer container;
    setUp(() {
      container = ProviderContainer();
      db = AppDatabase(
          container.read(Provider<Ref>((r) => r)), NativeDatabase.memory());
    });
    tearDown(() async {
      await db.close();
      container.dispose();
    });

    test('marks unplayed library films once and feeds the taste profile',
        () async {
      final friends = LetterboxdFriendsStore(db, 'P');
      final snapshots = LetterboxdStore(db, 'P');
      final library = FakeLibrary({
        1: (id: 'cinema', played: false),
        2: (id: 'seen', played: true),
      });
      var xml = feed([
        item('g3', 'outside', 'Outside', '2026-11-16', tmdb: 3),
        item('g2', 'seen', 'Seen', '2026-11-15', tmdb: 2),
        item('g1', 'cinema', 'Cinema', '2026-11-14', tmdb: 1, rating: '4'),
      ]);
      final resolved = <int>[];
      LetterboxdDiarySync sync() => LetterboxdDiarySync(
          fetch: (_) async => xml,
          friends: friends,
          snapshots: snapshots,
          library: library,
          resolve: (id) async {
            resolved.add(id);
            return LetterboxdWork(title: 'S$id', tmdbId: id, traits: const []);
          });

      final first = sync();
      expect(await first.run('me', cancelled: () => false), 1);
      // Trois entrées vues pour la première fois : de quoi le dire au bouton.
      expect(first.freshEntries, 3);
      expect(library.marked, [('cinema', DateTime(2026, 11, 14))]);
      expect(resolved, [3]);
      final saved = await snapshots.read();
      expect(saved.records.map((r) => r.work?.title), ['J1', 'J2', 'S3']);

      // Même flux : rien à refaire, même si on démarque ensuite le film.
      library.library[1] = (id: 'cinema', played: false);
      final second = sync();
      expect(await second.run('me', cancelled: () => false), 0);
      expect(second.freshEntries, 0);
      expect(library.marked.length, 1);
      expect((await snapshots.read()).records.length, 3);

      // Une nouvelle séance du même film : un visionnage de plus.
      xml = feed([
        item('g4', 'cinema', 'Cinema', '2026-11-17', tmdb: 1),
      ]);
      await sync().run('me', cancelled: () => false);
      final again = await snapshots.read();
      expect(again.records.first.film.watches, 2);
      expect((await friends.diary()).seen, containsAll(['g1', 'g4']));
    });

    test('a film the server refuses never holds back the diary', () async {
      final friends = LetterboxdFriendsStore(db, 'P');
      final snapshots = LetterboxdStore(db, 'P');
      final library = FakeLibrary({
        1: (id: 'refused', played: false),
        2: (id: 'next', played: false),
      })
        ..refused.add('refused');
      final marked = await LetterboxdDiarySync(
          fetch: (_) async => feed([
                item('g2', 'next', 'Next', '2026-11-15', tmdb: 2),
                item('g1', 'refused', 'Refused', '2026-11-14', tmdb: 1),
              ]),
          friends: friends,
          snapshots: snapshots,
          library: library).run('me', cancelled: () => false);
      expect(marked, 1);
      expect(library.marked, [('next', DateTime(2026, 11, 15))]);
      expect((await snapshots.read()).records.map((r) => r.film.title),
          ['Refused', 'Next']);
      expect((await friends.diary()).seen, {'g1', 'g2'});
    });

    test('a film the server failed to mark is tried again at the next sync',
        () async {
      final friends = LetterboxdFriendsStore(db, 'P');
      final snapshots = LetterboxdStore(db, 'P');
      final library = FakeLibrary({
        1: (id: 'failing', played: false),
        2: (id: 'next', played: false),
        3: (id: 'refused', played: false),
      })
        ..failing.add('failing')
        ..refused.add('refused');
      LetterboxdDiarySync sync() => LetterboxdDiarySync(
          fetch: (_) async => feed([
                item('g3', 'refused', 'Refused', '2026-11-16', tmdb: 3),
                item('g2', 'next', 'Next', '2026-11-15', tmdb: 2),
                item('g1', 'failing', 'Failing', '2026-11-14', tmdb: 1),
              ]),
          friends: friends,
          snapshots: snapshots,
          library: library);
      expect(await sync().run('me', cancelled: () => false), 1);
      expect((await friends.diary()).unmarked, {'g1'});
      // Toujours en panne : il attend encore, sans rien ajouter au journal.
      expect(await sync().run('me', cancelled: () => false), 0);
      expect((await friends.diary()).unmarked, {'g1'});
      // Un import demande une relecture : l'attente reste.
      await friends.rereadDiary();
      expect((await friends.diary()).unmarked, {'g1'});

      library.failing.clear();
      library.asked.clear();
      final last = sync();
      expect(await last.run('me', cancelled: () => false), 1);
      expect(last.freshEntries, 0);
      expect(library.asked, ['failing']);
      expect(library.marked.last, ('failing', DateTime(2026, 11, 14)));
      expect((await friends.diary()).unmarked, isEmpty);
      final records = (await snapshots.read()).records;
      expect(records, hasLength(3));
      expect(records.every((r) => r.film.watches == 1), isTrue);
      library.asked.clear();
      await sync().run('me', cancelled: () => false);
      expect(library.asked, isEmpty);
    });

    test('after a new import, viewings already read come back, unmarked',
        () async {
      final friends = LetterboxdFriendsStore(db, 'P');
      final snapshots = LetterboxdStore(db, 'P');
      final library = FakeLibrary({1: (id: 'cinema', played: false)});
      Future<void> sync() => LetterboxdDiarySync(
          fetch: (_) async => feed([
                item('g2', 'other', 'Other', '2026-11-15'),
                item('g1', 'cinema', 'Cinema', '2026-11-14', tmdb: 1),
              ]),
          friends: friends,
          snapshots: snapshots,
          library: library).run('me', cancelled: () => false);
      await sync();
      // L'import est effacé, puis un vieux ZIP, qui n'a que « Other ».
      await snapshots.clear();
      await sync();
      expect((await snapshots.read()).records, isEmpty);
      await snapshots.save(LetterboxdSnapshot(records: [
        LetterboxdRecord(LetterboxdFilm(
            uri: 'https://boxd.it/o',
            title: 'Other',
            year: 2025,
            watchedAt: DateTime(2026, 11, 15),
            viewings: [DateTime(2026, 11, 15)]))
      ]));
      await friends.rereadDiary();
      expect((await friends.diary()).reread, isTrue);
      await sync();
      expect((await snapshots.read()).records.map((r) => r.film.uri),
          ['https://boxd.it/o', 'https://letterboxd.com/film/cinema/']);
      // Démarqué depuis sur le serveur : il le reste.
      expect(library.marked, hasLength(1));
      // Une seule fois.
      expect((await friends.diary()).reread, isFalse);
    });

    test('own reviews of the diary are kept at once, with their slug',
        () async {
      final friends = LetterboxdFriendsStore(db, 'P');
      await friends.saveReviews(
          'me',
          const FriendReviews({
            'dune-2021': LetterboxdReview(
                id: '10', slug: 'dune-2021', excerpt: 'Ancienne.'),
          }));
      const poster = '<p><img src="https://a.ltrbxd.com/p.jpg"/></p> ';
      final xml = feed([
        item('letterboxd-review-30', 'dune-part-three', 'Dune: Part Three',
            '2026-12-16',
            tmdb: 1170608,
            rating: '4.5',
            description: '$poster<p><em>This review may contain spoilers.</em>'
                '</p> <p>Froid et magnifique.</p> <p>Un peu long.</p>'),
        item('letterboxd-review-20', 'dune-part-two', 'Dune: Part Two',
            '2026-12-15',
            tmdb: 693134, description: '$poster<p>Grand.</p>'),
        item('letterboxd-watch-15', 'other', 'Other', '2026-12-14',
            tmdb: 5, description: '$poster<p>Watched on Monday.</p>'),
      ]);
      await LetterboxdDiarySync(
          fetch: (_) async => xml,
          friends: friends,
          snapshots: LetterboxdStore(db, 'P'),
          library: FakeLibrary({})).run('me', cancelled: () => false);
      final reviews = (await friends.reviews('me'))!.reviews;
      expect(reviews.keys,
          unorderedEquals(['dune-2021', 'dune-part-two', 'dune-part-three']));
      final three = reviews['dune-part-three']!;
      expect(three.id, '30');
      expect(three.excerpt, 'Froid et magnifique.\n\nUn peu long.');
      expect(three.rating, 9);
      expect(three.spoilers, isTrue);
      expect(three.truncated, isFalse);
      expect(reviews['dune-part-two']!.excerpt, 'Grand.');
      expect(reviews.containsKey('other'), isFalse);
      expect((await friends.slugs())[1170608], 'dune-part-three');
    });

    test('unknown profile', () async {
      expect(
          LetterboxdDiarySync(
              fetch: (_) async => null,
              friends: LetterboxdFriendsStore(db, 'P'),
              snapshots: LetterboxdStore(db, 'P'),
              library: FakeLibrary({})).run('me', cancelled: () => false),
          throwsA(isA<LetterboxdProfileNotFound>()));
    });
  });
}
