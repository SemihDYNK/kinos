import 'dart:convert';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/plex/plex_call.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_items.dart';
import 'package:kinos/plex/plex_query.dart';

/// Ce que le compte peut changer sur le serveur. Plex le réserve au
/// propriétaire.
typedef PlexRights = ({bool edits, bool deletes});

/// Les champs d'une fiche que Plex laisse modifier, sous leur nom Jellyfin. Un
/// champ absent d'ici n'est pas proposé : il ne serait pas enregistré.
const plexEditableFields = {
  'Name', 'OriginalTitle', 'Overview', 'PremiereDate', 'DateCreated', //
  'OfficialRating', 'CommunityRating', 'Genres', 'Studios', //
};

const _types = {
  'movie': 1,
  'show': 2,
  'season': 3,
  'episode': 4,
  'collection': 18,
};

/// L'image en place, et la liste de celles qu'on peut choisir.
const _elements = {
  'primary': (one: 'poster', all: 'posters'),
  'backdrop': (one: 'art', all: 'arts'),
  'logo': (one: 'clearLogo', all: 'clearLogos'),
};

/// Ce que Plex attend pour l'image montrée à l'adresse [url] : la sienne, ou
/// la référence cachée dans une adresse du serveur.
String plexImageChoice(String url) {
  var choice = url;
  // `/photo/:/transcode?url=/library/metadata/1/file?url=metadata://…`
  for (var depth = 0; depth < 2; depth++) {
    final uri = Uri.tryParse(choice);
    final inner = uri?.queryParameters['url'];
    if (uri == null || inner == null) break;
    if (!uri.path.endsWith('/photo/:/transcode') &&
        !choice.startsWith('/library/metadata/')) {
      break;
    }
    choice = inner;
  }
  return choice;
}

/// Les modifications demandées par Kinos, écrites sur un serveur Plex. Rien
/// n'est envoyé pour un champ inchangé ; un champ modifié est verrouillé,
/// sinon Plex le remplace à l'actualisation suivante.
class PlexEditing {
  PlexEditing(this.library);

  final PlexLibrary library;
  PlexClient get _plex => library.plex;

  static const _images = {'imageindex'};

  late final List<PlexRoute> routes = [
    PlexRoute('GET', 'items/*/images', _currentImages),
    PlexRoute('GET', 'items/*/metadataeditor', _editor),
    PlexRoute('GET', 'items/*/externalidinfos',
        (_) async => const <ExternalIdInfo>[]),
    PlexRoute('POST', 'items/*/refresh', _refresh, known: {
      'metadatarefreshmode', 'imagerefreshmode', 'replaceallmetadata', //
      'replaceallimages', 'regeneratetrickplay', //
    }),
    PlexRoute('POST', 'items/*/remoteimages/download', _chooseImage,
        known: {'type', 'imageurl'}),
    PlexRoute('POST', 'items/*/images/*', _uploadImage, known: _images),
    PlexRoute('DELETE', 'items/*/images/*', _removeImage, known: _images),
    PlexRoute('POST', 'items/remotesearch/movie', _matches),
    PlexRoute('POST', 'items/remotesearch/series', _matches),
    PlexRoute('POST', 'items/remotesearch/apply/*', _match,
        known: {'replaceallimages'}),
    PlexRoute('POST', 'collections', _createCollection,
        known: {'name', 'ids', 'parentid', 'islocked'}),
    PlexRoute('POST', 'collections/*/items', _addToCollection, known: {'ids'}),
    PlexRoute('DELETE', 'collections/*/items', _removeFromCollection,
        known: {'ids'}),
    PlexRoute('POST', 'items/*', _save),
    PlexRoute('DELETE', 'items/*', _delete),
  ];

