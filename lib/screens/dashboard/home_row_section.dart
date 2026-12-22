import 'package:flutter/material.dart';

import 'package:auto_route/auto_route.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/models/settings/home_row_model.dart';
import 'package:kinos/providers/dashboard/catalog_navigation_provider.dart';
import 'package:kinos/providers/dashboard/genre_browse_provider.dart';
import 'package:kinos/providers/dashboard/home_row_items_provider.dart';
import 'package:kinos/routes/auto_router.gr.dart';
import 'package:kinos/screens/dashboard/genre_hero.dart';
import 'package:kinos/screens/dashboard/genre_page_screen.dart';
import 'package:kinos/screens/dashboard/single_row_section.dart';

/// Une rangée configurable de l'accueil (cf. [HomeRowType]).
///
/// Charge son contenu paresseusement : [homeRowItemsProvider] est
/// `autoDispose`, la requête ne part que lorsque ce widget est construit —
/// donc seulement quand la rangée approche du champ de vision, jamais au
/// démarrage. Vide ou en échec (le provider absorbe déjà les erreurs) :
/// rien ne s'affiche, jamais de squelette permanent.
class HomeRowSection extends ConsumerWidget {
  final HomeRowModel row;
  final EdgeInsets contentPadding;

  const HomeRowSection({
    required this.row,
    required this.contentPadding,
    super.key,
  });

  /// `null` quand ce type de rangée n'a pas d'équivalent direct dans les
  /// filtres de [LibrarySearchRoute] (réalisateur, mieux notés, jamais vus,
  /// à redécouvrir, similaire) — le lien "tout voir" est alors omis plutôt
  /// que de mener vers une vue mal filtrée.
  VoidCallback? _seeAll(BuildContext context, List<ItemBaseModel> items) {
    switch (row.type) {
      case HomeRowType.genre:
        final name = row.params['genreName'];
        if (name == null) return null;
        // La page du genre, comme une tuile de la rangée « Genres » : le
        // titre de la rangée devient son grand titre, et l'image de fond du
        // premier titre de la rangée lui sert de bandeau.
        return () => openGenrePage(
              context,
              allCatalog,
              (
                label: browseGenreLabel(name),
                names: [name],
                image: items
                    .map((item) => item.getPosters?.backDrop?.firstOrNull)
                    .nonNulls
                    .firstOrNull,
              ),
              origin: genreRowOrigin,
            );
      case HomeRowType.studio:
        final id = row.params['studioId'];
        final name = row.params['studioName'];
        if (id == null || name == null) return null;
        return () => context.router.push(
              LibrarySearchRoute(
                  recursive: true, studios: {Studio(id: id, name: name): true}),
            );
      case HomeRowType.decade:
        final decade = int.tryParse(row.params['decade'] ?? '');
        if (decade == null) return null;
        return () => context.router.push(
              LibrarySearchRoute(
                recursive: true,
                years: {for (var y = decade; y < decade + 10; y++) y: true},
              ),
            );
      case HomeRowType.collection:
        final id = row.params['boxSetId'];
        if (id == null) return null;
        return () =>
            context.router.push(LibrarySearchRoute(parentId: [id, 'folder']));
      case HomeRowType.director:
      case HomeRowType.topRated:
      case HomeRowType.unwatched:
      case HomeRowType.rediscover:
      case HomeRowType.similar:
        return null;
      case HomeRowType.forYou:
      case HomeRowType.setAside:
      case HomeRowType.tasteSeeds:
      case HomeRowType.catalogWellRated:
      case HomeRowType.catalogNarrowGenres:
      case HomeRowType.catalogDecades:
      case HomeRowType.seerrDiscovery:
      case HomeRowType.seasonal:
      case HomeRowType.thread:
      case HomeRowType.catalogLongFilms:
        // Jamais atteint en pratique : `dashboard_screen.dart` route ces
        // types vers leurs propres sections, pas vers ce widget (leur
        // contenu ne vient pas de `/Items`) — cf. le commentaire sur
        // `HomeRowType`. Traité ici pour que ce `switch` reste exhaustif
        // si jamais un appelant s'y trompait.
        return null;
    }
  }

  Object? get _genreTitleTag {
    final name = row.params['genreName'];
    if (row.type != HomeRowType.genre || name == null) return null;
    return genreTitleTag(allCatalog.kind, allCatalog.libraryId,
        browseGenreLabel(name),
        origin: genreRowOrigin);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(homeRowItemsProvider(row));

    return items.when(
      data: (data) => SingleRowSection(
        title: row.title,
        items: data,
        contentPadding: contentPadding,
        onSeeAll: _seeAll(context, data),
        titleTag: _genreTitleTag,
      ),
      loading: () => const SliverToBoxAdapter(child: SizedBox.shrink()),
      error: (_, __) => const SliverToBoxAdapter(child: SizedBox.shrink()),
    );
  }
}
