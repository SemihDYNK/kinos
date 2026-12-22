import 'package:flutter/material.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/providers/seerr_search_provider.dart';
import 'package:kinos/screens/seerr/widgets/seerr_filter_dialogs.dart';
import 'package:kinos/screens/shared/chips/category_chip.dart';
import 'package:kinos/screens/shared/chips/filter_button.dart';
import 'package:kinos/seerr/seerr_models.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/map_bool_helper.dart';
import 'package:kinos/util/refresh_state.dart';

class SeerrFilterChips extends ConsumerWidget {
  const SeerrFilterChips({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchState = ref.watch(seerrSearchProvider);
    final searchMode = searchState.searchMode;
    final filters = searchState.filters;
    final notifier = ref.read(seerrSearchProvider.notifier);
    final watchRegions = searchState.watchProviderRegions;
    final selectedWatchProviders =
        filters.watchProviders.values.where((v) => v).length;
    final showFilters = searchMode == SeerrSearchMode.discoverMovies ||
        searchMode == SeerrSearchMode.discoverTv;

    final chips = [
      if (showFilters) ...[
        if (filters.genres.isNotEmpty)
          CategoryChip<SeerrGenre>(
            label: Text(context.localized
                .genre(filters.genres.values.where((v) => v).length)),
            items: filters.genres,
            activeIcon: IconsaxPlusBold.hierarchy_2,
            labelBuilder: (item) => Text(item.name ?? ''),
            onSave: (value) {
              notifier.setGenres(value);
              context.refreshData();
            },
            onClear: () {
              notifier.setGenres(filters.genres.setAll(false));
              context.refreshData();
            },
          ),
        if (searchMode == SeerrSearchMode.discoverMovies)
          Builder(
              builder: (context) => FilterButton(
                    isSelected: filters.studio != null,
                    icon: filters.studio != null
                        ? IconsaxPlusBold.building
                        : null,
                    label: Text(
                        filters.studio?.name ?? context.localized.studio(1)),
                    onPressed: () =>
                        openStudioFilter(context, notifier, filters.studio),
                  )),
        Builder(
            builder: (context) => FilterButton(
                  isSelected:
                      filters.yearGte != null || filters.yearLte != null,
                  icon: IconsaxPlusBold.calendar_1,
                  label: Text(
                      yearLabel(context, (filters.yearGte, filters.yearLte))),
                  onPressed: () => openRangeFilter(
                    context,
                    title: context.localized.year(1),
                    range: SeerrRange.years(),
                    start: filters.yearGte?.toDouble(),
                    end: filters.yearLte?.toDouble(),
                    onChanged: (start, end) {
                      notifier.setYearRangeWithoutSubmit(
                          minYear: start?.round(), maxYear: end?.round());
                      if (context.mounted) context.refreshData();
                    },
                  ),
                )),
        if (watchRegions.isNotEmpty)
          SeerrRegionMenu(
              notifier: notifier,
              current: filters.watchRegion,
              regions: watchRegions),
        if (filters.watchProviders.isNotEmpty)
          CategoryChip<SeerrWatchProvider>(
            label: Text(
                context.localized.streamingServices(selectedWatchProviders)),
            activeIcon: IconsaxPlusBold.video,
            items: filters.watchProviders,
            labelBuilder: (item) => Row(
              spacing: 8,
              children: [
                if (item.logoUrl?.isNotEmpty == true)
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: CachedNetworkImage(
                        imageUrl: item.logoUrl!,
                        fit: BoxFit.contain,
                        key: ValueKey(item.providerName),
                        placeholder: (context, url) => const SizedBox(),
                        errorWidget: (context, url, error) => const SizedBox(),
                      ),
                    ),
                  ),
                Flexible(child: Text(item.providerName ?? '')),
              ],
            ),
            onSave: (value) {
              notifier.setWatchProviders(value);
              context.refreshData();
            },
            onClear: () {
              notifier.setWatchProviders(filters.watchProviders.setAll(false));
              context.refreshData();
            },
          ),
        Builder(
            builder: (context) => FilterButton(
                  isSelected: filters.voteAverageGte != null ||
                      filters.voteAverageLte != null,
                  icon: filters.voteAverageGte != null ||
                          filters.voteAverageLte != null
                      ? IconsaxPlusBold.star
                      : null,
                  label: Text(ratingLabel(context, filters)),
                  onPressed: () => openRangeFilter(
                    context,
                    title: context.localized.rating(1),
                    range: SeerrRange.rating,
                    start: filters.voteAverageGte,
                    end: filters.voteAverageLte,
                    onChanged: (start, end) {
                      notifier.setVoteAverageRange(start, end);
                      if (context.mounted) context.refreshData();
                    },
                  ),
                )),
        if (filters.certifications.isNotEmpty)
          CategoryChip<SeerrCertification>(
            label: Text(context.localized.contentRating),
            items: filters.certifications,
            labelBuilder: (item) => Text(item.certification ?? ''),
            onSave: (value) {
              notifier.setCertifications(value);
              context.refreshData();
            },
            onClear: () {
              notifier.setCertifications(filters.certifications.setAll(false));
              context.refreshData();
            },
          ),
        if (searchMode == SeerrSearchMode.discoverMovies)
          Builder(
              builder: (context) => FilterButton(
                    isSelected: filters.runtimeGte != null ||
                        filters.runtimeLte != null,
                    icon:
                        filters.runtimeGte != null || filters.runtimeLte != null
                            ? IconsaxPlusBold.timer
                            : null,
                    label: Text(runtimeLabel(context, filters)),
                    onPressed: () => openRangeFilter(
                      context,
                      title: context.localized.runTime,
                      range: SeerrRange.runtime,
                      start: filters.runtimeGte?.toDouble(),
                      end: filters.runtimeLte?.toDouble(),
                      onChanged: (start, end) {
                        notifier.setRuntimeRange(start?.round(), end?.round());
                        if (context.mounted) context.refreshData();
                      },
                    ),
                  )),
      ],
    ];

    return FocusTraversalGroup(
      policy: ReadingOrderTraversalPolicy(),
      child: Row(
        spacing: AppSpacing.xxs,
        children: [
          SeerrModeMenu(notifier: notifier, current: searchMode),
          const VerticalDivider(),
          ...chips,
        ],
      ),
    );
  }
}
