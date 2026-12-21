import 'dart:math';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/plex/plex_call.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_items.dart';
import 'package:kinos/util/request_pacing.dart';

/// Une bibliothèque de Plex et ce qu'on y cherche.
typedef PlexSource = ({String key, int type});

/// Où chercher.
sealed class PlexScope {
  const PlexScope();
}

/// Dans des bibliothèques entières : Plex filtre et trie.
class PlexSections extends PlexScope {
  const PlexSections(this.sources);
  final List<PlexSource> sources;
}

/// Dans ce que contient un titre (série, saison, collection).
class PlexChildren extends PlexScope {
  const PlexChildren(this.id);
  final String id;
}

/// Ces titres-là, dans cet ordre.
class PlexIds extends PlexScope {
  const PlexIds(this.ids);
  final List<String> ids;
}

/// Ce qu'ont fait ces personnes.
class PlexPeople extends PlexScope {
  const PlexPeople(this.keys);
  final List<String> keys;
}

/// Ce que les titres doivent avoir. [remote] le demande à Plex ; [accepts] le
/// vérifie ici, pour les listes que Plex ne sait pas filtrer.
class PlexFilter {
  const PlexFilter(
      {this.genres = const [],
      this.studios = const [],
      this.ratings = const [],
      this.years = const [],
      this.played,
      this.resumable = false,
      this.minRating,
      this.savedSince,
      this.title});

  final List<String> genres;
  final List<String> studios;
  final List<String> ratings;
  final List<String> years;
  final bool? played;
  final bool resumable;
  final String? minRating;

  /// En secondes, comme Plex.
  final int? savedSince;
  final String? title;

  /// `>` veut dire « au moins » chez Plex. Un opérateur qu'il ne connaît pas
  /// est ignoré, et rend toute la bibliothèque : ne rien ajouter ici sans
  /// l'avoir essayé sur un vrai serveur.
  Map<String, String> get remote => {
        if (genres.isNotEmpty)
          'genre':
              {for (final name in genres) ...plexGenreNames(name)}.join(','),
        // Une virgule dans un nom séparerait deux studios.
        if (studios.isNotEmpty)
          'studio': studios.map(Uri.encodeComponent).join(','),
        if (ratings.isNotEmpty) 'contentRating': ratings.join(','),
        if (years.isNotEmpty) 'year': years.join(','),
        if (played != null) 'unwatched': played! ? '0' : '1',
        if (resumable) 'inProgress': '1',
        if (minRating != null) 'audienceRating>': minRating!,
        if (savedSince != null) 'updatedAt>': '$savedSince',
        if (title != null) 'title': title!,
      };

  bool accepts(PlexJson item) {
    bool among(List<String> wanted, Object? value) =>
        wanted.isEmpty ||
        wanted.any((w) => w.toLowerCase() == '$value'.toLowerCase());
    if (genres.isNotEmpty) {
      final wanted = genres.map(plexGenre).toSet();
      final own = switch (item['Genre']) {
        final List list => [
            for (final genre in list)
              if (genre is Map) plexGenre('${genre['tag']}')
          ],
        _ => const <String>[],
      };
      if (!own.any(wanted.contains)) return false;
    }
    if (!among(studios, item['studio']) ||
        !among(ratings, item['contentRating']) ||
        !among(years, item['year'])) {
      return false;
    }
    if (played != null && _isPlayed(item) != played) return false;
    if (resumable && (_num(item['viewOffset']) ?? 0) <= 0) return false;
    if (minRating != null &&
        (_num(item['audienceRating']) ?? 0) < num.parse(minRating!)) {
      return false;
    }
    if (savedSince != null && (_num(item['updatedAt']) ?? 0) < savedSince!) {
      return false;
    }
    return title == null ||
        '${item['title']}'.toLowerCase().contains(title!.toLowerCase());
  }

  static bool _isPlayed(PlexJson item) {
    final leaves = _num(item['leafCount']);
    return leaves == null
        ? (_num(item['viewCount']) ?? 0) > 0
        : leaves > 0 && (_num(item['viewedLeafCount']) ?? 0) >= leaves;
  }
}

num? _num(Object? value) =>
    value is num ? value : num.tryParse('${value ?? ''}');

