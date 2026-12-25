import 'package:flutter/material.dart';

import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/screens/shared/media/components/chip_button.dart';
import 'package:kinos/util/string_extensions.dart';

class Genres extends StatelessWidget {
  final List<GenreItems> genres;
  final Function(GenreItems value)? onGenreClicked;
  final MovieModel? details;

  const Genres({
    super.key,
    required this.genres,
    this.onGenreClicked,
    this.details,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      runSpacing: 8,
      spacing: 8,
      runAlignment: WrapAlignment.center,
      alignment: WrapAlignment.center,
      children: genres
          .map(
            (genre) => ChipButton(
              onPressed: onGenreClicked != null ? () => onGenreClicked!(genre) : null,
              label: genre.name.capitalize(),
            ),
          )
          .toList(),
    );
  }
}
