import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:iconsax_plus/iconsax_plus.dart';

import 'package:kinos/jellyfin/jellyfin_open_api.enums.swagger.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/models/library_search/library_search_model.dart';
import 'package:kinos/models/library_search/library_search_options.dart';
import 'package:kinos/providers/server_capabilities_provider.dart';
import 'package:kinos/providers/library_search_provider.dart';
import 'package:kinos/screens/seerr/widgets/seerr_filter_dialogs.dart';
import 'package:kinos/screens/shared/chips/category_chip.dart';
import 'package:kinos/screens/shared/chips/filter_button.dart';
import 'package:kinos/screens/shared/chips/filter_menu.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/map_bool_helper.dart';
import 'package:kinos/util/refresh_state.dart';
import 'package:kinos/widgets/shared/anchored_popover.dart';
import 'package:kinos/widgets/shared/glass_panel.dart';

class LibraryFilterChips extends ConsumerStatefulWidget {
  const LibraryFilterChips(
      {this.quickOnly = false, this.wrap = false, super.key});
  final bool quickOnly;

  /// Dans le panneau de verre : une ligne par filtre.
  final bool wrap;

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _LibraryFilterChipsState();
}

class _LibraryFilterChipsState extends ConsumerState<LibraryFilterChips> {
  /// Un filtre qui s'allume ou s'éteint : une ligne cochée dans le panneau.
  Widget _toggle(
          {required bool isSelected,
          IconData? icon,
          required Widget label,
          required VoidCallback onPressed,
          VoidCallback? onLongPress}) =>
      widget.wrap
          ? PanelChoice(label: label, selected: isSelected, onTap: onPressed)
          : FilterButton(
              isSelected: isSelected,
              icon: icon,
              label: label,
              onPressed: onPressed,
              onLongPress: onLongPress);