  /// Seul un propriétaire peut lire la liste des comptes : c'est le serveur
  /// qui le dit, pas ce que Kinos a enregistré.
  Future<PlexRights> rights() async {
    const none = (edits: false, deletes: false);
    try {
      await _plex.get('/accounts');
    } on PlexFailure {
      return none;
    } on PlexUnreachable {
      return none;
    }
    try {
      final server = await _plex.get('/');
      return (
        edits: true,
        deletes: const {true, 1, '1'}.contains(server['allowMediaDeletion'])
      );
    } on PlexFailure {
      return (edits: true, deletes: false);
    } on PlexUnreachable {
      return (edits: true, deletes: false);
    }
  }

  static PlexFailure _refused(String path) => PlexFailure(path, 400);

  static final _ratingKey = RegExp(r'^\d+$');

  /// L'adresse du titre [id]. Jamais une bibliothèque ni une personne.
  static String _title(String id) => _ratingKey.hasMatch(id)
      ? '/library/metadata/$id'
      : throw _refused('/library/metadata/$id');

  Future<List<ImageInfo>> _currentImages(PlexCall call) async {
    final tags = library.dto(await library.title(call.ids.first));
    final poster = tags.imageTags?['Primary'];
    final logo = tags.imageTags?['Logo'];
    return [
      if (poster is String)
        ImageInfo(imageType: ImageType.primary, imageTag: poster),
      // Celui que Kinos prend de lui-même n'est pas un choix.
      if (logo is String && !isPlexAutoLogo(logo))
        ImageInfo(imageType: ImageType.logo, imageTag: logo),
      for (final (index, tag) in (tags.backdropImageTags ?? const []).indexed)
        ImageInfo(
            imageType: ImageType.backdrop, imageIndex: index, imageTag: tag),
    ];
  }

  Future<MetadataEditorInfo> _editor(PlexCall call) async {
    final item = await library.title(call.ids.first);
    final section = item['librarySectionID'];
    final ratings = section == null
        ? const <PlexJson>[]
        : plexList(await _plex.get('/library/sections/$section/contentRating'),
            'Directory');
    return MetadataEditorInfo(
        parentalRatingOptions: [
          for (final rating in ratings)
            if (rating['title'] case final String name when name != 'None')
              ParentalRating(name: name)
        ],
        countries: const [],
        cultures: const [],
        externalIdInfos: const [],
        contentTypeOptions: const []);
  }

  /// Une bibliothèque relit ses dossiers ; un titre, ses informations.
  Future<Object?> _refresh(PlexCall call) async {
    final id = call.ids.first;
    if (plexSectionKey(id) case final key?) {
      await _plex.send('/library/sections/$key/refresh');
    } else {
      await _plex.send('${_title(id)}/refresh', method: 'PUT');
    }
    return null;
  }

  static ({String one, String all}) _element(String type) =>
      _elements[type.toLowerCase()] ?? (throw PlexUnsupported('image $type'));

  Future<Object?> _chooseImage(PlexCall call) async {
    final url = plexImageChoice(call.one('imageUrl') ?? '');
    if (url.isEmpty) throw _refused('image');
    final element = _element(call.one('type') ?? '');
    await _plex.send('${_title(call.ids.first)}/${element.one}',
        method: 'PUT', query: {'url': url});
    return null;
  }

  Future<Object?> _uploadImage(PlexCall call) async {
    final body = call.body;
    if (body is! String) throw _refused('image');
    await _plex.send('${_title(call.ids.first)}/${_element(call.ids.last).all}',
        method: 'POST', body: base64Decode(body));
    return null;
  }

  Future<Object?> _removeImage(PlexCall call) async {
    await _plex.send('${_title(call.ids.first)}/${_element(call.ids.last).one}',
        method: 'DELETE');
    return null;
  }

