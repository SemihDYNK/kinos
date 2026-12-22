import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/plex/plex_call.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_images.dart';
import 'package:kinos/plex/plex_items.dart';
import 'package:kinos/plex/plex_query.dart';

/// Demandé par Kinos, sans effet sur ce que contient la réponse.
const _harmless = {
  'userid', 'fields', 'enableimages', 'enableimagetypes', //
  'imagetypelimit', 'enableuserdata', 'enabletotalrecordcount', //
};

/// Les genres, studios et années n'ont de titres que dans ces listes.
const _listed = {
  ..._harmless,
  'parentid', 'includeitemtypes', 'sortby', 'sortorder', //
  'searchterm', 'startindex', 'limit', //
};

/// Combien d'épisodes récents lire pour remplir « Ajouts récents », et au plus.
const _latestStep = 100;
const _latestMost = 400;
const _defaultLatest = 20;

/// Les fiches, les rangées et la recherche de Kinos, depuis un serveur Plex.
class PlexBrowse {
  PlexBrowse(this.library);

  final PlexLibrary library;
  PlexClient get _plex => library.plex;

  late final List<PlexRoute> routes = [
    PlexRoute('GET', 'shows/nextup', _nextUp, known: {
      ..._harmless,
      'parentid', 'limit', 'startindex', //
      // Plex a sa propre durée d'oubli.
      'nextupdatecutoff',
      'enableresumable', 'enablerewatching', 'disablefirstepisode', //
    }),
    PlexRoute('GET', 'shows/*/seasons', _seasons,
        known: {..._harmless, 'ismissing'}),
    PlexRoute('GET', 'shows/*/episodes', _episodes, known: {
      ..._harmless,
      'season', 'seasonid', 'adjacentto', 'ismissing', //
      'startindex', 'limit', //
    }),
    PlexRoute('GET', 'useritems/resume', _resume, known: {
      ..._harmless,
      'parentid', 'limit', 'startindex', 'mediatypes', 'includeitemtypes', //
    }),
    PlexRoute('GET', 'users/*/items/latest', _latest,
        known: {..._harmless, 'parentid', 'limit', 'includeitemtypes'}),
    PlexRoute('GET', 'items/filters2', _filters, known: _listed),
    PlexRoute('GET', 'items/*/similar', _similar,
        known: {..._harmless, 'limit'}),
    PlexRoute('GET', 'items/*/specialfeatures', _extras, known: _harmless),
    // Plex a le générique de certaines séries, pas des films.
    PlexRoute(
        'GET',
        'items/*/themesongs',
        (call) async => ThemeMediaResult(
            items: const [], totalRecordCount: 0, ownerId: call.ids.first),
        known: {..._harmless, 'inheritfromparent'}),
    PlexRoute('GET', 'items/*/remoteimages', _otherImages, known: {
      'type', 'limit', 'includealllanguages', //
    }),
    PlexRoute('GET', 'genres', _genres, known: _listed),
    PlexRoute('GET', 'studios', _studios, known: _listed),
    PlexRoute('GET', 'years', _years, known: {..._listed, 'recursive'}),
    PlexRoute('GET', 'persons', _persons,
        known: {..._harmless, 'limit', 'searchterm', 'persontypes'}),
    PlexRoute('GET', 'persons/*', _person, known: _harmless),
    PlexRoute('GET', 'localization/cultures', (_) async => _cultures),
  ];

  static void _refuseMissing(PlexCall call) {
    if (call.flag('isMissing') ?? false) {
      throw const PlexUnsupported('isMissing');
    }
  }

  static List<T> _cut<T>(List<T> items, PlexCall call) {
    final page = items.skip(call.number('startIndex') ?? 0);
    final limit = call.number('limit');
    return (limit == null ? page : page.take(limit)).toList();
  }

  Future<BaseItemDtoQueryResult> _seasons(PlexCall call) async {
    _refuseMissing(call);
    return library.result(await library.seasons(call.ids.first));
  }

  Future<BaseItemDtoQueryResult> _episodes(PlexCall call) async {
    _refuseMissing(call);
    final season = call.number('season');
    final seasonId = call.one('seasonId');
    final adjacent = call.one('adjacentTo');
    var episodes = seasonId != null
        ? await library.pages('/library/metadata/$seasonId/children',
            query: const {'includeGuids': '1'})
        : await library.pages('/library/metadata/${call.ids.first}/allLeaves',
            query: const {'includeGuids': '1'});
    episodes = [
      for (final episode in episodes)
        if (episode['type'] == 'episode' &&
            (seasonId != null ||
                season == null ||
                episode['parentIndex'] == season))
          episode
    ];
    if (adjacent != null) {
      final at = episodes.indexWhere((e) => '${e['ratingKey']}' == adjacent);
      episodes = at < 0
          ? const []
          : episodes.sublist(
              at == 0 ? 0 : at - 1, (at + 2).clamp(0, episodes.length));
    }
    return _whole(call, episodes);
  }

