import 'dart:io' as io;
import 'dart:isolate';

import 'package:file/file.dart' hide FileSystem;
import 'package:file/local.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:kinos/plex/plex_images.dart';
import 'package:kinos/util/request_trace.dart';

/// Cache des jaquettes et bandeaux.
///
/// Par défaut, flutter_cache_manager range ses fichiers dans le dossier
/// temporaire : sous Linux c'est `/tmp`, un tmpfs vidé à chaque démarrage
/// de la machine. Le premier lancement de Kinos après un redémarrage
/// retéléchargeait alors toutes les images (et le serveur devait souvent
/// les redimensionner à nouveau), avec le rideau de démarrage qui attend le
/// bandeau. Les fichiers vont donc dans le dossier de cache de l'app
/// (`~/.cache/app.kinos` sous Linux), qui survit au redémarrage.
///
/// Les images sont indexées par leur étiquette serveur : une affiche
/// modifiée change de clé, une longue durée de conservation ne sert jamais
/// une image périmée.
class CustomCacheManager {
  static const key = 'customCacheKey';
  static CacheManager instance = CacheManager(kIsWeb
      ? Config(key,
          stalePeriod: _stalePeriod,
          maxNrOfCacheObjects: _maxObjects,
          fileService: _fileService())
      : Config(key,
          stalePeriod: _stalePeriod,
          maxNrOfCacheObjects: _maxObjects,
          repo: _index,
          fileSystem: PersistentFileSystem(_folder),
          fileService: _fileService()));

  static final Future<io.Directory> _folder = () async {
    final base = await getApplicationCacheDirectory();
    return io.Directory(p.join(base.path, key)).create(recursive: true);
  }();

  static final _index = ImageCacheIndex(
      io.Platform.isAndroid || io.Platform.isIOS || io.Platform.isMacOS
          ? CacheObjectProvider(databaseName: key)
          : JsonCacheInfoRepository(databaseName: key),
      _folder);

  /// Efface du disque les images que l'index ne connaît plus. À appeler une
  /// fois, quand Kinos est au calme.
  static Future<void> sweep() async {
    if (kIsWeb) return;
    try {
      await _index.open();
      final known = {
        for (final image in await _index.getAllObjects()) image.relativePath
      };
      final folder = (await _folder).path;
      await Isolate.run(() => sweepUnknownFiles(folder, known));
    } catch (_) {
      // Du ménage : le prochain démarrage réessaiera.
    }
  }

  static const _stalePeriod = Duration(days: 30);

  /// Les téléchargements, relevés si KINOS_TRACE_REQUESTS=1.
  static FileService _fileService() {
    final service = PlexImageFileService(HttpFileService());
    return RequestTrace.enabled ? TracedFileService(service) : service;
  }

  // Un accueil complet (bandeau, reprises, genres, rangées), quelques pages
  // de bibliothèque et la Collection dépassent 1500 images en une journée : le
  // serveur devait les renvoyer le lendemain. Environ 1,3 Go au plus.
  static const _maxObjects = 5000;
}

/// L'index des images gardées, qui dit où elles sont vraiment.
///
/// flutter_cache_manager 3.4.1 efface une image par son nom seul, sans le
/// dossier de [FileSystem] : le fichier n'était jamais trouvé, et restait sur le
/// disque pour toujours. Les listes d'images à effacer, qui ne servent qu'à
/// cela, donnent donc le chemin entier.
class ImageCacheIndex implements CacheInfoRepository {
  ImageCacheIndex(this._index, this._folder);
  final CacheInfoRepository _index;
  final Future<io.Directory> _folder;

  Future<List<CacheObject>> _located(Future<List<CacheObject>> images) async {
    final folder = (await _folder).path;
    return [
      for (final image in await images)
        image.copyWith(relativePath: p.join(folder, image.relativePath))
    ];
  }

  @override
  Future<List<CacheObject>> getObjectsOverCapacity(int capacity) =>
      _located(_index.getObjectsOverCapacity(capacity));
  @override
  Future<List<CacheObject>> getOldObjects(Duration maxAge) =>
      _located(_index.getOldObjects(maxAge));

  @override
  Future<bool> exists() => _index.exists();
  @override
  Future<bool> open() => _index.open();
  @override
  Future<dynamic> updateOrInsert(CacheObject cacheObject) =>
      _index.updateOrInsert(cacheObject);
  @override
  Future<CacheObject> insert(CacheObject cacheObject,
          {bool setTouchedToNow = true}) =>
      _index.insert(cacheObject, setTouchedToNow: setTouchedToNow);
  @override
  Future<CacheObject?> get(String key) => _index.get(key);
  @override
  Future<int> delete(int id) => _index.delete(id);
  @override
  Future<int> deleteAll(Iterable<int> ids) => _index.deleteAll(ids);
  @override
  Future<int> update(CacheObject cacheObject, {bool setTouchedToNow = true}) =>
      _index.update(cacheObject, setTouchedToNow: setTouchedToNow);
  @override
  Future<List<CacheObject>> getAllObjects() => _index.getAllObjects();
  @override
  Future<bool> close() => _index.close();
  @override
  Future<void> deleteDataFile() => _index.deleteDataFile();
}

/// Efface de [folder] les fichiers absents de [known], et rend leur nombre.
/// Ceux de moins d'une heure restent : une image s'écrit avant d'entrer dans
/// l'index.
int sweepUnknownFiles(String folder, Set<String> known) {
  final recent = DateTime.now().subtract(const Duration(hours: 1));
  var swept = 0;
  for (final file in io.Directory(folder).listSync(followLinks: false)) {
    if (file is! io.File || known.contains(p.basename(file.path))) continue;
    try {
      if (file.lastModifiedSync().isAfter(recent)) continue;
      file.deleteSync();
      swept++;
    } on io.FileSystemException {
      // Déjà parti, ou tenu par un antivirus : une autre fois.
    }
  }
  return swept;
}

class PersistentFileSystem implements FileSystem {
  PersistentFileSystem(this._folder);
  final Future<io.Directory> _folder;

  @override
  Future<File> createFile(String name) async {
    final directory =
        const LocalFileSystem().directory((await _folder).path);
    // Vidé à la main pendant que l'app tourne : on le recrée.
    if (!await directory.exists()) await directory.create(recursive: true);
    return directory.childFile(name);
  }
}
