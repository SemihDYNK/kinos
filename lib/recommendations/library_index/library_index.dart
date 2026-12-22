import 'dart:convert';

/// Un titre de la bibliothèque, tel que Jellyfin le rend (`BaseItemDto`).
typedef LibraryJson = Map<String, dynamic>;

/// Lit la bibliothèque : tout avec ses métadonnées, ou l'inventaire léger
/// ([lean] : identifiants, état vu, images, sans personnes), ou les titres
/// modifiés depuis [since], ou ceux de [ids].
typedef LibraryFetch = Future<List<LibraryJson>> Function(
    {bool lean, DateTime? since, List<String>? ids});

/// À augmenter quand la forme de l'index change : l'ancien est alors
/// ignoré et reconstruit au lancement suivant.
///
/// 2 : la synchro légère vidait les genres, personnes, studios et mots-clés.
const libraryIndexVersion = 2;
const libraryIndexKey = 'index:v$libraryIndexVersion';

const _personKeys = ['Name', 'Id', 'Type', 'Role', 'PrimaryImageTag'];

/// Ce que l'inventaire léger ne demande pas. Il ne l'omet pas pour autant : le
/// client Jellyfin rend une liste vide pour une liste absente, et Plex n'en
/// donne que le début.
const _heavyKeys = {'People', 'Genres', 'GenreItems', 'Studios', 'Tags'};

/// Allège un titre avant de le garder : les personnes sans leurs aperçus
/// d'image, qui pèsent plus que tout le reste.
LibraryJson compactLibraryItem(LibraryJson item) => {
      for (final MapEntry(:key, :value) in item.entries)
        if (value != null)
          key: key == 'People' && value is List
              ? [
                  for (final person in value)
                    if (person is Map)
                      {
                        for (final k in _personKeys)
                          if (person[k] != null) k: person[k]
                      }
                ]
              : value
    };

/// Titres encodés d'une traite : un à trois millièmes de seconde.
const libraryEncodeSlice = 25;

/// Le même texte que `jsonEncode(items)`, par tranches : encoder toute une
/// bibliothèque d'un coup figeait plusieurs images. Pas d'isolate ici : la
/// copie de la liste vers lui bloquerait presque aussi longtemps.
Future<String> encodeLibraryIndex(List<LibraryJson> items) async {
  final out = StringBuffer('[');
  for (var i = 0; i < items.length; i++) {
    if (i > 0) {
      if (i % libraryEncodeSlice == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      out.write(',');
    }
    out.write(jsonEncode(items[i]));
  }
  out.write(']');
  return out.toString();
}

/// Lève une [FormatException] si [raw] n'est pas un index utilisable.
List<LibraryJson> decodeLibraryIndex(String raw) {
  final decoded = jsonDecode(raw);
  if (decoded is! List) throw const FormatException('Index de bibliothèque');
  final items = [
    for (final item in decoded) Map<String, dynamic>.from(item as Map)
  ];
  _checkIds(items);
  return items;
}

void _checkIds(List<LibraryJson> items) {
  final ids = <String>{};
  for (final item in items) {
    final id = item['Id'];
    if (id is! String || id.isEmpty || !ids.add(id)) {
      throw const FormatException('Identifiants de bibliothèque');
    }
  }
}

/// L'index à jour à partir de [previous] : l'inventaire du jour fait foi
/// pour la liste des titres, leur ordre et l'état vu ; les métadonnées
/// lourdes ne sont redemandées que pour les titres modifiés depuis [since]
/// et les nouveaux. Lève une erreur plutôt que de rendre un index incomplet.
Future<List<LibraryJson>> syncLibraryIndex({
  required LibraryFetch fetch,
  required List<LibraryJson> previous,
  required DateTime since,
}) async {
  final inventory = await fetch(lean: true);
  _checkIds(inventory);
  final heavy = <String, LibraryJson>{
    for (final item in previous) item['Id'] as String: item,
    for (final item in await fetch(since: since))
      if (item['Id'] case final String id) id: item,
  };
  final missing = [
    for (final item in inventory)
      if (!heavy.containsKey(item['Id'])) item['Id'] as String
  ];
  for (var start = 0; start < missing.length; start += 50) {
    final batch = missing.skip(start).take(50).toList();
    for (final item in await fetch(ids: batch)) {
      if (item['Id'] case final String id) heavy[id] = item;
    }
  }
  return [
    for (final lean in inventory)
      if (heavy[lean['Id']] case final known?)
        compactLibraryItem({
          ...known,
          for (final MapEntry(:key, :value) in lean.entries)
            if (!_heavyKeys.contains(key)) key: value
        })
      else
        throw StateError('Titre sans métadonnées')
  ];
}
