import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/providers/dashboard/catalog_navigation_provider.dart';
import 'package:kinos/providers/dashboard/genre_browse_provider.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/screens/dashboard/genre_page_screen.dart' show genreLine;

import '../stats/seen_elsewhere_test.dart' show title;

ImageData picture(String key) => ImageData(path: key, key: key);

ItemBaseModel film(int id, String genre, {bool backdrop = true}) =>
    title(BaseItemKind.movie, 'f$id', id, genre: genre).copyWith(
        images: ImagesData(backDrop: backdrop ? [picture('fond$id')] : null));

KinosRating rated(int value) =>
    KinosRating(value, at: DateTime(2026), source: RatingSource.kinos);

BrowseGenre genre(String label, [List<String>? names]) =>
    (label: label, names: names ?? [label], image: picture('tirage-$label'));

void main() {
  test('each genre shows its best rated title, never the same twice', () {
    final both = film(1, 'Drame');
    final library = [
      both.copyWith(
          overview: both.overview.copyWith(genres: ['Drame', 'Guerre'])),
      film(2, 'Drame'),
      film(3, 'Comédie', backdrop: false),
      film(4, 'Science Fiction'),
    ];
    final ratings = {
      'tmdb:movie:1': rated(10),
      'tmdb:movie:2': rated(8),
      'tmdb:movie:3': rated(10),
      'tmdb:movie:4': rated(6),
    };
    final shown = withFavouriteImages([
      genre('Comédie'),
      genre('Drame'),
      genre('Guerre'),
      genre('Science-fiction', ['science fiction'])
    ], ratedTitles(library, ratings, '', allCatalog));
    expect([for (final g in shown) g.image!.key],
        ['tirage-Comédie', 'fond2', 'fond1', 'fond4']);
  });

  test('favourites start at four titles rated 4 or more', () {
    GenreFacts facts(int count) => (
          count: 12,
          seen: 1,
          rated: [
            for (var i = 0; i < count; i++) (item: film(i, 'Drame'), rating: 8),
            (item: film(99, 'Drame'), rating: 7)
          ]
        );
    expect(genreFavourites(facts(3)), isEmpty);
    expect(genreFavourites(facts(4)).length, 4);
    expect(genreFavourites(null), isEmpty);
    expect(genreLine(facts(4)),
        '12 titres · 1 vu · votre mieux noté : Titre f0, 4 sur 5');
    expect(genreLine((count: 1, seen: 0, rated: const [])), '1 titre · 0 vu');
  });
}
