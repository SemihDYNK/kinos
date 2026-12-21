import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/anilist/episode_mapping.dart';
import 'package:kinos/anilist/episode_store.dart';
import 'package:kinos/anilist/mapping.dart';
import 'package:kinos/models/syncing/database_item.dart';

void main() {
  late ProviderContainer c;
  late AppDatabase db;
  setUp(() {
    c = ProviderContainer();
    db = AppDatabase(c.read(Provider<Ref>((r) => r)), NativeDatabase.memory());
  });
  tearDown(() async {
    await db.close();
    c.dispose();
  });
  test('manual plans are scoped, fingerprinted and retain all parts', () async {
    final store = EpisodeStore(db, 'p');
    final range = EpisodeRange(
        season: 2, first: 25, last: 48, mediaId: 2, anilistFirst: 1);
    AnilistTarget series(String tvdb, {String id = 'series', String? order}) =>
        AnilistTarget(
            itemId: id,
            title: 'Anime',
            kind: AnilistTargetKind.series,
            ids: {'Tvdb': tvdb},
            seasonSource: order);
    final ids = series('900'), changed = series('901');
    await store.savePlan(ids, [range]);
    expect((await store.readPlan(ids))!.ranges.single.first, 25);
    expect(await store.readPlan(changed), isNull);
    expect(await store.hasPlan(ids), isTrue);
    expect(
        (await store.readPlan(changed, allowStale: true))!.ranges,
        hasLength(1));
    expect(await EpisodeStore(db, 'other').readPlan(ids), isNull);

    // Un autre serveur du même profil : la même série, sous un autre id.
    final onB = EpisodeStore(db, 'p', serverScope: 'b', serverKey: 'b');
    expect(await onB.readPlan(series('900', id: 'chez-b')), isNotNull);
    // Une autre numérotation des épisodes n'en hérite pas.
    expect(await onB.hasPlan(series('900', id: 'chez-b', order: 'absolute')),
        isFalse);
    // Le même id Jellyfin y désigne une autre série.
    expect(await onB.hasPlan(series('5')), isFalse);
    // La correction la plus récente l'emporte, partout.
    await Future<void>.delayed(const Duration(milliseconds: 2));
    await onB.savePlan(series('900', id: 'chez-b'), [range, EpisodeRange(
        season: 3, first: 1, last: 2, mediaId: 3, anilistFirst: 1)]);
    expect((await store.readPlan(ids))!.ranges, hasLength(2));
  });
  test('jobs stay on the server where the episode was seen', () async {
    final onA = EpisodeStore(db, 'p', serverScope: 'p');
    final onB = EpisodeStore(db, 'p', serverScope: 'b', serverKey: 'b');
    await onB.enqueue('item', 1);
    expect(await onA.pending(), isEmpty);
    expect(await onB.pending(), hasLength(1));
  });
  test('outbox coalesces but an old acknowledgement cannot erase new work',
      () async {
    final store = EpisodeStore(db, 'p');
    await store.enqueue('item', 1);
    final first = (await store.pending()).single;
    await store.enqueue('item', 1);
    await store.acknowledge(first);
    final current = (await store.pending()).single;
    expect(current.revision, greaterThan(first.revision));
    await store.defer(
        current, DateTime.now().add(const Duration(minutes: 1)), 'network');
    expect((await store.pending()).single.attempts, 1);
    expect((await store.pending()).single.error, 'network');
    await store.clearAccount(1);
    expect(await store.pending(), isEmpty);
  });
}