/// Un tri de Plex, et la valeur qu'il regarde : elle sert à réunir des listes
/// que Plex a triées chacune de son côté.
typedef PlexSort = ({String field, bool descending});

const _sorts = {
  'sortname': 'titleSort',
  'name': 'titleSort',
  'datecreated': 'addedAt',
  'datelastcontentadded': 'addedAt',
  'premieredate': 'originallyAvailableAt',
  'productionyear': 'year',
  'communityrating': 'audienceRating',
  'criticrating': 'rating',
  'dateplayed': 'lastViewedAt',
  'playcount': 'viewCount',
  'runtime': 'duration',
  'officialrating': 'contentRating',
  'random': 'random',
  'seriessortname': 'show.titleSort',
  'parentindexnumber': 'season.index',
  'indexnumber': 'episode.index',
};

/// Ces tris n'ont pas d'équivalent. Un ordre un peu différent ne trompe
/// personne : ils sont ignorés.
const _ignoredSorts = {'isfolder', 'isfavoriteorliked'};
const _episodeSorts = {'show.titleSort', 'season.index', 'episode.index'};

Comparable<Object> _sortValue(PlexJson item, String field) {
  String text(Object? value) => '${value ?? ''}'.toLowerCase();
  return switch (field) {
    'titleSort' => text(item['titleSort'] ?? item['title']),
    'show.titleSort' => text(item['grandparentTitle'] ?? item['title']),
    'season.index' => _num(item['parentIndex']) ?? 0,
    'episode.index' => _num(item['index']) ?? 0,
    'originallyAvailableAt' => text(item[field]),
    'contentRating' => text(item[field]),
    _ => _num(item[field]) ?? -1,
  } as Comparable<Object>;
}

int _compare(PlexJson a, PlexJson b, List<PlexSort> sorts) {
  for (final (:field, :descending) in sorts) {
    final order = _sortValue(a, field).compareTo(_sortValue(b, field));
    if (order != 0) return descending ? -order : order;
  }
  return 0;
}

const _types = {'movie': 1, 'series': 2, 'season': 3, 'episode': 4};
const _typeNames = {1: 'movie', 2: 'show', 3: 'season', 4: 'episode'};
const _collectionType = 18;

/// Ces types n'existent pas dans les bibliothèques que Kinos montre : une
/// liste vide est la bonne réponse. Une liste de lecture, elle, existe chez
/// Plex : la demander est un oubli de notre part.
const _refusedTypes = {'playlist'};

/// Les champs que Plex ne donne que sur une fiche.
const _peopleFields = {'people', 'chapters'};
const _sourceFields = {'mediastreams', 'mediasources'};

/// Combien de titres Plex rend d'un coup.
const _pageSize = 500;
const _idsPerRequest = 50;

/// Les paramètres de `/Items` compris ici.
const plexItemsParameters = {
  'userid', 'parentid', 'ids', 'personids', 'includeitemtypes', //
  'recursive', 'startindex', 'limit', 'sortby', 'sortorder', //
  'genres', 'genreids', 'years', 'studioids', 'officialratings', //
  'tags', 'filters', 'isplayed', 'isfavorite', 'ismissing', //
  'mincommunityrating', 'mindatelastsaved', 'searchterm', 'fields', //
  // Sans effet sur ce que contient la liste.
  'enableimages', 'enableimagetypes', 'imagetypes', 'imagetypelimit', //
  'enableuserdata', 'enabletotalrecordcount', 'collapseboxsetitems', //
};

/// Une demande de `/Items`, dans les mots de Plex.
typedef PlexQuery = ({
  PlexScope scope,
  PlexFilter filter,

  /// Les types gardés, pour les listes que Plex mélange. Vide : tous.
  Set<int> types,
  List<PlexSort> sorts,
  int start,
  int? limit,

  /// Relire chaque titre en entier (personnes, chapitres), et ses fichiers.
  bool full,
  bool sources,
});

/// Ce que [call] veut de chaque titre : la fiche entière, et ses fichiers.
({bool full, bool sources}) plexDetail(PlexCall call) {
  final fields = {for (final field in call.all('fields')) field.toLowerCase()};
  final sources = fields.any(_sourceFields.contains);
  return (
    full: sources || fields.any(_peopleFields.contains),
    sources: sources
  );
}

