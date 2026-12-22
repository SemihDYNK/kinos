import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/letterboxd/letterboxd_import_controller.dart'
    show letterboxdDiscoveryClient;
import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/person_model.dart';
import 'package:kinos/models/items/series_model.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/seerr/discovery_client.dart';

import '../upcoming_logic.dart' show isMainRole;
import '../upcoming_models.dart';
import '../upcoming_providers.dart';
import '../upcoming_store.dart';
import '../upcoming_strings.dart';
import 'entity_models.dart';

/// Une page à suivre : personne, studio, chaîne ou saga.
typedef EntityKey = ({UpcomingFollowKind kind, int id});

/// Ordre du catalogue d'un studio ou d'une chaîne.
enum EntitySort { recent, rated, popular }

class EntityState {
  const EntityState({
    this.header,
    this.acting = const [],
    this.directing = const [],
    this.upcoming = const [],
    this.catalogue = const [],
    this.main = const {},
    this.loading = true,
    this.failed = false,
    this.checking = 0,
    this.sort = EntitySort.recent,
    this.hasMore = false,
    this.loadingMore = false,
  });

  final EntityHeader? header;

  /// Personne : ses rôles et ses réalisations.
  final List<EntityTitle> acting;
  final List<EntityTitle> directing;

  /// Studio, chaîne : les sorties à venir, puis le catalogue.
  final List<EntityTitle> upcoming;

  /// Studio, chaîne : le catalogue, page après page ; saga : ses films.
  final List<EntityTitle> catalogue;

  /// Rôles d'une personne vérifiés comme principaux, par identité.
  final Map<String, bool> main;
  final bool loading;
  final bool failed;

  /// Fiches de films encore à lire pour trier les rôles.
  final int checking;
  final EntitySort sort;
  final bool hasMore;
  final bool loadingMore;

  EntityState copyWith({
    EntityHeader? header,
    List<EntityTitle>? acting,
    List<EntityTitle>? directing,
    List<EntityTitle>? upcoming,
    List<EntityTitle>? catalogue,
    Map<String, bool>? main,
    bool? loading,
    bool? failed,
    int? checking,
    EntitySort? sort,
    bool? hasMore,
    bool? loadingMore,
  }) =>
      EntityState(
        header: header ?? this.header,
        acting: acting ?? this.acting,
        directing: directing ?? this.directing,
        upcoming: upcoming ?? this.upcoming,
        catalogue: catalogue ?? this.catalogue,
        main: main ?? this.main,
        loading: loading ?? this.loading,
        failed: failed ?? this.failed,
        checking: checking ?? this.checking,
        sort: sort ?? this.sort,
        hasMore: hasMore ?? this.hasMore,
        loadingMore: loadingMore ?? this.loadingMore,
      );

  /// Un rôle d'interprétation compte comme principal : vérifié sur la
  /// fiche du film (principal en attendant) ; une série, d'après son
  /// nombre d'épisodes.
  bool isMain(EntityTitle title) =>
      !isAppearance(title) && (main[title.identity] ?? true);
}

/// Ouvre une connexion à Seerr, à fermer après usage ; `null` sans Seerr.
final entityClientProvider = Provider<DiscoveryClient? Function()>((ref) =>
    () => letterboxdDiscoveryClient(ref.read(userProvider)?.seerrCredentials,
        interval: const Duration(milliseconds: 120), concurrency: 4));

/// Seerr refuse la langue (erreur 400) sur un studio ou une chaîne ; sur
/// `discover`, il la prend pour la langue d'origine.
bool seerrTakesLanguage(String path) =>
    !const ['discover/', 'studio/', 'network/'].any(path.startsWith);

final entityProvider = StateNotifierProvider.autoDispose
    .family<EntityController, EntityState, EntityKey>(
        (ref, key) => EntityController(ref, key));

class EntityController extends StateNotifier<EntityState> {
  EntityController(this.ref, this.key) : super(const EntityState()) {
    _client = ref.read(entityClientProvider)();
    _load();
  }

  final Ref ref;
  final EntityKey key;
  DiscoveryClient? _client;
  int _page = 0;

  String get _language => (ref.read(clientSettingsProvider).selectedLocale ??
          WidgetsBinding.instance.platformDispatcher.locale)
      .languageCode;

  UpcomingStore? get _store => ref.read(upcomingStoreProvider);

