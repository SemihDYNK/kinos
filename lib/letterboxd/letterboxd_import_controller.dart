import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kinos/models/seerr_credentials_model.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/database_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/providers/recommendation_providers.dart';
import 'package:kinos/recommendations/seerr/discovery_client.dart';
import 'package:kinos/util/kinos_config.dart';
import 'package:kinos/stats/stats_screen.dart' show viewingEventsProvider;
import 'package:kinos/stats/viewing_backfill.dart' show viewingBackfillProvider;
import 'friends/letterboxd_friends_providers.dart'
    show letterboxdDiarySyncProvider, letterboxdFriendsStoreProvider;
import 'letterboxd_model.dart';
import 'letterboxd_matching.dart';
import 'letterboxd_parser.dart';
import 'letterboxd_providers.dart';
import 'letterboxd_reimport.dart';
import 'letterboxd_store.dart';

Future<List<LetterboxdFilm>> _parseExport(Uint8List bytes) =>
    Isolate.run(() => parseLetterboxdExport(bytes));

class LetterboxdImportState {
  final bool busy, ready, saved, networkWarning;
  final String? error;
  final String phase;
  final int done, total;
  final List<LetterboxdRecord> records;
  const LetterboxdImportState(
      {this.busy = false,
      this.ready = false,
      this.saved = false,
      this.networkWarning = false,
      this.error,
      this.phase = 'read',
      this.done = 0,
      this.total = 0,
      this.records = const []});
  bool get matching => busy && phase == 'match';
  int get matched =>
      records.where((r) => r.work?.traits.isNotEmpty == true).length;
}

class LetterboxdImportController extends StateNotifier<LetterboxdImportState> {
  final LetterboxdStore store;
  final Future<List<LetterboxdWork>> Function() loadLibrary;
  final bool Function() isCurrent;

  /// Le serveur dont la bibliothèque reçoit l'import (cf. [LetterboxdWork]).
  final String serverKey;
  final DiscoveryClient? Function()? createClient;

  /// Appelé après chaque enregistrement de l'import (journal de visionnage).
  final void Function()? onSaved;

  /// Un import vient d'être enregistré : le journal est à relire.
  final Future<void> Function()? onImported;

  /// Marque comme vus dans Jellyfin les films de la bibliothèque, à la date
  /// de leur dernier visionnage Letterboxd ; rend le nombre marqué.
  final Future<int> Function(List<(String jellyfinId, DateTime watchedAt)>)?
      markPlayed;

  /// Option de l'import : marquer aussi comme vus dans Jellyfin.
  bool markPlayedInJellyfin = false;

  /// Films de la bibliothèque avec une date de visionnage Letterboxd.
  static List<(String, DateTime)> playable(List<LetterboxdRecord> records,
          {String serverKey = ''}) =>
      [
        for (final r in records)
          if (r.work case final work? when work.jellyfinServer == serverKey)
            if ((work.jellyfinId, r.film.watchedAt)
                case (final String id, final DateTime at))
            (id, at)
      ];
  DiscoveryClient? _client;
  int _generation = 0;

  /// Les films choisis à la main dans l'aperçu, et leur fiche d'avant.
  final Map<String, LetterboxdWork?> _chosen = {};

  // La fenêtre d'import est ouverte : elle montre l'aperçu à valider.
  // Fermée, l'import continue et s'enregistre seul à la fin.
  int _views = 0;
  void attachView() => _views++;
  void detachView() => _views = _views > 0 ? _views - 1 : 0;
  LetterboxdImportController(
      {required this.store,
      required this.loadLibrary,
      required this.isCurrent,
      this.serverKey = '',
      this.createClient,
      this.onSaved,
      this.onImported,
      this.markPlayed})
      : super(const LetterboxdImportState());
  bool _active(int generation) =>
      mounted && generation == _generation && isCurrent();
  void cancel() {
    _generation++;
    _client?.close();
    _client = null;
    _chosen.clear();
    if (mounted) state = const LetterboxdImportState();
  }

  @override
  void dispose() {
    _generation++;
    _client?.close();
    super.dispose();
  }

  Future<void> prepare(Uint8List bytes) async {
    cancel();
    final generation = _generation;
    state = const LetterboxdImportState(busy: true);
    try {
      final films = await _parseExport(bytes);
      if (_active(generation)) await _resolve(films, generation);
    } catch (_) {
      if (_active(generation)) {
        state = const LetterboxdImportState(error: 'file');
      }
    }
  }