/// Traduit [call]. [libraries] : les bibliothèques du serveur.
PlexQuery plexQuery(PlexCall call, List<PlexJson> libraries) {
  if (call.flag('isFavorite') ?? false) {
    throw const PlexUnsupported('isFavorite');
  }
  if (call.flag('isMissing') ?? false) throw const PlexUnsupported('isMissing');
  if (call.all('tags').isNotEmpty) throw const PlexUnsupported('tags');

  final flags = {for (final f in call.all('filters')) f.toLowerCase()};
  final unknown = flags.difference({'isplayed', 'isunplayed', 'isresumable'});
  if (unknown.isNotEmpty) throw PlexUnsupported('filters $unknown');
  final played = flags.contains('isplayed');
  final unplayed = flags.contains('isunplayed');

  final genres = [
    ...call.all('genres'),
    for (final id in call.all('genreIds')) plexGenreOf(id) ?? id,
  ];
  final studios = [
    for (final id in call.all('studioIds')) plexStudioOf(id) ?? id
  ];

  final kinds = {
    for (final kind in call.all('includeItemTypes')) kind.toLowerCase()
  };
  if (kinds.isNotEmpty && kinds.every(_refusedTypes.contains)) {
    throw PlexUnsupported('$kinds');
  }
  final search = call.one('searchTerm')?.trim();
  var types = {
    for (final kind in kinds)
      if (kind == 'boxset')
        _collectionType
      else if (_types[kind] case final type?)
        type
  };

  final parent = call.one('parentId');
  if (parent != null) {
    if (plexGenreOf(parent) case final genre?) genres.add(genre);
    if (plexStudioOf(parent) case final studio?) studios.add(studio);
  }

  PlexScope scope;
  if (call.all('ids') case final ids when ids.isNotEmpty) {
    scope = PlexIds(ids);
  } else if (call.all('personIds') case final people when people.isNotEmpty) {
    scope = PlexPeople([for (final id in people) plexPersonKey(id) ?? id]);
  } else if (parent != null &&
      plexSectionKey(parent) == null &&
      plexGenreOf(parent) == null &&
      plexStudioOf(parent) == null) {
    scope = PlexChildren(parent);
  } else {
    final key = parent == null ? null : plexSectionKey(parent);
    if (kinds.isEmpty) {
      // Une recherche sans type trouve aussi les épisodes.
      types = {1, 2, if (search != null && search.isNotEmpty) 4};
    }
    scope = PlexSections([
      for (final type in types)
        for (final library in libraries)
          if ((key == null || '${library['key']}' == key) &&
              (type == _collectionType ||
                  (library['type'] == 'movie') == (type == 1)))
            (key: '${library['key']}', type: type)
    ]);
    if (key != null && !libraries.any((l) => '${l['key']}' == key)) {
      throw PlexFailure('/library/sections/$key', 404);
    }
  }

  final (:full, :sources) = plexDetail(call);
  final orders = call.all('sortOrder');
  final sorts = <PlexSort>[];
  for (final (index, name) in call.all('sortBy').indexed) {
    final key = name.toLowerCase();
    if (_ignoredSorts.contains(key)) continue;
    final field = _sorts[key];
    if (field == null) throw PlexUnsupported('sortBy $name');
    if (sorts.any((sort) => sort.field == field)) continue;
    if (_episodeSorts.contains(field) &&
        types.difference(const {4}).isNotEmpty) {
      continue;
    }
    // Un seul ordre vaut pour tous les tris, comme chez Jellyfin.
    final order = orders.isEmpty
        ? null
        : index < orders.length
            ? orders[index]
            : orders.last;
    sorts.add((field: field, descending: order?.toLowerCase() == 'descending'));
  }

  final since = DateTime.tryParse(call.one('minDateLastSaved') ?? '');
  return (
    scope: scope,
    filter: PlexFilter(
        genres: genres,
        studios: studios,
        ratings: call.all('officialRatings'),
        years: call.all('years'),
        played: call.flag('isPlayed') ?? (played == unplayed ? null : played),
        resumable: flags.contains('isresumable'),
        minRating: call.one('minCommunityRating'),
        savedSince:
            since == null ? null : since.toUtc().millisecondsSinceEpoch ~/ 1000,
        title: search == null || search.isEmpty ? null : search),
    types: kinds.isEmpty ? const {} : types,
    sorts: sorts,
    start: call.number('startIndex') ?? 0,
    limit: call.number('limit'),
    full: full,
    sources: sources,
  );
}