  @override
  void dispose() {
    _client?.close();
    super.dispose();
  }

  Future<Map<String, dynamic>> _get(String path,
      {Map<String, String> query = const {}}) {
    final client = _client;
    if (client == null) throw const DiscoveryUnavailable();
    return client.get(path,
        query: query, language: seerrTakesLanguage(path) ? _language : null);
  }

  static List<Map<String, dynamic>> _list(Object? value) => value is List
      ? value.whereType<Map<String, dynamic>>().toList()
      : const [];

  static String _year(Object? date) =>
      date is String && date.length >= 4 ? date.substring(0, 4) : '';

  Future<void> _load() async {
    try {
      switch (key.kind) {
        case UpcomingFollowKind.person:
          await _loadPerson();
        case UpcomingFollowKind.company:
        case UpcomingFollowKind.network:
          await _loadCatalogueOwner();
        case UpcomingFollowKind.collection:
          await _loadCollection();
        case UpcomingFollowKind.tv:
          break;
      }
    } catch (_) {
      if (mounted) state = state.copyWith(loading: false, failed: true);
    }
  }

  /// Titres d'une liste Seerr, sans doublon (une série où l'on a tenu
  /// deux rôles), du plus récent au plus ancien, les annoncés d'abord.
  static List<EntityTitle> _titles(Iterable<Map<String, dynamic>> credits) {
    final seen = <String, EntityTitle>{};
    for (final credit in credits) {
      final title = EntityTitle.fromJson(credit);
      if (title == null) continue;
      final known = seen[title.identity];
      if (known == null ||
          (title.episodes ?? 0) > (known.episodes ?? 0) ||
          (known.character == null && title.character != null)) {
        seen[title.identity] = title;
      }
    }
    return seen.values.toList()
      ..sort((a, b) {
        final da = a.date, db = b.date;
        if (da == null || db == null) {
          return da == db ? 0 : (da == null ? -1 : 1);
        }
        return db.compareTo(da);
      });
  }

  Future<void> _loadPerson() async {
    final details = await _get('person/${key.id}');
    final credits = await _get('person/${key.id}/combined_credits');
    final born = _year(details['birthday']);
    final knownFor = details['knownForDepartment'] as String?;
    final acting = _titles(_list(credits['cast']));
    final directing =
        _titles(_list(credits['crew']).where((c) => c['job'] == 'Director'));
    final main = await _store?.roles(key.id) ?? {};
    if (!mounted) return;
    state = state.copyWith(
        loading: false,
        header: EntityHeader(
            name: details['name'] as String? ?? '',
            image: tmdbPath(details['profilePath']),
            biography: details['biography'] as String?,
            knownFor: knownFor,
            context: [
              EntityStrings.department(knownFor),
              if (born.isNotEmpty) EntityStrings.born(born),
              if (directing.isNotEmpty)
                EntityStrings.directingCount(directing.length),
              if (acting.isNotEmpty) EntityStrings.actingCount(acting.length),
            ].where((s) => s.isNotEmpty).join(' · ')),
        acting: acting,
        directing: directing,
        main: main);
    await _checkRoles(acting, main);
  }

  /// Lit la fiche de chaque film pour savoir si le rôle est principal
  /// (cinq premiers du générique, ou personnage nommé parmi les huit).
  Future<void> _checkRoles(
      List<EntityTitle> acting, Map<String, bool> known) async {
    final client = _client;
    final pending = [
      for (final t in acting)
        if (t.isMovie && !isAppearance(t) && !known.containsKey(t.identity)) t
    ];
    if (client == null || pending.isEmpty) return;
    final main = {...known};
    state = state.copyWith(checking: pending.length);
    var done = 0;
    await client.map<EntityTitle, void>(pending, (title) async {
      try {
        final details = await _get('movie/${title.id}');
        main[title.identity] = isMainRole(details, key.id);
      } catch (_) {
        // Non vérifié : compté comme principal, revu la prochaine fois.
      }
      done++;
      // Par lots : chaque mise à jour reconstruit toute la page.
      if (mounted && (done % 24 == 0 || done == pending.length)) {
        state =
            state.copyWith(main: {...main}, checking: pending.length - done);
      }
    });
    if (!mounted) return;
    state = state.copyWith(main: main, checking: 0);
    await _store?.saveRoles(key.id, main);
  }

