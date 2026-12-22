import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_item_resolver.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/stats/seen_elsewhere.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/dashboard/catalog_navigation_provider.dart';
import 'package:kinos/providers/user_provider.dart';
import 'package:kinos/recommendations/adapters/catalog_inventory.dart'
    show canonicalGenreLabel;
import 'package:kinos/util/request_pacing.dart';

/// Un genre de la bibliothèque, variantes de taxonomie fusionnées
/// (« Action & Adventure », « Action et aventure »…) : libellé affiché,
/// noms bruts Jellyfin à filtrer, et une image d'un titre du genre.
typedef BrowseGenre = ({String label, List<String> names, ImageData? image});

List<BaseItemKind> _kinds(CatalogScope scope) => scope.kind == null
    ? const [BaseItemKind.movie, BaseItemKind.series]
    : [scope.kind!];

/// Fusions propres à cette rangée, par-dessus [canonicalGenreLabel] : le
/// moteur de recommandations garde « Action et aventure » (genre TV de
/// TMDB) à part ; ici, une tuile « Action » suffit et la page du genre
/// filtre sur toutes les variantes.
const _browseMerges = {
  'action et aventure': 'Action',
  'action/aventure': 'Action',
};

/// Libellé affiché d'un genre brut.
String browseGenreLabel(String rawGenre) {
  final label = canonicalGenreLabel(rawGenre);
  return _browseMerges[label.toLowerCase()] ?? label;
}

/// Regroupe des noms de genres bruts par libellé affiché, triés par
/// libellé.
Map<String, List<String>> groupGenreNames(Iterable<String> rawNames) {
  final groups = <String, List<String>>{};
  for (final raw in rawNames) {
    final name = raw.trim();
    if (name.isEmpty) continue;
    (groups[browseGenreLabel(name)] ??= []).add(name);
  }
  final labels = groups.keys.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return {for (final label in labels) label: groups[label]!};
}

/// Genres de la portée (tout, films, séries ou une bibliothèque), chacun
/// avec l'image de fond d'un titre plutôt bien noté, tirée au hasard une
/// fois par session et jamais deux fois la même dans la rangée. Un genre
/// sans image (aucun titre avec fond d'écran) garde une tuile sobre.
final browseGenresProvider = FutureProvider.autoDispose
    .family<List<BrowseGenre>, CatalogScope>((ref, scope) async {
  final account =
      ref.watch(userProvider.select((user) => (user?.id, user?.credentials)));
  if (account.$1 == null) return const [];
  final api = ref.read(jellyApiProvider);
  final kinds = _kinds(scope);

  Future<List<ItemBaseModel>> sample(
      {List<String>? names, num? minRating, required int limit}) async {
    final result = await api
        .itemsGet(
          genres: names,
          parentId: scope.libraryId,
          includeItemTypes: kinds,
          recursive: true,
          limit: limit,
          enableTotalRecordCount: false,
          sortBy: [ItemSortBy.random],
          imageTypes: [ImageType.backdrop],
          enableImageTypes: [ImageType.backdrop],
          fields: names == null ? [ItemFields.genres] : null,
          minCommunityRating: minRating,
        )
        .timeout(homeRequestPatience);
    return result.body?.items ?? const <ItemBaseModel>[];
  }

  // Un seul tirage de titres bien notés, en parallèle de la liste des
  // genres, couvre presque toutes les tuiles : une requête par genre (une
  // vingtaine, au tri aléatoire coûteux) retardait l'ouverture.
  final pool = sample(minRating: 6.5, limit: 300)
      .then<List<ItemBaseModel>>((items) => items, onError: (_) => const <ItemBaseModel>[]);
  final response = await api
      .genresGet(parentId: scope.libraryId, includeItemTypes: kinds)
      .timeout(homeRequestPatience);
  final groups = groupGenreNames(
      (response.body?.items ?? const <BaseItemDto>[]).map((g) => g.name ?? ''));
  final entries = groups.entries.toList();
  final candidates = await pool;

  final used = <String>{};
  final picks = List<ItemBaseModel?>.filled(entries.length, null);
  // Les genres les plus rares choisissent d'abord : les grands genres
  // trouvent toujours un autre titre.
  final order = [for (var i = 0; i < entries.length; i++) i];
  int matches(int i) {
    final names = entries[i].value.map((n) => n.toLowerCase()).toSet();
    return candidates
        .where((item) =>
            item.overview.genres.any((g) => names.contains(g.toLowerCase())))
        .length;
  }

  final counts = {for (final i in order) i: matches(i)};
  order.sort((a, b) => counts[a]!.compareTo(counts[b]!));
  for (final i in order) {
    final names = entries[i].value.map((n) => n.toLowerCase()).toSet();
    final pick = candidates
        .where((item) =>
            !used.contains(item.id) &&
            item.overview.genres.any((g) => names.contains(g.toLowerCase())))
        .firstOrNull;
    if (pick != null) {
      used.add(pick.id);
      picks[i] = pick;
    }
  }

  // Repli, tous en parallèle : les quelques genres absents du tirage.
  await Future.wait([
    for (final (i, entry) in entries.indexed)
      if (picks[i] == null)
        () async {
          try {
            final items = await sample(names: entry.value, limit: 8);
            picks[i] =
                items.where((item) => !used.contains(item.id)).firstOrNull ??
                    items.firstOrNull;
            if (picks[i] case final pick?) used.add(pick.id);
          } catch (_) {
            // Genre sans image plutôt que rangée absente.
          }
        }()
  ]);

  final genres = [
    for (final (i, entry) in entries.indexed)
      (
        label: entry.key,
        names: entry.value,
        image: picks[i]?.images?.backDrop?.firstOrNull,
      ),
  ];
  ref.keepAlive();
  return genres;
});