/// Lit les titres d'un serveur Plex.
class PlexLibrary {
  PlexLibrary(this.plex, this.machineId, {Random? random})
      : _random = random ?? Random();

  final PlexClient plex;
  final String machineId;
  final Random _random;

  /// L'index relit toute la bibliothèque : il laisse des places aux rangées
  /// que la personne regarde.
  final _bulk = RequestGate(3);

  Future<List<PlexJson>>? _libraries;

  /// Les bibliothèques de films et de séries, gardées pour la session.
  /// [refresh] les relit.
  Future<List<PlexJson>> libraries({bool refresh = false}) {
    final known = _libraries;
    if (known != null && !refresh) return known;
    final reading = plex.get('/library/sections/all').then((answer) =>
        plexList(answer, 'Directory').where(isPlexLibrary).toList());
    _libraries = reading;
    // Un échec n'est pas gardé.
    reading.then<void>((_) {}, onError: (_) {
      if (identical(_libraries, reading)) _libraries = null;
    });
    return reading;
  }

  BaseItemDto dto(PlexJson item, {bool sources = false}) =>
      plexItem(item, machineId: machineId, sources: sources);

  BaseItemDtoQueryResult result(Iterable<PlexJson> items,
          {int? total, int start = 0, bool sources = false}) =>
      BaseItemDtoQueryResult(
          items: [for (final item in items) dto(item, sources: sources)],
          totalRecordCount: total ?? items.length,
          startIndex: start);

  /// Répond à `/Items`.
  Future<BaseItemDtoQueryResult> items(PlexCall call) async =>
      run(plexQuery(call, await libraries()));

  Future<BaseItemDtoQueryResult> run(PlexQuery query) async {
    final (:items, :total) = await _read(query);
    final complete = query.full && query.scope is! PlexIds
        ? await titles([for (final item in items) '${item['ratingKey']}'])
        : items;
    final answer = result(complete,
        total: total, start: query.start, sources: query.sources);
    // Une bibliothèque, une personne ou un genre se demandent aussi par
    // identifiant.
    final others = switch (query.scope) {
      PlexIds(:final ids) => ids.where((id) => !_ratingKey.hasMatch(id)),
      _ => const <String>[],
    };
    if (others.isEmpty) return answer;
    return BaseItemDtoQueryResult(
        items: [...?answer.items, for (final id in others) await item(id)],
        totalRecordCount: total + others.length,
        startIndex: query.start);
  }

  /// Répond à `/Items/{id}` : une fiche entière, ses fichiers et ses pistes.
  Future<BaseItemDto> item(String id) async {
    if (plexSectionKey(id) case final key?) {
      final library = (await libraries())
          .where((library) => '${library['key']}' == key)
          .firstOrNull;
      if (library == null) throw PlexFailure('/library/sections/$key', 404);
      return plexView(library, machineId: machineId);
    }
    if (plexPersonKey(id) case final key?) {
      final path = '/library/people/$key';
      final person = plexList(await plex.get(path), 'Directory').firstOrNull;
      if (person == null) throw PlexFailure(path, 404);
      return plexPerson(person, machineId: machineId);
    }
    if (plexGenreOf(id) case final genre?) {
      return BaseItemDto(id: id, name: genre, type: BaseItemKind.genre);
    }
    if (plexStudioOf(id) case final studio?) {
      return BaseItemDto(id: id, name: studio, type: BaseItemKind.studio);
    }
    return dto(await title(id), sources: true);
  }