  bool get _network => key.kind == UpcomingFollowKind.network;

  String _today() {
    final d = DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Map<String, String> get _owner =>
      _network ? {'network': '${key.id}'} : {'studio': '${key.id}'};

  String get _discover => _network ? 'discover/tv' : 'discover/movies';
  String get _dateGte => _network ? 'firstAirDateGte' : 'primaryReleaseDateGte';
  String get _dateLte => _network ? 'firstAirDateLte' : 'primaryReleaseDateLte';

  Future<void> _loadCatalogueOwner() async {
    final details = await _get('${_network ? 'network' : 'studio'}/${key.id}');
    final (upcoming, popular) = await (
      _get(_discover, query: {
        ..._owner,
        _dateGte: _today(),
        'sortBy': _network ? 'first_air_date.asc' : 'primary_release_date.asc',
      }),
      _get(_discover, query: {..._owner, 'sortBy': 'popularity.desc'}),
    ).wait;
    if (!mounted) return;
    final country = details['originCountry'] as String?;
    state = state.copyWith(
        header: EntityHeader(
            name: details['name'] as String? ?? '',
            image: tmdbPath(details['logoPath']),
            // Le bandeau : l'image du titre le plus connu.
            backdrop: _list(popular['results'])
                .map((r) => tmdbPath(r['backdropPath']))
                .nonNulls
                .firstOrNull,
            context: [
              _network ? EntityStrings.network : EntityStrings.studio,
              if (country != null && country.isNotEmpty) country,
            ].join(' · ')),
        upcoming: _list(upcoming['results'])
            .map(
                (r) => EntityTitle.fromJson(r, type: _network ? 'tv' : 'movie'))
            .nonNulls
            .toList());
    await _loadPage(reset: true);
  }

  Future<void> _loadPage({bool reset = false}) async {
    if (reset) _page = 0;
    final page = _page + 1;
    final sort = state.sort;
    final found = await _get(_discover, query: {
      ..._owner,
      'page': '$page',
      'sortBy': switch (sort) {
        EntitySort.recent =>
          _network ? 'first_air_date.desc' : 'primary_release_date.desc',
        EntitySort.rated => 'vote_average.desc',
        EntitySort.popular => 'popularity.desc',
      },
      if (sort == EntitySort.rated) 'voteCountGte': '200',
      if (sort == EntitySort.recent) _dateLte: _today(),
    });
    if (!mounted || sort != state.sort) return;
    _page = page;
    final titles = _list(found['results'])
        .map((r) => EntityTitle.fromJson(r, type: _network ? 'tv' : 'movie'))
        .nonNulls
        .toList();
    final total = found['totalPages'];
    state = state.copyWith(
        loading: false,
        loadingMore: false,
        catalogue: [if (!reset) ...state.catalogue, ...titles],
        hasMore: total is int && page < total);
  }

  Future<void> loadMore() async {
    if (state.loadingMore || !state.hasMore) return;
    state = state.copyWith(loadingMore: true);
    try {
      await _loadPage();
    } catch (_) {
      if (mounted) state = state.copyWith(loadingMore: false);
    }
  }

  Future<void> setSort(EntitySort sort) async {
    if (sort == state.sort) return;
    state = state.copyWith(sort: sort, catalogue: const [], loadingMore: true);
    try {
      await _loadPage(reset: true);
    } catch (_) {
      if (mounted) state = state.copyWith(loadingMore: false);
    }
  }

  Future<void> _loadCollection() async {
    final details = await _get('collection/${key.id}');
    final parts = _list(details['parts'])
        .map((r) => EntityTitle.fromJson(r, type: 'movie'))
        .nonNulls
        .toList()
      ..sort((a, b) {
        final da = a.date, db = b.date;
        if (da == null || db == null) {
          return da == db ? 0 : (da == null ? 1 : -1);
        }
        return da.compareTo(db);
      });
    if (!mounted) return;
    state = state.copyWith(
        loading: false,
        header: EntityHeader(
            name: details['name'] as String? ?? '',
            image: tmdbPath(details['posterPath']),
            backdrop: tmdbPath(details['backdropPath']),
            biography: details['overview'] as String?,
            context: EntityStrings.saga(parts.length)),
        catalogue: parts);
  }
}

/// L'identifiant TMDB de [name] au générique d'un titre lu dans Seerr.
int? personIn(Map<String, dynamic> details, String name) {
  final wanted = name.trim().toLowerCase();
  final credits = details['credits'];
  for (final list in [
    if (credits is Map) ...[credits['cast'], credits['crew']],
    details['createdBy'],
  ]) {
    if (list is! List) continue;
    for (final person in list.whereType<Map>()) {
      final id = person['id'], label = person['name'];
      if (id is int &&
          label is String &&
          label.trim().toLowerCase() == wanted) {
        return id;
      }
    }
  }
  return null;
}

/// Identifiant TMDB d'une personne du serveur, pour ouvrir sa page. Plex ne
/// le donne jamais, Jellyfin pas toujours : il se lit alors dans Seerr, au
/// générique de ses titres (sans homonyme possible), puis par son nom.
final personTmdbProvider = FutureProvider.autoDispose
    .family<int?, ({String id, String name})>((ref, key) async {
  final api = ref.read(jellyApiProvider);
  final newClient = ref.read(entityClientProvider);
  var name = key.name;
  try {
    final person = (await api.usersUserIdItemsItemIdGet(itemId: key.id)).body;
    if (person is PersonModel) {
      if (person.name.isNotEmpty) name = person.name;
      for (final MapEntry(:key, :value)
          in (person.providerIds ?? const <String, dynamic>{}).entries) {
        if (key.toLowerCase() != 'tmdb') continue;
        if (int.tryParse('$value') case final id?) return id;
      }
    }
  } catch (_) {
    // Le nom suffit pour chercher dans Seerr.
  }
  if (name.trim().isEmpty) return null;
  final client = newClient();
  if (client == null) return null;

  Future<int?> search() async {
    try {
      final titles = await api.itemsGet(
          personIds: [key.id],
          recursive: true,
          limit: 3,
          fields: [ItemFields.providerids],
          includeItemTypes: [BaseItemKind.movie, BaseItemKind.series]);
      for (final item in (titles.body?.items ?? const []).take(3)) {
        final id = int.tryParse(item.overview.tmdbId ?? '');
        if (id == null) continue;
        try {
          final details =
              await client.get('${item is SeriesModel ? 'tv' : 'movie'}/$id');
          if (personIn(details, name) case final found?) return found;
        } on DiscoveryUnavailable {
          // Titre inconnu de Seerr : le suivant.
        }
      }
    } catch (_) {
      // Filmographie illisible : le nom.
    }
    final found = await client.get('search',
        query: {'query': Uri.encodeComponent(name.trim()), 'page': '1'});
    final people = found['results'];
    return people is! List
        ? null
        : personIn({
            'createdBy': [
              for (final p in people)
                if (p is Map && p['mediaType'] == 'person') p
            ]
          }, name);
  }

  try {
    return await search().timeout(const Duration(seconds: 10));
  } catch (_) {
    return null;
  } finally {
    client.close();
  }
});

/// Ce que Jellyfin range sous un studio ou une chaîne (même nom que dans
/// TMDB, dont viennent ses métadonnées), du plus récent au plus ancien :
/// toute la bibliothèque, pas seulement les pages de catalogue chargées.
final entityLibraryProvider = FutureProvider.autoDispose
    .family<List<ItemBaseModel>, ({String name, bool series})>(
        (ref, key) async {
  final api = ref.read(jellyApiProvider);
  final studios = await api.studiosGet(
      searchTerm: key.name, enableImages: false, limit: 20);
  final ids = [
    for (final s in studios.body?.items ?? const <BaseItemDto>[])
      if (s.id != null && s.name?.toLowerCase() == key.name.toLowerCase()) s.id!
  ];
  if (ids.isEmpty) return const [];
  final items = await api.usersUserIdItemsGet(
      studioIds: ids,
      recursive: true,
      // Une chaîne ne diffuse que des séries ; un studio fait les deux.
      includeItemTypes: [
        if (!key.series) BaseItemKind.movie,
        BaseItemKind.series
      ],
      sortBy: [ItemSortBy.premieredate],
      sortOrder: [SortOrder.descending],
      fields: [ItemFields.providerids],
      enableUserData: true,
      limit: 300);
  return [
    for (final item in items.body?.items ?? const <BaseItemDto>[])
      ItemBaseModel.fromBaseDto(item, ref)
  ];
});