  /// La partie demandée de [items], relue en entier si [call] veut les
  /// personnes ou les fichiers.
  Future<BaseItemDtoQueryResult> _whole(
      PlexCall call, List<PlexJson> items) async {
    final (:full, :sources) = plexDetail(call);
    final part = _cut(items, call);
    return library.result(
        full
            ? await library
                .titles([for (final item in part) '${item['ratingKey']}'])
            : part,
        total: items.length,
        start: call.number('startIndex') ?? 0,
        sources: sources);
  }

  /// Vrai si [item] est dans la bibliothèque [parent] (`section-…`).
  static bool _inside(PlexJson item, String? parent) =>
      parent == null || '${item['librarySectionID']}' == plexSectionKey(parent);

  Future<BaseItemDtoQueryResult> _nextUp(PlexCall call) async {
    final parent = call.one('parentId');
    return _whole(call, [
      for (final item in await library
          .pages('/library/onDeck', query: const {'includeGuids': '1'}))
        // Un épisode entamé est déjà dans « Continuer à regarder ».
        if (item['type'] == 'episode' &&
            (item['viewOffset'] ?? 0) == 0 &&
            _inside(item, parent))
          item
    ]);
  }

  Future<BaseItemDtoQueryResult> _resume(PlexCall call) async {
    final media = [for (final m in call.all('mediaTypes')) m.toLowerCase()];
    if (media.isNotEmpty && !media.contains('video')) {
      return library.result(const []);
    }
    final parent = call.one('parentId');
    final key = parent == null ? null : plexSectionKey(parent);
    final kinds = {
      for (final kind in call.all('includeItemTypes')) kind.toLowerCase()
    };
    final (:full, :sources) = plexDetail(call);
    return library.run((
      scope: PlexSections([
        for (final section in await library.libraries())
          if (parent == null || '${section['key']}' == key)
            if (kinds.isEmpty ||
                kinds
                    .contains(section['type'] == 'movie' ? 'movie' : 'episode'))
              (
                key: '${section['key']}',
                type: section['type'] == 'movie' ? 1 : 4
              )
      ]),
      filter: const PlexFilter(resumable: true),
      types: const {},
      sorts: const [(field: 'lastViewedAt', descending: true)],
      start: call.number('startIndex') ?? 0,
      limit: call.number('limit'),
      full: full,
      sources: sources,
    ));
  }

  /// Les derniers ajouts. Plusieurs épisodes d'une série ne font qu'une carte,
  /// celle de la série, comme chez Jellyfin.
  Future<List<BaseItemDto>> _latest(PlexCall call) async {
    final limit = call.number('limit') ?? _defaultLatest;
    final parent = call.one('parentId');
    final key = parent == null ? null : plexSectionKey(parent);
    final kinds = {
      for (final kind in call.all('includeItemTypes')) kind.toLowerCase()
    };
    final found = <({num added, PlexJson item, int count})>[];
    for (final section in await library.libraries()) {
      if (parent != null && '${section['key']}' != key) continue;
      final movies = section['type'] == 'movie';
      if (kinds.isNotEmpty &&
          !kinds.any(movies
              ? const {'movie'}.contains
              : const {'series', 'episode'}.contains)) {
        continue;
      }
      num added(PlexJson item) => item['addedAt'] as num? ?? 0;
      Future<List<PlexJson>> newest(int start, int count) async =>
          (await library.page('/library/sections/${section['key']}/all',
                  query: {
                    'type': movies ? '1' : '4',
                    'sort': 'addedAt:desc',
                    'includeGuids': '1',
                  },
                  start: start,
                  limit: count,
                  section: '${section['key']}'))
              .items;
      if (movies) {
        found.addAll([
          for (final item in await newest(0, limit))
            (added: added(item), item: item, count: 1)
        ]);
        continue;
      }
      // Une saison entière compte pour une carte : on lit jusqu'à en avoir
      // assez.
      final series = <String, ({num added, PlexJson item, int count})>{};
      for (var start = 0;
          start < _latestMost && series.length < limit;
          start += _latestStep) {
        final part = await newest(start, _latestStep);
        for (final item in part) {
          final id = '${item['grandparentRatingKey']}';
          final known = series[id];
          series[id] = known == null
              ? (added: added(item), item: item, count: 1)
              : (added: known.added, item: known.item, count: known.count + 1);
        }
        if (part.length < _latestStep) break;
      }
      found.addAll(series.values);
    }
    found.sort((a, b) => b.added.compareTo(a.added));
    final shown = found.take(limit).toList();
    final (:full, :sources) = plexDetail(call);
    String card(({num added, PlexJson item, int count}) entry) =>
        '${entry.item[entry.count > 1 ? 'grandparentRatingKey' : 'ratingKey']}';
    final reread = {
      for (final item in await library.titles([
        for (final entry in shown)
          if (full || entry.count > 1) card(entry)
      ]))
        '${item['ratingKey']}': item
    };
    return [
      for (final entry in shown)
        library.dto(reread[card(entry)] ?? entry.item, sources: sources)
    ];
  }