/// Les titres de [library] dans la portée [scope], avec leur note sur 10, les
/// mieux notés d'abord ; à note égale, la note la plus récente.
List<({ItemBaseModel item, int rating})> ratedTitles(
    List<ItemBaseModel> library,
    Map<String, KinosRating> ratings,
    String serverKey,
    CatalogScope scope) {
  final rated = [
    for (final item in library)
      if (scope.kind == null ||
          (scope.kind == BaseItemKind.movie) == (item is MovieModel))
        if (ratings[itemRatingIdentity(item, serverKey)] case final rating?)
          (item: item, rating: rating)
  ]..sort((a, b) {
      final value = b.rating.value.compareTo(a.rating.value);
      return value != 0 ? value : b.rating.at.compareTo(a.rating.at);
    });
  return [for (final r in rated) (item: r.item, rating: r.rating.value)];
}

Set<String> _lower(List<String> names) =>
    {for (final name in names) name.toLowerCase()};

bool _inGenre(ItemBaseModel item, Set<String> names) =>
    item.overview.genres.any((g) => names.contains(g.toLowerCase()));

/// [genres] avec, pour chacun, l'image du titre que la personne y a le mieux
/// noté : jamais deux fois le même. Un genre sans titre noté garde la sienne.
List<BrowseGenre> withFavouriteImages(List<BrowseGenre> genres,
    List<({ItemBaseModel item, int rating})> rated) {
  final own = <String, List<({ItemBaseModel item, int rating})>>{};
  for (final genre in genres) {
    final names = _lower(genre.names);
    own[genre.label] = [
      for (final r in rated)
        if (r.item.images?.backDrop?.firstOrNull != null &&
            _inGenre(r.item, names))
          r
    ];
  }
  // Les genres au plus petit choix d'abord : les grands en trouvent toujours
  // un autre.
  final order = [...genres]..sort(
      (a, b) => own[a.label]!.length.compareTo(own[b.label]!.length));
  final used = <String>{};
  final images = <String, ImageData>{};
  for (final genre in order) {
    final pick =
        own[genre.label]!.where((r) => !used.contains(r.item.id)).firstOrNull;
    if (pick == null) continue;
    used.add(pick.item.id);
    images[genre.label] = pick.item.images!.backDrop!.first;
  }
  return [
    for (final genre in genres)
      (
        label: genre.label,
        names: genre.names,
        image: images[genre.label] ?? genre.image
      )
  ];
}

/// Les titres notés du serveur ouvert, dans une portée.
final ratedTitlesProvider = Provider.autoDispose
    .family<List<({ItemBaseModel item, int rating})>, CatalogScope>(
        (ref, scope) => ratedTitles(
            ref.watch(openLibraryProvider),
            ref.watch(kinosRatingsProvider),
            ref.watch(activeServerKeyProvider),
            scope));

/// Ce que la page d'un genre en dit : combien de titres, combien de vus, et
/// ceux que la personne a notés. Null hors de l'index (une seule
/// bibliothèque, ou index pas encore lu).
typedef GenreFacts = ({
  int count,
  int seen,
  List<({ItemBaseModel item, int rating})> rated,
});

final genreFactsProvider =
    Provider.autoDispose.family<GenreFacts?, GenrePageKey>((ref, key) {
  final library = ref.watch(openLibraryProvider);
  if (key.scope.libraryId != null || library.isEmpty) return null;
  final names = _lower(key.names.split('|'));
  final elsewhere = ref.watch(seenElsewhereProvider);
  final titles = [
    for (final item in library)
      if ((key.scope.kind == null ||
              (key.scope.kind == BaseItemKind.movie) == (item is MovieModel)) &&
          _inGenre(item, names))
        item
  ];
  return (
    count: titles.length,
    seen: titles
        .where((item) =>
            item.userData.played || elsewhere.films.containsKey(item.id))
        .length,
    rated: [
      for (final r in ref.watch(ratedTitlesProvider(key.scope)))
        if (_inGenre(r.item, names)) r
    ],
  );
});