  Future<List<RemoteSearchResult>> _matches(PlexCall call) async {
    final body = call.body;
    final (id, search) = switch (body) {
      {'ItemId': final String id, 'SearchInfo': final PlexJson search} => (
          id,
          search
        ),
      _ => throw _refused('matches'),
    };
    final item = await library.title(id);
    final section = (await library.libraries())
        .where((s) => '${s['key']}' == '${item['librarySectionID']}')
        .firstOrNull;
    final answer = await _plex.get('${_title(id)}/matches', query: {
      'manual': '1',
      'title': '${search['Name'] ?? ''}',
      'year': '${search['Year'] ?? ''}',
      for (final name in const ['agent', 'language'])
        if (section?[name] case final String value) name: value,
    });
    return [
      for (final result in plexList(answer, 'SearchResult'))
        if (result['guid'] case final String guid)
          RemoteSearchResult(
              name: '${result['name'] ?? ''}',
              productionYear: int.tryParse('${result['year'] ?? ''}'),
              overview: result['summary'] is String
                  ? result['summary'] as String
                  : null,
              imageUrl: switch (result['thumb']) {
                final String url when url.startsWith('https://') => url,
                _ => null,
              },
              searchProviderName: 'Plex',
              providerIds: {'Plex': guid})
    ];
  }

  Future<Object?> _match(PlexCall call) async {
    final body = call.body;
    if (body
        case {
          'Name': final String name,
          'ProviderIds': {'Plex': final String guid}
        }) {
      await _plex
          .send('${_title(call.ids.first)}/match', method: 'PUT', query: {
        'guid': guid,
        'name': name,
        if (body['ProductionYear'] case final int year) 'year': '$year',
      });
      return null;
    }
    throw _refused('match');
  }

  String _uri(Iterable<String> ids) =>
      'server://${library.machineId}/com.plexapp.plugins.library'
      '/library/metadata/${ids.join(',')}';

  /// Chez Plex, une collection ne tient qu'une bibliothèque : des titres de
  /// deux bibliothèques en font deux, du même nom.
  Future<Object?> _createCollection(PlexCall call) async {
    final name = call.one('name')?.trim() ?? '';
    if (name.isEmpty) throw _refused('/library/collections');
    final groups = <(String, int), List<String>>{};
    for (final item in await library.titles(call.all('ids'))) {
      if (_types[item['type']] case final type?) {
        (groups[('${item['librarySectionID']}', type)] ??= [])
            .add('${item['ratingKey']}');
      }
    }
    if (groups.isEmpty) throw _refused('/library/collections');
    for (final MapEntry(key: (section, type), value: ids) in groups.entries) {
      await _plex.send('/library/collections', method: 'POST', query: {
        'type': '$type',
        'title': name,
        'smart': '0',
        'sectionId': section,
        'uri': _uri(ids),
      });
    }
    return const <String, Object?>{};
  }

  Future<Object?> _addToCollection(PlexCall call) async {
    final ids = call.all('ids').where(_ratingKey.hasMatch);
    if (ids.isEmpty) throw _refused('/library/collections');
    await _plex.send('/library/collections/${call.ids.first}/items',
        method: 'PUT', query: {'uri': _uri(ids)});
    return null;
  }

  Future<Object?> _removeFromCollection(PlexCall call) async {
    for (final id in call.all('ids').where(_ratingKey.hasMatch)) {
      await _plex.send('/library/collections/${call.ids.first}/items/$id',
          method: 'DELETE');
    }
    return null;
  }

  Future<Object?> _delete(PlexCall call) async {
    final id = call.ids.first;
    final item = await library.title(id);
    // Une collection s'efface sans toucher à ses titres.
    await _plex.send(
        item['type'] == 'collection' ? '/library/collections/$id' : _title(id),
        method: 'DELETE');
    return null;
  }

  static String? _day(Object? value) {
    final day = DateTime.tryParse('${value ?? ''}');
    if (day == null) return null;
    String two(int n) => '$n'.padLeft(2, '0');
    return '${day.year.toString().padLeft(4, '0')}'
        '-${two(day.month)}-${two(day.day)}';
  }

  static List<String> _names(Object? value) => [
        for (final entry in value is List ? value : const [])
          if (switch (entry) {
            final String name => name,
            {'Name': final String name} => name,
            _ => '',
          }
                  .trim()
              case final name when name.isNotEmpty)
            name
      ];