  @override
  Widget build(BuildContext context) {
    final uniqueKey = widget.key ?? UniqueKey();
    final libraryProvider =
        ref.watch(librarySearchProvider(uniqueKey).notifier);
    final groupBy = ref.watch(
        librarySearchProvider(uniqueKey).select((v) => v.filters.groupBy));
    final favourites = ref.watch(
        librarySearchProvider(uniqueKey).select((v) => v.filters.favourites));
    final recursive = ref.watch(
        librarySearchProvider(uniqueKey).select((v) => v.filters.recursive));
    final hideEmpty = ref.watch(librarySearchProvider(uniqueKey)
        .select((v) => v.filters.hideEmptyShows));
    final librarySearchResults = ref.watch(librarySearchProvider(uniqueKey));

    final watched = librarySearchResults.filters.itemFilters;
    final seen = watched[ItemFilter.isplayed] ?? false;
    final unseen = watched[ItemFilter.isunplayed] ?? false;

    final chips = [
      // Trois choix sans cadre, comme « Tout, Films, Séries » de Découvrir.
      if (widget.quickOnly)
        for (final (label, played, unplayed) in const [
          ('Tous', false, false),
          ('Non vus', false, true),
          ('Vus', true, false),
        ])
          FilterButton(
            choice: true,
            isSelected: seen == played && unseen == unplayed,
            label: Text(label),
            onPressed: () => libraryProvider.setFilters({
              ...watched,
              ItemFilter.isplayed: played,
              ItemFilter.isunplayed: unplayed,
            }),
          ),
      if (!widget.quickOnly && librarySearchResults.folderOverwrite.isEmpty)
        CategoryChip(
          label: Text(context.localized.library(2)),
          items: librarySearchResults.views.sortByKey((value) => value.name),
          labelBuilder: (item) => Text(item.name),
          onSave: (value) => libraryProvider.setViews(value),
          onClear: () => libraryProvider
              .setViews(librarySearchResults.views.setAll(false)),
        )
      else if (!widget.quickOnly &&
          librarySearchResults.folderOverwrite.length > 1)
        CategoryChip(
          label: Text(context.localized.mediaTypeFolder(2)),
          items: librarySearchResults.folderOverwrite
              .sortByKey((value) => value.name),
          labelBuilder: (item) => Text(item.name),
          onSave: (value) => libraryProvider.setFolderOverwrite(value),
          onClear: () => libraryProvider.setFolderOverwrite(
              librarySearchResults.folderOverwrite.setAll(false)),
        ),
      if (!widget.quickOnly)
        CategoryChip<KinosItemType>(
          label: Text(context.localized
              .type(librarySearchResults.filters.types.length)),
          items: librarySearchResults.filters.types
              .sortByKey((value) => value.label(context.localized)),
          activeIcon: IconsaxPlusBold.filter_tick,
          labelBuilder: (item) => Row(
            children: [
              Icon(item.icon),
              const SizedBox(width: 12),
              Text(item.label(context.localized)),
            ],
          ),
          onSave: (value) => libraryProvider.setTypes(value),
          onClear: () => libraryProvider
              .setTypes(librarySearchResults.filters.types.setAll(false)),
        ),
      if (!widget.quickOnly && ref.watch(serverCapabilitiesProvider).favourites)
        _toggle(
          isSelected: favourites != null,
          icon: switch (favourites) {
            true => IconsaxPlusBold.heart,
            false => IconsaxPlusBold.heart_slash,
            null => null,
          },
          label: Text(context.localized.favorites),
          onLongPress: () {
            libraryProvider.setFavourites(null);
            context.refreshData();
          },
          onPressed: () {
            final newValue = switch (favourites) {
              true => false,
              false => null,
              null => true,
            };
            libraryProvider.setFavourites(newValue);
            context.refreshData();
          },
        ),
      if (!widget.quickOnly)
        _toggle(
          isSelected: recursive == true,
          icon: recursive == true ? IconsaxPlusBold.tick_circle : null,
          label: Text(context.localized.recursive),
          onPressed: () {
            libraryProvider.toggleRecursive();
            context.refreshData();
          },
        ),
      if (librarySearchResults.filters.genres.isNotEmpty)
        CategoryChip<String>(
          label: Text(context.localized
              .genre(librarySearchResults.filters.genres.length)),
          activeIcon: IconsaxPlusBold.hierarchy_2,
          items: librarySearchResults.filters.genres,
          labelBuilder: (item) => Text(item),
          onSave: (value) => libraryProvider.setGenres(value),
          onClear: () => libraryProvider
              .setGenres(librarySearchResults.filters.genres.setAll(false)),
        ),
      if (librarySearchResults.filters.years.isNotEmpty)
        CategoryChip<int>(
          label: Text(librarySearchResults.yearRange.$1 == null &&
                  librarySearchResults.yearRange.$2 == null
              ? context.localized.year(1)
              : yearLabel(context, librarySearchResults.yearRange)),
          activeIcon: IconsaxPlusBold.calendar_1,
          items: Map.fromEntries(
              librarySearchResults.filters.years.entries.toList()
                ..sort((a, b) => b.key.compareTo(a.key))),
          labelBuilder: (item) => Text('$item'),
          onSave: (value) => libraryProvider.setYears(value),
          onClear: () => libraryProvider
              .setYears(librarySearchResults.filters.years.setAll(false)),
        ),
      if (!widget.quickOnly && librarySearchResults.filters.studios.isNotEmpty)
        CategoryChip<Studio>(
          label: Text(context.localized
              .studio(librarySearchResults.filters.studios.length)),
          activeIcon: IconsaxPlusBold.airdrop,
          items: librarySearchResults.filters.studios,
          labelBuilder: (item) => Text(item.name),
          onSave: (value) => libraryProvider.setStudios(value),
          onClear: () => libraryProvider
              .setStudios(librarySearchResults.filters.studios.setAll(false)),
        ),
      if (!widget.quickOnly && librarySearchResults.filters.tags.isNotEmpty)
        CategoryChip<String>(
          label: Text(context.localized
              .label(librarySearchResults.filters.tags.length)),
          activeIcon: Icons.label_rounded,
          items: librarySearchResults.filters.tags,
          labelBuilder: (item) => Text(item),
          onSave: (value) => libraryProvider.setTags(value),
          onClear: () => libraryProvider
              .setTags(librarySearchResults.filters.tags.setAll(false)),
        ),
      if (!widget.quickOnly)
        FilterMenu(
          isSelected: groupBy != GroupBy.none,
          title: context.localized.group,
          value: groupBy == GroupBy.none ? null : groupBy.value(context),
          icon: groupBy != GroupBy.none ? IconsaxPlusBold.bag_tick : null,
          label: Text(context.localized.group),
          options: [
            for (final group in GroupBy.values)
              PopoverOption(
                content: Text(group.value(context)),
                selected: group == groupBy,
                onSelect: () => libraryProvider.setGroupBy(group),
              ),
          ],
        ),
      if (!widget.quickOnly)
        CategoryChip<ItemFilter>(
          // Dans le panneau « Filtres », une ligne « Filtres » ne dirait rien.
          label: Text(widget.wrap
              ? 'État'
              : context.localized
                  .filter(librarySearchResults.filters.itemFilters.length)),
          items: librarySearchResults.filters.itemFilters,
          labelBuilder: (item) => Text(item.label(context)),
          onSave: (value) => libraryProvider.setFilters(
              {...librarySearchResults.filters.itemFilters, ...value}),
          onClear: () => libraryProvider.setFilters(
              librarySearchResults.filters.itemFilters.setAll(false)),
        ),
      if (!widget.quickOnly &&
          librarySearchResults.filters.types[KinosItemType.series] == true)
        _toggle(
          isSelected: !hideEmpty,
          icon: !hideEmpty ? IconsaxPlusBold.ghost : null,
          label: Text(!hideEmpty
              ? context.localized.hideEmpty
              : context.localized.showEmpty),
          onPressed: libraryProvider.toggleEmptyShows,
        ),
      if (!widget.quickOnly &&
          librarySearchResults.filters.officialRatings.isNotEmpty)
        CategoryChip<String>(
          label: Text(context.localized
              .rating(librarySearchResults.filters.officialRatings.length)),
          activeIcon: Icons.star_rate_rounded,
          items: librarySearchResults.filters.officialRatings,
          labelBuilder: (item) => Text(item),
          onSave: (value) => libraryProvider.setRatings(value),
          onClear: () => libraryProvider.setRatings(
              librarySearchResults.filters.officialRatings.setAll(false)),
        ),
    ];

    return FocusTraversalGroup(
      policy: ReadingOrderTraversalPolicy(),
      child: widget.wrap
          ? FilterRows(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: chips))
          : Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.xxs,
              children: chips,
            ),
    );
  }
}