  Future<({List<PlexJson> items, int total})> _read(PlexQuery query) async {
    final scope = query.scope;
    if (scope is PlexSections &&
        !scope.sources.any((s) => s.type == _collectionType)) {
      return _fromSections(scope.sources, query);
    }
    final all = switch (scope) {
      PlexIds(:final ids) => await titles(ids),
      PlexChildren(:final id) => await children(id, deep: query.types),
      PlexPeople(:final keys) => await filmography(keys),
      PlexSections(:final sources) => [
          for (final source in sources)
            ...source.type == _collectionType
                ? await pages('/library/sections/${source.key}/collections')
                : await pages('/library/sections/${source.key}/all',
                    query: {'type': '${source.type}'})
        ],
    };
    final wanted = {for (final type in query.types) _typeNames[type]};
    final items = [
      for (final item in all)
        if (isPlexTitle(item) &&
            (query.types.isEmpty ||
                wanted.contains(item['type']) ||
                (item['type'] == 'collection' &&
                    query.types.contains(_collectionType))) &&
            query.filter.accepts(item))
          item
    ];
    if (query.sorts.firstOrNull?.field == 'random') {
      items.shuffle(_random);
    } else if (query.sorts.isNotEmpty) {
      // `List.sort` peut changer l'ordre des égaux.
      final ranked = items.indexed.toList()
        ..sort((a, b) {
          final order = _compare(a.$2, b.$2, query.sorts);
          return order != 0 ? order : a.$1.compareTo(b.$1);
        });
      items.setAll(0, [for (final (_, item) in ranked) item]);
    }
    final page = items.skip(query.start);
    return (
      items: (query.limit == null ? page : page.take(query.limit!)).toList(),
      total: items.length
    );
  }

  Future<({List<PlexJson> items, int total})> _fromSections(
      List<PlexSource> sources, PlexQuery query) async {
    final PlexQuery(:start, :limit, :sorts) = query;
    if (sources.isEmpty) return (items: const <PlexJson>[], total: 0);
    final random = sorts.firstOrNull?.field == 'random';

    Future<({List<PlexJson> items, int total})> read(
        PlexSource source, int from, int? count) {
      return page('/library/sections/${source.key}/all',
          start: from,
          limit: count,
          query: {
            'type': '${source.type}',
            // Les listes n'ont pas les identifiants des autres sites sans ça.
            'includeGuids': '1',
            ...query.filter.remote,
            if (sorts.isNotEmpty)
              'sort': [
                for (final (:field, :descending) in sorts)
                  descending ? '$field:desc' : field
              ].join(','),
          },
          section: source.key);
    }

    if (sources.length == 1) return read(sources.single, start, limit);

    if (sorts.isEmpty) {
      // Une bibliothèque après l'autre.
      final items = <PlexJson>[];
      var total = 0;
      for (final source in sources) {
        final from = max(0, start - total);
        final left = limit == null ? null : limit - items.length;
        final part = await read(source, from, left);
        items.addAll(part.items);
        total += part.total;
      }
      return (items: items, total: total);
    }

    // Chaque bibliothèque est déjà triée : on prend à chaque fois la tête qui
    // vient en premier. La page suivante relit depuis le début, sans trou.
    final parts = await Future.wait([
      for (final source in sources)
        read(source, 0, limit == null ? null : start + limit)
    ]);
    final total = parts.fold(0, (sum, part) => sum + part.total);
    final heads = List.filled(parts.length, 0);
    // Au hasard, une grande bibliothèque pèse plus qu'une petite.
    final weights = [for (final part in parts) part.total];
    final items = <PlexJson>[];
    while (limit == null || items.length < start + limit) {
      final open = [
        for (final (i, part) in parts.indexed)
          if (heads[i] < part.items.length) i
      ];
      if (open.isEmpty) break;
      int next;
      if (random) {
        final sum = open.fold(0, (sum, i) => sum + max(1, weights[i]));
        var drawn = _random.nextInt(sum);
        next = open.firstWhere((i) {
          drawn -= max(1, weights[i]);
          return drawn < 0;
        });
        weights[next]--;
      } else {
        next = open.reduce((a, b) => _compare(parts[a].items[heads[a]],
                    parts[b].items[heads[b]], sorts) <=
                0
            ? a
            : b);
      }
      items.add(parts[next].items[heads[next]++]);
    }
    return (items: items.skip(start).toList(), total: total);
  }

