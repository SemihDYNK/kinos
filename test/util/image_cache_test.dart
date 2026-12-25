import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
// ignore: implementation_imports
import 'package:flutter_cache_manager/src/cache_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/util/custom_cache_manager.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root, images;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('kinos-cache');
    images = await Directory(p.join(root.path, 'images')).create();
  });
  tearDown(() => root.delete(recursive: true));

  File put(String name, {Duration age = Duration.zero}) =>
      File(p.join(images.path, name))
        ..writeAsBytesSync([1, 2, 3])
        ..setLastModifiedSync(DateTime.now().subtract(age));

  CacheObject entry(String name, {Duration age = Duration.zero}) =>
      CacheObject('https://image.test/$name',
          relativePath: name,
          validTill: DateTime.now(),
          touched: DateTime.now().subtract(age));

  test('une image périmée ou en trop quitte aussi le disque', () async {
    final folder = Future.value(images);
    final index = ImageCacheIndex(
        JsonCacheInfoRepository.withFile(File(p.join(root.path, 'index.json'))),
        folder);
    final store = CacheStore(Config('test',
        stalePeriod: const Duration(days: 30),
        maxNrOfCacheObjects: 1,
        repo: index,
        fileSystem: PersistentFileSystem(folder)));
    await index.open();
    final old = put('old.jpg'), extra = put('extra.jpg'), kept = put('kept.jpg');
    // Jamais touchées par une lecture : `insert` garde la date donnée.
    await index.insert(entry('old.jpg', age: const Duration(days: 40)),
        setTouchedToNow: false);
    await index.insert(entry('extra.jpg', age: const Duration(days: 2)),
        setTouchedToNow: false);
    await index.insert(entry('kept.jpg'), setTouchedToNow: false);

    // La lecture d'une image lance le ménage, dix secondes plus tard.
    store.cleanupRunMinInterval = Duration.zero;
    await store.retrieveCacheData('https://image.test/kept.jpg');
    await Future<void>.delayed(const Duration(milliseconds: 500));

    expect(old.existsSync(), isFalse);
    expect(extra.existsSync(), isFalse);
    expect(kept.existsSync(), isTrue);
    await store.dispose();
  });

  test('les images oubliées partent, jamais une connue ni une récente', () {
    final forgotten = put('forgotten.jpg', age: const Duration(days: 1));
    final known = put('known.jpg', age: const Duration(days: 1));
    final writing = put('writing.jpg');

    expect(sweepUnknownFiles(images.path, {'known.jpg'}), 1);

    expect(forgotten.existsSync(), isFalse);
    expect(known.existsSync(), isTrue);
    expect(writing.existsSync(), isTrue);
  });
}