class LibraryActiveFilters extends ConsumerWidget {
  const LibraryActiveFilters({required this.providerKey, super.key});
  final Key providerKey;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(librarySearchProvider(providerKey));
    final notifier = ref.read(librarySearchProvider(providerKey).notifier);
    final filters = state.filters;
    final chips = <(String, VoidCallback)>[
      for (final genre in filters.genres.included)
        (genre, () => notifier.setGenres({...filters.genres, genre: false})),
      for (final studio in filters.studios.included)
        (
          studio.name,
          () => notifier.setStudios({...filters.studios, studio: false})
        ),
      for (final tag in filters.tags.included)
        (tag, () => notifier.setTags({...filters.tags, tag: false})),
      for (final rating in filters.officialRatings.included)
        (
          rating,
          () => notifier.setRatings({...filters.officialRatings, rating: false})
        ),
      for (final filter in filters.itemFilters.included)
        (
          filter.label(context),
          () => notifier.setFilters({...filters.itemFilters, filter: false})
        ),
      if (filters.years.included.isNotEmpty)
        (
          yearLabel(context, state.yearRange),
          () => notifier.setYears(filters.years.setAll(false))
        ),
      if (filters.favourites != null)
        (context.localized.favorites, () => notifier.setFavourites(null)),
      if (filters.groupBy != GroupBy.none)
        (
          filters.groupBy.value(context),
          () => notifier.setGroupBy(GroupBy.none)
        ),
    ];
    if (chips.isEmpty) return const SizedBox.shrink();
    return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final chip in chips)
              InputChip(
                  label: Text(chip.$1),
                  onDeleted: chip.$2,
                  deleteButtonTooltipMessage: 'Supprimer'),
            TextButton(
                onPressed: notifier.clearRefinements,
                child: const Text('Effacer')),
          ],
        ));
  }
}