  Future<BaseItemDtoQueryResult> _similar(PlexCall call) async {
    final limit = call.number('limit');
    final (:items, :total) = await library.page(
        '/library/metadata/${call.ids.first}/similar',
        query: {'includeGuids': '1', if (limit != null) 'count': '$limit'},
        limit: limit ?? _latestStep);
    final titles = items.where(isPlexTitle).toList();
    return library.result(limit == null ? titles : titles.take(limit),
        total: total);
  }

  Future<List<BaseItemDto>> _extras(PlexCall call) async => [
        for (final item in await library
            .pages('/library/metadata/${call.ids.first}/extras'))
          if (isPlexTitle(item)) library.dto(item, sources: true)
      ];

  Future<RemoteImageResult> _otherImages(PlexCall call) async {
    final id = call.ids.first;
    final type = ImageType.values.firstWhere(
        (type) => type.value?.toLowerCase() == call.one('type')?.toLowerCase(),
        orElse: () => ImageType.swaggerGeneratedUnknown);
    final images = plexPersonKey(id) != null
        ? const <PlexImage>[]
        : await plexOtherImages(_plex, id, type, limit: call.number('limit'));
    return RemoteImageResult(images: [
      for (final (:url, :provider) in images)
        RemoteImageInfo(url: url, providerName: provider, type: type)
    ], totalRecordCount: images.length);
  }

  /// Les valeurs d'une liste de Plex (`genre`, `studio`…) dans les
  /// bibliothèques demandées.
  Future<List<PlexJson>> _directory(PlexCall call, String name) async {
    final parent = call.one('parentId');
    final kinds = {
      for (final kind in call.all('includeItemTypes')) kind.toLowerCase()
    };
    // Dans une série ou une collection, il n'y a rien à filtrer.
    if (parent != null && plexSectionKey(parent) == null) return const [];
    final parts = await Future.wait([
      for (final section in await library.libraries())
        if ((parent == null || '${section['key']}' == plexSectionKey(parent)) &&
            (kinds.isEmpty ||
                kinds
                    .contains(section['type'] == 'movie' ? 'movie' : 'series')))
          _plex.get('/library/sections/${section['key']}/$name',
              query: {'type': section['type'] == 'movie' ? '1' : '2'})
    ]);
    return [for (final part in parts) ...plexList(part, 'Directory')];
  }

  /// Des noms, une fois chacun, dans l'ordre alphabétique.
  static BaseItemDtoQueryResult _names(PlexCall call, Iterable<String> names,
      BaseItemKind kind, String Function(String name) id) {
    final search = call.one('searchTerm')?.toLowerCase();
    final unique = <String, String>{};
    for (final name in names) {
      final key = name.toLowerCase();
      if (name.isEmpty || (search != null && !key.contains(search))) continue;
      unique.putIfAbsent(key, () => name);
    }
    final keys = unique.keys.toList()..sort();
    final descending = call.one('sortOrder')?.toLowerCase() == 'descending';
    final sorted = [
      for (final key in descending ? keys.reversed : keys) unique[key]!
    ];
    return BaseItemDtoQueryResult(
        items: [
          for (final name in _cut(sorted, call))
            BaseItemDto(id: id(name), name: name, type: kind)
        ],
        totalRecordCount: sorted.length,
        startIndex: call.number('startIndex') ?? 0);
  }

  Future<BaseItemDtoQueryResult> _genres(PlexCall call) async => _names(
      call,
      [
        for (final genre in await _directory(call, 'genre'))
          plexGenre('${genre['title'] ?? ''}')
      ],
      BaseItemKind.genre,
      plexGenreId);

  Future<BaseItemDtoQueryResult> _studios(PlexCall call) async => _names(
      call,
      [
        for (final studio in await _directory(call, 'studio'))
          '${studio['title'] ?? ''}'
      ],
      BaseItemKind.studio,
      plexStudioId);

  Future<BaseItemDtoQueryResult> _years(PlexCall call) async => _names(
      call,
      [
        for (final year in await _directory(call, 'year'))
          '${year['title'] ?? ''}'
      ],
      BaseItemKind.year,
      (name) => 'year-$name');