  Future<void> retrySaved() async {
    if (state.busy) return;
    cancel();
    final generation = _generation;
    state = const LetterboxdImportState(busy: true);
    try {
      final saved = await store.read();
      if (_active(generation)) {
        await _resolve(saved.records.map((r) => r.film).toList(), generation);
      }
    } catch (_) {
      if (_active(generation)) {
        state = const LetterboxdImportState(error: 'storage');
      }
    }
  }

  Future<void> _resolve(List<LetterboxdFilm> films, int generation) async {
    state =
        LetterboxdImportState(busy: true, phase: 'match', total: films.length);
    var warning = false;
    List<LetterboxdWork> library;
    try {
      library = await loadLibrary();
    } catch (_) {
      library = [];
      warning = true;
    }
    if (!_active(generation)) return;
    LetterboxdSnapshot previous;
    try {
      previous = await store.read();
    } catch (_) {
      previous = const LetterboxdSnapshot();
    }
    if (!_active(generation)) return;
    final cached = {for (final r in previous.records) r.film.uri: r};
    final matcher = LetterboxdMatcher(library);
    final client = createClient?.call();
    _client = client;
    LetterboxdResolver? resolver =
        client == null ? null : LetterboxdResolver(client);
    final results = <LetterboxdRecord>[];
    try {
      for (var i = 0; i < films.length; i++) {
        if (!_active(generation)) return;
        final film = films[i];
        var choices = matcher.nearby(film);
        LetterboxdWork? work = closeLetterboxdMatch(film, choices);
        final saved = cached[film.uri];
        if (work == null &&
            saved?.film.title == film.title &&
            saved?.film.year == film.year) {
          work = saved?.work;
        }
        if (work != null) {
          choices = [work];
        } else if (resolver != null) {
          try {
            final external = await resolver.search(film);
            if (!_active(generation)) return;
            choices = {
              for (final c in [...choices, ...external]) c.identity: c
            }.values.toList();
            final match = closeLetterboxdMatch(film, choices);
            if (match != null) {
              work = match.traits.isNotEmpty
                  ? match
                  : await resolver.details(match.tmdbId!,
                      mediaType: match.mediaType);
              if (work.year != null &&
                  film.year != null &&
                  (work.year! - film.year!).abs() > letterboxdYearTolerance) {
                work = null;
              }
              if (work != null) {
                choices = [
                  work,
                  ...choices.where((c) => c.identity != work!.identity)
                ];
              }
            }
          } catch (_) {
            if (!_active(generation)) return;
            warning = true;
            _client?.close();
            resolver = null;
          }
        }
        results.add(LetterboxdRecord(film, work: work, choices: choices));
        if (i % 25 == 0 || i == films.length - 1) {
          if (!_active(generation)) return;
          state = LetterboxdImportState(
              busy: true,
              phase: 'match',
              done: i + 1,
              total: films.length,
              networkWarning: warning);
          await Future<void>.delayed(Duration.zero);
        }
      }
      if (_active(generation)) {
        state = LetterboxdImportState(
            ready: true,
            records: results,
            networkWarning: warning,
            total: films.length,
            done: films.length);
        // Personne ne regarde l'aperçu : l'import continuait en arrière-plan,
        // il s'enregistre tel quel (les titres non reconnus restent à
        // rapprocher plus tard depuis la fenêtre).
        if (_views == 0) await commit();
      }
    } finally {
      client?.close();
      if (identical(_client, client)) _client = null;
    }
  }

  Future<void> choose(int index, String identity) async {
    if (state.busy ||
        !state.ready ||
        index < 0 ||
        index >= state.records.length) {
      return;
    }
    final preview = state;
    final record = preview.records[index];
    final choice =
        record.choices.where((c) => c.identity == identity).firstOrNull;
    if (identity.isNotEmpty && choice == null) return;
    final generation = ++_generation;
    state = LetterboxdImportState(
        busy: true,
        phase: 'match',
        records: preview.records,
        ready: true,
        total: 1);
    DiscoveryClient? client;
    try {
      var work = choice;
      if (work != null && work.traits.isEmpty && work.tmdbId != null) {
        client = createClient?.call();
        _client = client;
        if (client == null) throw const DiscoveryUnavailable();
        work = await LetterboxdResolver(client)
            .details(work.tmdbId!, mediaType: work.mediaType);
      }
      if (!_active(generation)) return;
      _chosen.putIfAbsent(record.film.uri, () => record.work);
      final records = [...preview.records];
      records[index] = LetterboxdRecord(record.film, work: work, choices: [
        if (work != null) work,
        ...record.choices.where((c) => c.identity != work?.identity)
      ]);
      state = LetterboxdImportState(
          ready: true,
          records: records,
          networkWarning: preview.networkWarning);
    } catch (_) {
      if (_active(generation)) {
        state = LetterboxdImportState(
            ready: true,
            records: preview.records,
            networkWarning: true,
            error: 'network');
      }
    } finally {
      client?.close();
      if (identical(_client, client)) _client = null;
    }
  }