  /// Une partie d'une liste ; [limit] nul la lit jusqu'au bout. Un titre
  /// n'y dit pas toujours sa bibliothèque : [section] la donne.
  Future<({List<PlexJson> items, int total})> page(String path,
      {Map<String, String> query = const {},
      int start = 0,
      int? limit,
      String? section}) async {
    final items = <PlexJson>[];
    var total = 0;
    do {
      final size = limit == null
          ? _pageSize
          : min(_pageSize, max(0, limit - items.length));
      final answer = await plex.get(path,
          query: query, start: start + items.length, size: size);
      final part = plexList(answer, 'Metadata');
      total = (_num(answer['totalSize']) ?? _num(answer['size']) ?? part.length)
          .toInt();
      items.addAll([
        for (final item in part)
          if (section == null || item['librarySectionID'] != null)
            item
          else
            {...item, 'librarySectionID': section}
      ]);
      // Une page vide : la liste a raccourci pendant la lecture.
      if (part.isEmpty) break;
    } while (start + items.length < total &&
        (limit == null || items.length < limit));
    return (items: items, total: total);
  }

  Future<List<PlexJson>> pages(String path,
          {Map<String, String> query = const {}}) async =>
      (await page(path, query: query)).items;

  static final _ratingKey = RegExp(r'^\d+$');

  /// Les fiches entières de [ids], dans cet ordre. Un titre disparu manque.
  Future<List<PlexJson>> titles(List<String> ids) async {
    final wanted = {
      for (final id in ids)
        if (_ratingKey.hasMatch(id)) id
    }.toList();
    final groups = [
      for (var i = 0; i < wanted.length; i += _idsPerRequest)
        wanted.sublist(i, min(i + _idsPerRequest, wanted.length))
    ];
    final found = <String, PlexJson>{};
    Future<PlexJson> read(List<String> group) =>
        plex.get('/library/metadata/${group.join(',')}', query: _whole);
    await Future.wait([
      for (final group in groups)
        () async {
          try {
            for (final item in plexList(
                await (groups.length == 1
                    ? read(group)
                    : _bulk.run(() => read(group))),
                'Metadata')) {
              found['${item['ratingKey']}'] = item;
            }
          } on PlexFailure catch (error) {
            // Aucun de ces titres n'existe plus.
            if (error.statusCode != 404) rethrow;
          }
        }()
    ]);
    return [
      for (final id in wanted)
        if (found[id] case final item?) item
    ];
  }

  static const _whole = {'includeGuids': '1', 'includeChapters': '1'};

  /// Une fiche entière. [PlexFailure] 404 si le titre n'existe pas.
  Future<PlexJson> title(String id) async {
    if (!_ratingKey.hasMatch(id)) {
      throw PlexFailure('/library/metadata/$id', 404);
    }
    final path = '/library/metadata/$id';
    final item =
        plexList(await plex.get(path, query: _whole), 'Metadata').firstOrNull;
    if (item == null) throw PlexFailure(path, 404);
    return item;
  }

  /// Ce que contient le titre [id]. [deep] : les types demandés ; les épisodes
  /// d'une série sont un étage plus bas que ses saisons.
  Future<List<PlexJson>> children(String id, {Set<int> deep = const {}}) async {
    final parent = await title(id);
    return switch (parent['type']) {
      'collection' => await pages('/library/collections/$id/children',
          query: const {'includeGuids': '1'}),
      'show' when deep.contains(4) => await pages(
          '/library/metadata/$id/allLeaves',
          query: const {'includeGuids': '1'}),
      'show' => await seasons(id),
      'season' => await pages('/library/metadata/$id/children',
          query: const {'includeGuids': '1'}),
      _ => const <PlexJson>[],
    };
  }

  /// Les saisons de la série [id], sans l'entrée « tous les épisodes ».
  Future<List<PlexJson>> seasons(String id) async => [
        for (final season in await pages('/library/metadata/$id/children',
            query: const {'excludeAllLeaves': '1', 'includeGuids': '1'}))
          if (season['type'] == 'season') season
      ];

  /// Les titres des personnes [keys], une fois chacun.
  Future<List<PlexJson>> filmography(List<String> keys) async {
    final seen = <Object?>{};
    return [
      for (final part in await Future.wait([
        for (final key in keys)
          pages('/library/people/$key/media',
              query: const {'includeGuids': '1'})
      ]))
        for (final item in part)
          if (seen.add(item['ratingKey'])) item
    ];
  }
}

/// La liste [name] d'une réponse de Plex, vide si elle n'y est pas.
List<PlexJson> plexList(PlexJson answer, String name) => switch (answer[name]) {
      final List list => list.whereType<PlexJson>().toList(),
      _ => const [],
    };
