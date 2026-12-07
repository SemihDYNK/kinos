import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/providers/dashboard/home_row_random_seed_provider.dart';
import 'package:kinos/recommendations/providers/recommendation_providers.dart';
import 'package:kinos/screens/dashboard/single_row_section.dart';
import 'package:kinos/seasonal/season.dart';
import 'package:kinos/theme/app_theme.dart';

/// La rangée « Du moment » : silencieuse hors période, pendant le chargement
/// ou quand la bibliothèque n'a pas assez de titres.
class SeasonalRowSection extends ConsumerWidget {
  final EdgeInsets contentPadding;

  const SeasonalRowSection({required this.contentPadding, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const empty = SliverToBoxAdapter(child: SizedBox.shrink());
    final season = Season.at(DateTime.now());
    if (season == null) return empty;

    final unwatched = ref.watch(unwatchedLibraryProvider).valueOrNull;
    final played = ref.watch(playedItemsProvider).valueOrNull;
    if (unwatched == null || played == null) return empty;

    final items = seasonalItems(
      season,
      [...unwatched, ...played],
      seed: ref.watch(homeRowRandomSeedProvider),
    );
    if (items.isEmpty) return empty;

    return SliverPadding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      sliver: SingleRowSection(
        title: season.title,
        items: items,
        contentPadding: contentPadding,
      ),
    );
  }
}