/// « Vos préférés » : au moins 4 sur 5, à partir de quatre titres.
List<ItemBaseModel> genreFavourites(GenreFacts? facts) {
  final loved = [
    for (final r in facts?.rated ?? const <({ItemBaseModel item, int rating})>[])
      if (r.rating >= 8) r.item
  ];
  return loved.length < 4 ? const [] : loved.take(_genreRowLimit).toList();
}

/// Clé d'une page de genre : portée et noms bruts du genre.
typedef GenrePageKey = ({CatalogScope scope, String names});

GenrePageKey genrePageKey(CatalogScope scope, List<String> names) =>
    (scope: scope, names: names.join('|'));

/// Rangées d'une page de genre, triées côté serveur.
typedef GenrePage = ({
  List<ItemBaseModel> topRated,
  List<ItemBaseModel> recent,
  List<ItemBaseModel> unvisited,
  List<ItemBaseModel> movies,
  List<ItemBaseModel> series,

  /// Décennie (1990, 2000…) → titres du genre, les mieux notés d'abord ;
  /// les plus récentes en premier, les trop petites écartées.
  Map<int, List<ItemBaseModel>> decades,
});

const _genreRowLimit = 16;

/// Plus petite décennie affichée sur une page de genre : une demi-rangée.
const _decadeMinItems = 5;

/// Titres des genres parcourus d'un coup pour les décennies.
const _genreAllLimit = 500;

/// Répartit [items] par décennie de sortie, ordre décroissant, en écartant
/// les décennies de moins de [minItems] titres.
Map<int, List<ItemBaseModel>> groupByDecade(Iterable<ItemBaseModel> items,
    {int minItems = _decadeMinItems, int perDecade = _genreRowLimit}) {
  final decades = <int, List<ItemBaseModel>>{};
  for (final item in items) {
    final year = item.overview.productionYear ?? item.overview.yearAired;
    if (year == null) continue;
    (decades[year ~/ 10 * 10] ??= []).add(item);
  }
  final keys = decades.keys
      .where((d) => decades[d]!.length >= minItems)
      .toList()
    ..sort((a, b) => b.compareTo(a));
  return {for (final d in keys) d: decades[d]!.take(perDecade).toList()};
}

final genrePageProvider = FutureProvider.autoDispose
    .family<GenrePage, GenrePageKey>((ref, key) async {
  ref.watch(userProvider.select((user) => (user?.id, user?.credentials)));
  final api = ref.read(jellyApiProvider);
  final names = key.names.split('|');
  final scope = key.scope;

  Future<List<ItemBaseModel>> row(
      {required List<ItemSortBy> sortBy,
      List<BaseItemKind>? kinds,
      bool? isPlayed,
      int limit = _genreRowLimit,
      bool descending = true}) async {
    final result = await api
        .itemsGet(
          genres: names,
          parentId: scope.libraryId,
          includeItemTypes: kinds ?? _kinds(scope),
          recursive: true,
          limit: limit,
          enableTotalRecordCount: false,
          sortBy: sortBy,
          sortOrder: [descending ? SortOrder.descending : SortOrder.ascending],
          isPlayed: isPlayed,
          enableUserData: true,
          fields: [ItemFields.overview],
        )
        .timeout(homeRequestPatience);
    return result.body?.items ?? const <ItemBaseModel>[];
  }

  // Sur « À la une » (films et séries mêlés), une rangée par type en plus.
  final mixed = scope.kind == null;
  final rows = await Future.wait([
    row(sortBy: [ItemSortBy.communityrating]),
    row(sortBy: [ItemSortBy.datecreated]),
    row(sortBy: [ItemSortBy.random], isPlayed: false),
    if (mixed) row(sortBy: [ItemSortBy.random], kinds: [BaseItemKind.movie]),
    if (mixed) row(sortBy: [ItemSortBy.random], kinds: [BaseItemKind.series]),
    row(sortBy: [ItemSortBy.communityrating], limit: _genreAllLimit),
  ]);
  return (
    topRated: rows[0],
    recent: rows[1],
    unvisited: rows[2],
    movies: mixed ? rows[3] : const <ItemBaseModel>[],
    series: mixed ? rows[4] : const <ItemBaseModel>[],
    decades: groupByDecade(rows.last),
  );
});
