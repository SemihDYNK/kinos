import 'dart:async';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/models/syncing/database_item.dart';
import 'package:kinos/letterboxd/friends/letterboxd_diary.dart';
import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/letterboxd/letterboxd_store.dart';
import 'package:kinos/letterboxd/letterboxd_import_controller.dart';
import 'package:kinos/recommendations/models/trait.dart';
import 'parser_test.dart' show exportZip;

void main() {
  late ProviderContainer container;
  late AppDatabase db;
  late LetterboxdStore store;
  setUp(() {
    container = ProviderContainer();
    db = AppDatabase(
        container.read(Provider<Ref>((r) => r)), NativeDatabase.memory());
    store = LetterboxdStore(db, 'a');
  });
  tearDown(() async {
    await db.close();
    container.dispose();
  });
  final bytes = exportZip({
    'watched.csv':
        'Date,Name,Year,Letterboxd URI\n2026-01-01,A,2000,https://boxd.it/a\n'
  });
  test('a preview never writes until confirmed; offline records remain visible',
      () async {
    final c = LetterboxdImportController(
        store: store, loadLibrary: () async => [], isCurrent: () => true);
    addTearDown(c.dispose);
    // La fenêtre est ouverte : l'aperçu attend sa confirmation.
    c.attachView();
    await c.prepare(bytes);
    expect(c.state.ready, isTrue);
    expect(c.state.records.length, 1);
    expect(c.state.records.single.work, isNull);
    expect((await store.read()).records, isEmpty);
    await c.commit();
    expect((await store.read()).records.length, 1);
  });
  test('closed window: the import goes on and saves itself', () async {
    final c = LetterboxdImportController(
        store: store, loadLibrary: () async => [], isCurrent: () => true);
    addTearDown(c.dispose);
    c.attachView();
    final job = c.prepare(bytes);
    c.detachView();
    await job;
    expect(c.state.saved, isTrue);
    expect(c.state.total, 1);
    expect((await store.read()).records.length, 1);
  });
  test('optionally marks library films played at their last viewing', () async {
    final marked = <(String, DateTime)>[];
    final c = LetterboxdImportController(
        store: store,
        loadLibrary: () async => [
              const LetterboxdWork(
                  title: 'A', year: 2000, jellyfinId: 'j1', traits: [])
            ],
        isCurrent: () => true,
        markPlayed: (films) async {
          marked.addAll(films);
          return films.length;
        });
    addTearDown(c.dispose);
    c.attachView();
    await c.prepare(exportZip({
      'diary.csv':
          'Date,Name,Year,Letterboxd URI,Rating,Rewatch,Tags,Watched Date\n'
              '2026-01-02,A,2000,https://boxd.it/a,4,,,2026-01-01\n'
    }));
    await c.commit();
    expect(marked, isEmpty, reason: 'off by default');
    c.markPlayedInJellyfin = true;
    await c.prepare(exportZip({
      'diary.csv':
          'Date,Name,Year,Letterboxd URI,Rating,Rewatch,Tags,Watched Date\n'
              '2026-01-02,A,2000,https://boxd.it/a,4,,,2026-01-01\n'
    }));
    await c.commit();
    expect(marked, [('j1', DateTime(2026, 1, 1))]);
  });
  test('cancelled library request cannot install a late preview or save',
      () async {
    final request = Completer<List<LetterboxdWork>>();
    final c = LetterboxdImportController(
        store: store, loadLibrary: () => request.future, isCurrent: () => true);
    addTearDown(c.dispose);
    final job = c.prepare(bytes);
    while (!c.state.matching) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    c.cancel();
    request.complete([]);
    await job;
    expect(c.state.ready, isFalse);
    await c.commit();
    expect((await store.read()).records, isEmpty);
  });
  group('un export réimporté', () {
    const header =
        'Date,Name,Year,Letterboxd URI,Rating,Rewatch,Tags,Watched Date\n';
    final oldExport = exportZip({
      'diary.csv': '${header}2026-01-02,A,2000,https://boxd.it/a,4,,,2026-01-01\n'
    });
    final synced = [
      LetterboxdDiaryEntry(
          id: 'letterboxd-watch-1',
          slug: 'a',
          title: 'A',
          year: 2000,
          watchedOn: DateTime(2026, 3, 1),
          rewatch: true),
      LetterboxdDiaryEntry(
          id: 'letterboxd-watch-2',
          slug: 'b',
          title: 'B',
          year: 2001,
          rating: 3.5,
          watchedOn: DateTime(2026, 3, 2)),
    ];
    late LetterboxdImportController c;

    Future<void> syncDiary() async => store.save(mergeLetterboxdDiary(
        await store.read(), synced, const {},
        now: DateTime(2026, 3, 3)));
    Future<List<(String, DateTime)>> seen() async => [
          for (final record in (await store.read()).records)
            for (final day in record.film.viewings) (record.film.title, day)
        ]..sort((a, b) => a.$2.compareTo(b.$2));
    final everything = [
      ('A', DateTime(2026, 1, 1)),
      ('A', DateTime(2026, 3, 1)),
      ('B', DateTime(2026, 3, 2)),
    ];

    setUp(() async {
      c = LetterboxdImportController(
          store: store, loadLibrary: () async => [], isCurrent: () => true);
      addTearDown(c.dispose);
      c.attachView();
      await c.prepare(oldExport);
      await c.commit();
    });

    test('un vieil export garde les séances notées depuis', () async {
      await syncDiary();
      await c.prepare(oldExport);
      await c.commit();
      expect(c.state.saved, isTrue);
      expect(await seen(), everything);
    });

    test('un export à jour ne compte aucune séance deux fois', () async {
      await syncDiary();
      await c.prepare(exportZip({
        'diary.csv': '${header}2026-01-02,A,2000,https://boxd.it/a,4,,,2026-01-01\n'
            '2026-03-01,A,2000,https://boxd.it/a2,4,Yes,,2026-03-01\n'
            '2026-03-02,B,2001,https://boxd.it/b,3.5,,,2026-03-02\n'
      }));
      await c.commit();
      expect(await seen(), everything);
      expect((await store.read()).records, hasLength(2));
    });

    test('« ne pas utiliser » s\'enregistre aussi pour un film synchronisé',
        () async {
      await syncDiary();
      const wrong = LetterboxdWork(title: 'B', tmdbId: 9, traits: []);
      const uri = 'https://letterboxd.com/film/b/';
      await store.update((saved) => LetterboxdSnapshot(records: [
            for (final r in saved.records)
              r.film.uri == uri ? LetterboxdRecord(r.film, work: wrong) : r
          ]));
      await c.retrySaved();
      expect(await c.identify(uri, null), isTrue);
      await c.commit();
      expect(
          (await store.read()).records.firstWhere((r) => r.film.uri == uri).work,
          isNull);
      expect(await seen(), everything);
    });

    group('le film choisi dans l\'aperçu vaut pour sa séance synchronisée', () {
      const uri = 'https://boxd.it/a';
      const found = LetterboxdWork(title: 'A', tmdbId: 7, traits: []);
      List<int?> works(List<LetterboxdRecord> records) =>
          [for (final r in records) r.work?.tmdbId];

      setUp(() async {
        // Le film du ZIP est reconnu, et sa séance d'après, synchronisée.
        await store.update((saved) => LetterboxdSnapshot(records: [
              for (final r in saved.records) LetterboxdRecord(r.film, work: found)
            ]));
        await store.save(mergeLetterboxdDiary(
            await store.read(),
            [
              LetterboxdDiaryEntry(
                  id: 'letterboxd-watch-1',
                  slug: 'a',
                  title: 'A',
                  year: 2000,
                  tmdbId: 7,
                  watchedOn: DateTime(2026, 3, 1))
            ],
            const {7: found},
            now: DateTime(2026, 3, 3)));
        await c.prepare(oldExport);
        expect(works(c.state.records), [7]);
      });
      tearDown(() async {
        expect(await seen(),
            [('A', DateTime(2026, 1, 1)), ('A', DateTime(2026, 3, 1))]);
      });

      test('sans choix, chacun garde sa fiche', () async {
        await c.commit();
        expect(works((await store.read()).records), [7, 7]);
      });

      test('« ne pas utiliser »', () async {
        expect(await c.identify(uri, null), isTrue);
        await c.commit();
        expect(works((await store.read()).records), [null, null]);
      });

      test('un autre film, puis encore un autre', () async {
        for (final id in [8, 9]) {
          expect(
              await c.identify(
                  uri,
                  LetterboxdWork(title: 'Autre', tmdbId: id, traits: const [
                    (kind: TraitKind.genre, value: 'x')
                  ])),
              isTrue);
        }
        await c.commit();
        expect(works((await store.read()).records), [9, 9]);
      });
    });

    test('un import enregistré fait relire le journal, même si cela échoue',
        () async {
      var asked = 0;
      final other = LetterboxdImportController(
          store: store,
          loadLibrary: () async => [],
          isCurrent: () => true,
          onImported: () async {
            asked++;
            throw StateError('base');
          });
      addTearDown(other.dispose);
      other.attachView();
      await other.prepare(oldExport);
      expect(asked, 0);
      await other.commit();
      expect(asked, 1);
      expect(other.state.saved, isTrue);
    });

    test('une synchronisation pendant l\'aperçu est gardée', () async {
      await c.prepare(oldExport);
      await syncDiary();
      await c.commit();
      expect(await seen(), everything);
    });
  });
  test('failed archive preserves the previous import', () async {
    await store.save(
        LetterboxdSnapshot(updatedAt: DateTime.now(), records: const [
      LetterboxdRecord(LetterboxdFilm(uri: 'https://boxd.it/old', title: 'Old'))
    ]));
    final c = LetterboxdImportController(
        store: store, loadLibrary: () async => [], isCurrent: () => true);
    addTearDown(c.dispose);
    await c.prepare(exportZip({'watchlist.csv': 'ignored'}));
    expect(c.state.error, 'file');
    expect((await store.read()).records.single.film.title, 'Old');
  });
}