  Future<QueryFilters> _filters(PlexCall call) async {
    final genres = (await _genres(call)).items ?? const [];
    return QueryFilters(tags: const [], genres: [
      for (final genre in genres) NameGuidPair(id: genre.id, name: genre.name)
    ]);
  }

  static const _roles = {
    'actor': 'actor',
    'director': 'director',
    'writer': 'writer',
    'producer': 'producer',
  };

  Future<List<PlexJson>> _search(String text) async => [
        for (final hub in plexList(
            await _plex.get('/hubs/search', query: {'query': text}), 'Hub'))
          if (_roles.containsValue(hub['type'])) ...plexList(hub, 'Directory')
      ];

  Future<BaseItemDtoQueryResult> _persons(PlexCall call) async {
    final search = call.one('searchTerm');
    final List<PlexJson> people;
    if (search != null) {
      people = await _search(search);
    } else {
      final roles = {
        for (final type in call.all('personTypes'))
          _roles[type.toLowerCase()] ??
              (throw PlexUnsupported('personTypes $type'))
      };
      people = [
        for (final role in roles.isEmpty ? const {'actor'} : roles)
          for (final person in await _directory(call, role))
            {
              'id': person['key'],
              'tag': person['title'],
              'thumb': person['thumb']
            }
      ];
    }
    final seen = <Object?>{};
    final unique = [
      for (final person in people)
        if (seen.add('${person['tag']}'.toLowerCase())) person
    ];
    return BaseItemDtoQueryResult(items: [
      for (final person in _cut(unique, call))
        plexPerson(person, machineId: library.machineId)
    ], totalRecordCount: unique.length, startIndex: 0);
  }

  Future<BaseItemDto> _person(PlexCall call) async {
    final name = call.ids.first;
    final person = (await _search(name))
        .where((p) => '${p['tag']}'.toLowerCase() == name.toLowerCase())
        .firstOrNull;
    if (person == null) throw const PlexFailure('/hubs/search', 404);
    return plexPerson(person, machineId: library.machineId);
  }
}

/// Les langues proposées dans les réglages de lecture. Jellyfin les donne,
/// Plex non : celles des films les plus courants, avec les codes de Plex.
final _cultures = [
  for (final (three, two, name) in const [
    ('sqi', 'sq', 'Albanian'),
    ('ara', 'ar', 'Arabic'),
    ('hye', 'hy', 'Armenian'),
    ('eus', 'eu', 'Basque'),
    ('ben', 'bn', 'Bengali'),
    ('bul', 'bg', 'Bulgarian'),
    ('cat', 'ca', 'Catalan'),
    ('zho', 'zh', 'Chinese'),
    ('hrv', 'hr', 'Croatian'),
    ('ces', 'cs', 'Czech'),
    ('dan', 'da', 'Danish'),
    ('nld', 'nl', 'Dutch'),
    ('eng', 'en', 'English'),
    ('est', 'et', 'Estonian'),
    ('fin', 'fi', 'Finnish'),
    ('fra', 'fr', 'French'),
    ('kat', 'ka', 'Georgian'),
    ('deu', 'de', 'German'),
    ('ell', 'el', 'Greek'),
    ('heb', 'he', 'Hebrew'),
    ('hin', 'hi', 'Hindi'),
    ('hun', 'hu', 'Hungarian'),
    ('isl', 'is', 'Icelandic'),
    ('ind', 'id', 'Indonesian'),
    ('ita', 'it', 'Italian'),
    ('jpn', 'ja', 'Japanese'),
    ('kor', 'ko', 'Korean'),
    ('kur', 'ku', 'Kurdish'),
    ('lav', 'lv', 'Latvian'),
    ('lit', 'lt', 'Lithuanian'),
    ('msa', 'ms', 'Malay'),
    ('nor', 'no', 'Norwegian'),
    ('fas', 'fa', 'Persian'),
    ('pol', 'pl', 'Polish'),
    ('por', 'pt', 'Portuguese'),
    ('ron', 'ro', 'Romanian'),
    ('rus', 'ru', 'Russian'),
    ('srp', 'sr', 'Serbian'),
    ('slk', 'sk', 'Slovak'),
    ('slv', 'sl', 'Slovenian'),
    ('spa', 'es', 'Spanish'),
    ('swe', 'sv', 'Swedish'),
    ('tam', 'ta', 'Tamil'),
    ('tel', 'te', 'Telugu'),
    ('tha', 'th', 'Thai'),
    ('tur', 'tr', 'Turkish'),
    ('ukr', 'uk', 'Ukrainian'),
    ('vie', 'vi', 'Vietnamese'),
  ])
    CultureDto(
        name: name,
        displayName: name,
        twoLetterISOLanguageName: two,
        threeLetterISOLanguageName: three,
        threeLetterISOLanguageNames: [three])
];