  /// Recherche libre pour identifier un titre à la main : la bibliothèque
  /// d'abord, puis TMDB (par Seerr, s'il est configuré).
  Future<List<LetterboxdWork>> searchWorks(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final found = <String, LetterboxdWork>{};
    try {
      for (final work in searchLetterboxdLibrary(await loadLibrary(), q)) {
        found[work.identity] = work;
      }
    } catch (_) {}
    final client = createClient?.call();
    if (client != null) {
      try {
        for (final work in await LetterboxdResolver(client).searchTitle(q)) {
          found.putIfAbsent(work.identity, () => work);
        }
      } finally {
        client.close();
      }
    }
    return found.values.toList();
  }

  /// Identifie à la main le film [uri] : [work], ou aucun (« ne pas
  /// utiliser »). Dans l'aperçu d'un import, la correction s'y applique ;
  /// sinon, elle s'enregistre aussitôt dans l'import sauvegardé. Rend
  /// `false` si TMDB n'a pas pu détailler le film.
  Future<bool> identify(String uri, LetterboxdWork? work) async {
    if (state.busy || !isCurrent()) return false;
    var chosen = work;
    if (chosen != null && chosen.traits.isEmpty && chosen.tmdbId != null) {
      final client = createClient?.call();
      if (client == null) return false;
      try {
        chosen = await LetterboxdResolver(client)
            .details(chosen.tmdbId!, mediaType: chosen.mediaType);
      } catch (_) {
        return false;
      } finally {
        client.close();
      }
    }
    LetterboxdRecord update(LetterboxdRecord record) => record.film.uri != uri
        ? record
        : LetterboxdRecord(record.film, work: chosen, choices: [
            if (chosen != null) chosen,
            ...record.choices.where((c) => c.identity != chosen?.identity)
          ]);
    if (state.ready) {
      for (final r in state.records) {
        if (r.film.uri == uri) _chosen.putIfAbsent(uri, () => r.work);
      }
      state = LetterboxdImportState(
          ready: true,
          records: [for (final r in state.records) update(r)],
          networkWarning: state.networkWarning);
      return true;
    }
    try {
      await store.update(
          (saved) => LetterboxdSnapshot(
              updatedAt: DateTime.now().toUtc(),
              records: [for (final r in saved.records) update(r)]),
          isCurrent: isCurrent);
    } on LetterboxdCancelled {
      return false;
    }
    onSaved?.call();
    return true;
  }

  Future<void> commit() async {
    if (state.busy || !state.ready || !isCurrent()) return;
    final preview = state;
    final generation = ++_generation;
    state = LetterboxdImportState(
        busy: true, phase: 'save', ready: true, records: preview.records);
    try {
      // Relu maintenant : le journal a pu se synchroniser pendant l'aperçu.
      await store.update(
          (saved) => LetterboxdSnapshot(
              updatedAt: DateTime.now().toUtc(),
              records: withSyncedDiary(preview.records, saved.records,
                  chosen: _chosen)),
          isCurrent: () => _active(generation),
          orEmpty: true);
      try {
        await onImported?.call();
      } catch (_) {
        // L'import est enregistré ; le journal se relira une autre fois.
      }
      if (markPlayedInJellyfin && markPlayed != null) {
        try {
          await markPlayed!(playable(preview.records, serverKey: serverKey));
        } catch (_) {
          // L'import est enregistré ; le marquage se refait à la main.
        }
      }
      onSaved?.call();
      if (_active(generation)) {
        state = LetterboxdImportState(
            saved: true,
            total: preview.records.length,
            done: preview.records
                .where((r) => r.work?.traits.isNotEmpty == true)
                .length);
      }
    } catch (_) {
      if (_active(generation)) {
        state = LetterboxdImportState(
            ready: true, records: preview.records, error: 'storage');
      }
    }
  }

  Future<void> clear() async {
    if (state.busy || !isCurrent()) return;
    final generation = ++_generation;
    state = const LetterboxdImportState(busy: true, phase: 'save');
    try {
      await store.clear(isCurrent: () => _active(generation));
      if (_active(generation)) state = const LetterboxdImportState();
    } catch (_) {
      if (_active(generation)) {
        state = const LetterboxdImportState(error: 'storage');
      }
    }
  }