  /// Ce qui change entre la fiche [item] et la fiche [wanted], au format de
  /// Plex. Un champ absent de [wanted] ne change pas.
  Map<String, String> changes(PlexJson item, PlexJson wanted) {
    final now = library.dto(item);
    final edits = <String, String>{};
    void set(String field, String value) {
      edits['$field.value'] = value;
      edits['$field.locked'] = '1';
    }

    void text(String name, String field, String? current) {
      final value = wanted[name];
      if (value is String && value.trim() != (current ?? '').trim()) {
        set(field, value.trim());
      }
    }

    // Un titre vide n'aurait plus de fiche.
    if ('${wanted['Name'] ?? ''}'.trim().isNotEmpty) {
      text('Name', 'title', now.name);
    }
    text('OriginalTitle', 'originalTitle', now.originalTitle);
    text('Overview', 'summary', now.overview);
    text('OfficialRating', 'contentRating', now.officialRating);

    final released = _day(wanted['PremiereDate']);
    if (released != null &&
        released != _day(now.premiereDate?.toIso8601String())) {
      set('originallyAvailableAt', released);
    }
    final added = DateTime.tryParse('${wanted['DateCreated'] ?? ''}');
    if (added != null) {
      final seconds = added.millisecondsSinceEpoch ~/ 1000;
      if (seconds != (now.dateCreated?.millisecondsSinceEpoch ?? 0) ~/ 1000) {
        set('addedAt', '$seconds');
      }
    }
    if (wanted['CommunityRating'] case final num rating
        when rating.toDouble() != now.communityRating) {
      set('audienceRating', '$rating');
    }

    if (wanted.containsKey('Studios')) {
      // Plex n'a qu'un studio : le nouveau remplace l'ancien.
      final current = item['studio'];
      final studios = _names(wanted['Studios']);
      final chosen = studios.where((name) => name != current).lastOrNull ??
          studios.firstOrNull ??
          '';
      if (chosen != (current ?? '')) set('studio', chosen);
    }

    if (wanted.containsKey('Genres')) {
      // Kinos réunit « Comedy » et « Comédie » : retirer l'un retire les deux.
      final raw = _tags(item['Genre']);
      final names = {for (final name in _names(wanted['Genres'])) name};
      final kept = names.map(plexGenre).toSet();
      final shown = raw.map(plexGenre).toSet();
      final gone = [
        for (final tag in raw)
          if (!kept.contains(plexGenre(tag))) tag
      ];
      final all = [
        for (final tag in raw)
          if (kept.contains(plexGenre(tag))) tag,
        for (final name in names)
          if (!shown.contains(plexGenre(name))) name,
      ];
      if (gone.isNotEmpty || all.length != raw.length) {
        edits['genre.locked'] = '1';
        for (final (index, tag) in all.indexed) {
          edits['genre[$index].tag.tag'] = tag;
        }
        if (gone.isNotEmpty) {
          // Une virgule dans un nom ne doit pas en faire deux.
          edits['genre[].tag.tag-'] = gone.map(Uri.encodeComponent).join(',');
        }
      }
    }
    return edits;
  }

  static List<String> _tags(Object? value) => [
        for (final tag in value is List ? value : const [])
          if (tag case {'tag': final String name}) name
      ];

  Future<Object?> _save(PlexCall call) async {
    final body = call.body;
    final id = call.ids.first;
    if (body is! PlexJson) throw _refused(_title(id));
    final item = await library.title(id);
    final section = item['librarySectionID'];
    final type = _types[item['type']];
    if (section == null || type == null) throw _refused(_title(id));
    final edits = changes(item, body);
    if (edits.isEmpty) return null;
    await _plex.send('/library/sections/$section/all',
        method: 'PUT', query: {'type': '$type', 'id': id, ...edits});
    return null;
  }
}