  void fileError() {
    if (mounted) state = const LetterboxdImportState(error: 'file');
  }
}

final _letterboxdLibraryProvider =
    FutureProvider.autoDispose<List<LetterboxdWork>>((ref) async {
  final played = ref.watch(playedItemsProvider.future);
  final unwatched = ref.watch(unwatchedLibraryProvider.future);
  return letterboxdLibraryWorks([...await played, ...await unwatched],
      serverKey: ref.read(activeServerKeyProvider));
});
final letterboxdImportProvider = StateNotifierProvider.autoDispose<
    LetterboxdImportController, LetterboxdImportState>((ref) {
  // Gardé en vie : un import continue quand on ferme sa fenêtre.
  ref.keepAlive();
  final scope = ref.watch(letterboxdScopeProvider);
  // L'import lit la bibliothèque du serveur ouvert et y marque des films :
  // en changer l'arrête.
  final session = ref.watch(serverSessionProvider);
  final credentials =
      ref.watch(userProvider.select((u) => u?.seerrCredentials));
  return LetterboxdImportController(
      store: LetterboxdStore(
          ref.watch(appDatabaseProvider), scope ?? 'unconnected'),
      isCurrent: () =>
          scope != null && ref.read(serverSessionProvider) == session,
      serverKey: ref.watch(activeServerKeyProvider),
      loadLibrary: () async {
        final sub = ref.listen(_letterboxdLibraryProvider, (_, __) {});
        try {
          return await ref.read(_letterboxdLibraryProvider.future);
        } finally {
          sub.close();
        }
      },
      createClient: () => letterboxdDiscoveryClient(credentials),
      // Les dates du journal Letterboxd alimentent les statistiques.
      onSaved: () async {
        await ref.read(viewingBackfillProvider).rebuild();
        ref.invalidate(viewingEventsProvider);
        // Seulement si le journal est à relire (cf. onImported).
        unawaited(ref.read(letterboxdDiarySyncProvider.notifier).sync());
      },
      onImported: () async =>
          ref.read(letterboxdFriendsStoreProvider)?.rereadDiary(),
      markPlayed: (films) => onThisServer(ref, (_) async {
        // Seulement ce que Jellyfin ne compte pas encore comme vu.
        final api = ref.read(jellyApiProvider);
        final dates = {for (final (id, at) in films) id: at};
        final ids = dates.keys.toList();
        var marked = 0;
        for (var i = 0; i < ids.length; i += 100) {
          final page = await api.usersUserIdItemsGet(
              ids: ids.sublist(i, (i + 100).clamp(0, ids.length)),
              isPlayed: false,
              enableImages: false);
          for (final item in page.body?.items ?? const []) {
            final at = dates[item.id];
            if (at == null) continue;
            await api.usersUserIdPlayedItemsItemIdPost(
                itemId: item.id, datePlayed: at);
            marked++;
          }
        }
        return marked;
      }));
});

/// Client Seerr pour résoudre les films hors bibliothèque, null sans
/// service configuré sur le profil.
DiscoveryClient? letterboxdDiscoveryClient(SeerrCredentialsModel? credentials,
        {Duration interval = const Duration(milliseconds: 500),
        int concurrency = 2}) =>
    credentials?.isConfigured != true
        ? null
        : DiscoveryClient(
            interval: interval,
            concurrency: concurrency,
            baseUrl: Uri.parse(
                (KinosConfig.seerrBaseUrl ?? credentials!.serverUrl).trim()),
            headers: {
                if (credentials!.apiKey.trim().isNotEmpty)
                  'X-Api-Key': credentials.apiKey.trim()
                else if (credentials.sessionCookie.trim().isNotEmpty)
                  'Cookie': credentials.sessionCookie.trim(),
                ...credentials.customHeaders
              });
final letterboxdPickExportProvider =
    Provider<Future<Uint8List?> Function()>((ref) => () async {
          final result = await FilePicker.platform.pickFiles(
              type: FileType.custom,
              allowedExtensions: ['zip'],
              allowMultiple: false);
          if (result == null) return null;
          final selected = result.files.single;
          if (selected.size > letterboxdMaxArchiveBytes) {
            throw const FormatException('ZIP size');
          }
          if (selected.bytes != null) return selected.bytes!;
          if (selected.path == null) throw const FormatException('ZIP file');
          final file = File(selected.path!);
          if (await file.length() > letterboxdMaxArchiveBytes) {
            throw const FormatException('ZIP size');
          }
          return file.readAsBytes();
        });
