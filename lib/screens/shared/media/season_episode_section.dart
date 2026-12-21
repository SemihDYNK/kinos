import 'package:kinos/stats/seen_elsewhere.dart';
import 'package:kinos/screens/shared/media_navigation.dart';
import 'package:kinos/widgets/shared/status_card.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:flutter/services.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:flutter/material.dart';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/season_model.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/humanize_duration.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/text_metrics.dart';
import 'package:kinos/util/item_base_model/item_base_model_extensions.dart';
import 'package:kinos/util/item_base_model/play_item_helpers.dart';
import 'package:kinos/widgets/shared/item_actions.dart';
import 'package:kinos/widgets/shared/labeled_selector.dart';
import 'package:kinos/widgets/shared/media_progress_bar.dart';
import 'package:kinos/widgets/shared/media_thumbnail.dart';
import 'package:kinos/widgets/shared/glass_button.dart'
    show glassIconButtonStyle;
import 'package:kinos/widgets/shared/glass_tabs.dart';
import 'package:kinos/screens/shared/media/episode_row.dart';
import 'package:kinos/screens/shared/media/item_context_menu.dart'
    show lastItemMenuAt;
import 'package:kinos/stats/watch_date/watch_date_menu.dart'
    show showWatchDateDialog;
import 'package:kinos/util/refresh_state.dart';

/// Sélecteur de saison ([LabeledSelector], même composant que les
/// sélecteurs de piste juste au-dessus) puis grille des épisodes de la
/// saison choisie — une seule saison affichée à la fois, jamais une
/// rangée par saison empilée (l'ancienne présentation, en carrousels
/// horizontaux).
class SeasonEpisodeSection extends ConsumerStatefulWidget {
  final List<SeasonModel> seasons;
  final bool seriesPresentation;
  final EdgeInsets contentPadding;

  /// Saison présélectionnée (ex. celle de l'épisode "à suivre") — repli
  /// sur la première saison si absente ou introuvable.
  final String? initialSeasonId;

  /// Prévient la fiche de la saison choisie dans la capsule.
  final ValueChanged<String>? onSeasonSelected;

  const SeasonEpisodeSection({
    required this.seasons,
    this.seriesPresentation = false,
    required this.contentPadding,
    this.initialSeasonId,
    this.onSeasonSelected,
    super.key,
  });

  @override
  ConsumerState<SeasonEpisodeSection> createState() =>
      _SeasonEpisodeSectionState();
}

class _SeasonEpisodeSectionState extends ConsumerState<SeasonEpisodeSection> {
  String? _selectedSeasonId;

  /// Sens du dernier changement de saison : la rangée arrive de ce côté.
  int _direction = 1;

  @override
  void initState() {
    super.initState();
    _selectedSeasonId = widget.initialSeasonId;
  }

  /// Toute la saison au journal, d'un coup : aujourd'hui, à la sortie ou
  /// une autre date, comme pour un film. Le menu s'ouvre sous le bouton.
  Future<void> _markSeason(BuildContext button, SeasonModel season) async {
    final box = button.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      lastItemMenuAt = box.localToGlobal(box.size.bottomLeft(Offset.zero));
    }
    await showWatchDateDialog(context, ref, season, onChanged: (_) {
      if (mounted) context.refreshData();
    });
  }

  /// Une coche ronde au bout de la capsule : toute la saison au journal.
  /// Le même menu s'ouvre au clic droit sur l'onglet de la saison.
  Widget _seasonButton(SeasonModel season) {
    final seen = season.episodes.isNotEmpty &&
        season.episodes.every((e) => e.userData.played);
    return Builder(
      builder: (button) => IconButton(
        style: glassIconButtonStyle,
        tooltip:
            seen ? 'Saison vue · modifier la date' : 'Marquer la saison vue',
        onPressed: () => _markSeason(button, season),
        icon: Icon(seen ? AppIcons.watchedSelected : AppIcons.watched),
      ),
    );
  }

  String _seasonLabel(BuildContext context, SeasonModel season) =>
      season.seasonName.trim().isNotEmpty &&
              season.seasonName != context.localized.season(1)
          ? season.seasonName
          : '${context.localized.season(1)} ${season.season}';

  @override
  Widget build(BuildContext context) {
    final withEpisodes =
        widget.seasons.where((season) => season.episodes.isNotEmpty).toList();
    if (withEpisodes.isEmpty) return const SizedBox.shrink();

    final selected = withEpisodes
            .firstWhereOrNull((season) => season.id == _selectedSeasonId) ??
        withEpisodes.first;

    // Fiche série : les saisons dans une capsule de verre (pastille qui
    // glisse), puis une seule rangée d'épisodes, ouverte là où on en est.
    if (widget.seriesPresentation) {
      final index = withEpisodes.indexOf(selected);
      return Padding(
        padding: widget.contentPadding.copyWith(top: 0, bottom: 0),
        child: FocusTraversalGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                if (withEpisodes.length > 1)
                  Flexible(
                      child: FrostedSurface(
                    color: AppNavigation.surface,
                    borderRadius: AppTopNavigation.capsuleBorder,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xxs),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: GlassTabs(activeIndex: index, children: [
                          for (final season in withEpisodes)
                            // Clic droit : toute la saison au journal.
                            GestureDetector(
                              onSecondaryTapDown: (details) {
                                lastItemMenuAt = details.globalPosition;
                                showWatchDateDialog(context, ref, season,
                                    onChanged: (_) {
                                  if (mounted) context.refreshData();
                                });
                              },
                              child: GlassTab(
                                compact: true,
                                label: _seasonLabel(context, season),
                                active: season.id == selected.id,
                                onTap: () {
                                  setState(() {
                                    _direction =
                                        withEpisodes.indexOf(season) >= index
                                            ? 1
                                            : -1;
                                    _selectedSeasonId = season.id;
                                  });
                                  widget.onSeasonSelected?.call(season.id);
                                },
                              ),
                            ),
                        ]),
                      ),
                    ),
                  ))
                else
                  Text(_seasonLabel(context, selected),
                      style: AppTypography.sectionTitleSmall),
                const SizedBox(width: AppSpacing.md),
                _seasonButton(selected),
              ]),
              const SizedBox(height: AppSpacing.md),
              AnimatedSwitcher(
                duration: AppMotion.enabled(context)
                    ? AppDurations.pillSlide
                    : Duration.zero,
                // L'ancienne rangée sort d'abord (le premier tiers), la
                // nouvelle n'entre qu'ensuite : jamais deux rangées, ni
                // leurs titres, superposées.
                switchInCurve: const Interval(AppDetailLayout.seasonSwapGap, 1,
                    curve: Curves.easeOutCubic),
                switchOutCurve: const Interval(
                    1 - AppDetailLayout.seasonSwapGap, 1,
                    curve: Curves.easeInCubic),
                layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.topLeft,
                    children: [...previous, if (current != null) current]),
                transitionBuilder: (child, animation) {
                  final incoming = child.key == ValueKey(selected.id);
                  final offset = Tween(
                          begin: Offset(
                              AppDetailLayout.episodeRowSlide *
                                  _direction *
                                  (incoming ? 1 : -1),
                              0),
                          end: Offset.zero)
                      .animate(animation);
                  return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(position: offset, child: child));
                },
                child: EpisodeRow(
                    key: ValueKey(selected.id), episodes: selected.episodes),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: widget.contentPadding.copyWith(top: 0, bottom: 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final targetTileWidth = widget.seriesPresentation
              ? AppDetailLayout.seriesEpisodeWidth
              : AppGlass.episodeTargetWidth;
          final columns =
              (constraints.maxWidth / (targetTileWidth + AppSpacing.sm))
                  .floor()
                  .clamp(
                      2,
                      widget.seriesPresentation
                          ? AppDetailLayout.seriesEpisodeColumns
                          : 5);
          final tileWidth =
              (constraints.maxWidth - (columns - 1) * AppSpacing.sm) / columns;
          // Vignette 16:9 + libellé (numéro/titre, une ligne) + durée (une
          // ligne) — même principe de calcul que _CastGrid : la hauteur de
          // rangée découle de la largeur de vignette réelle, jamais d'un
          // ratio fixe approximatif. `mainAxisExtent` (pixels exacts), pas
          // `childAspectRatio` (converti en pixels par le delegate via une
          // division flottante — l'arrondi qui en ressort peut être
          // inférieur de quelques dixièmes de pixel à `tileHeight`, que le
          // libellé sous l'image réclame quand même en entier : débordement
          // visible en debug, bande rayée).
          //
          // Hauteur des lignes de texte mesurée réellement
          // (`measuredLineHeight`, pas `fontSize * height` : cette
          // approximation sous-évalue légèrement la hauteur de ligne
          // effective) et budget explicite du padding que `FocusRing`
          // retire à son enfant (`FocusRing.contentInset`) — sans ce
          // second terme, `_EpisodeTile` (enrobé dans un `FocusRing`
          // juste en dessous) débordait de 0,5 px sur chaque cellule,
          // quelle que soit la largeur de fenêtre : un budget qui ne
          // compte que l'image et le libellé oublie l'anneau de focus qui
          // entoure la cellule entière.
          final titleHeight = measuredLineHeight(
              context, Theme.of(context).textTheme.bodyMedium);
          final runtimeHeight = measuredLineHeight(
              context, Theme.of(context).textTheme.bodySmall);
          final tileHeight = tileWidth * 9 / 16 +
              AppSpacing.xs +
              titleHeight +
              runtimeHeight +
              FocusRing.contentInset(context);

          return FocusTraversalGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.seriesPresentation) ...[
                  Wrap(
                      spacing: AppSpacing.md,
                      runSpacing: AppSpacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(context.localized.episode(2),
                            style: AppTypography.sectionTitleSmall),
                        FrostedSurface(
                            borderRadius: AppRadii.controlBorder,
                            child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.xs),
                                child: withEpisodes.length > 1
                                    ? LabeledSelector(
                                        label: '',
                                        value: _seasonLabel(context, selected),
                                        options: withEpisodes
                                            .map((season) => (
                                                  label: _seasonLabel(
                                                      context, season),
                                                  selected:
                                                      season.id == selected.id,
                                                  subtitle: null,
                                                  onSelect: () => setState(() =>
                                                      _selectedSeasonId =
                                                          season.id)
                                                ))
                                            .toList())
                                    : Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: AppSpacing.xs),
                                        child: Text(
                                            _seasonLabel(context, selected))))),
                        Text(
                            '${selected.episodes.length} ${context.localized.episode(selected.episodes.length)}',
                            style: Theme.of(context).textTheme.bodySmall),
                      ]),
                  const SizedBox(height: AppSpacing.md),
                ] else if (withEpisodes.length > 1) ...[
                  LabeledSelector(
                    label: context.localized.season(1),
                    value: _seasonLabel(context, selected),
                    options: withEpisodes
                        .map((season) => (
                              label: _seasonLabel(context, season),
                              selected: season.id == selected.id,
                              subtitle: null,
                              onSelect: () =>
                                  setState(() => _selectedSeasonId = season.id),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                GridView.builder(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: selected.episodes.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: AppSpacing.sm,
                    mainAxisSpacing: AppSpacing.md,
                    mainAxisExtent: tileHeight,
                  ),
                  itemBuilder: (context, index) =>
                      _EpisodeTile(episode: selected.episodes[index]),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _EpisodeTile extends ConsumerWidget {
  final EpisodeModel episode;

  const _EpisodeTile({required this.episode});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void openMenu([Offset? position]) {
      final box = context.findRenderObject() as RenderBox?;
      final point = position ?? box?.localToGlobal(Offset.zero) ?? Offset.zero;
      showGlassMenu(
          context: context,
          position:
              RelativeRect.fromLTRB(point.dx, point.dy, point.dx, point.dy),
          items: episode
              .generateActions(context, ref)
              .popupMenuItems(useIcons: true));
    }

    return MediaNavigation(
        previewImage: episode.images?.thumb ?? episode.images?.primary,
        key: ValueKey(episode.id),
        builder: (context) => Focus(
            canRequestFocus: false,
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent &&
                  (event.logicalKey == LogicalKeyboardKey.contextMenu ||
                      (event.logicalKey == LogicalKeyboardKey.f10 &&
                          HardwareKeyboard.instance.isShiftPressed))) {
                openMenu();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: Tooltip(
                message: '${context.localized.moreOptions} · Shift+F10',
                child: FocusRing(
                  focusNode: MediaNavigationScope.focusOf(context),
                  borderRadius: AppRadii.controlBorder,
                  onActivate: () => episode.play(context, ref),
                  child: ExcludeFocus(
                    child: InkWell(
                      onTap: () => episode.play(context, ref),
                      onSecondaryTapDown: (details) =>
                          openMenu(details.globalPosition),
                      borderRadius: AppRadii.controlBorder,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AspectRatio(
                            aspectRatio: AppMedia.resumeAspectRatio,
                            child: ClipRRect(
                              borderRadius: AppRadii.controlBorder,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  MediaArtwork(
                                      child: MediaThumbnail(
                                    thumbnail: episode.images?.thumb ??
                                        episode.images?.backDrop?.firstOrNull ??
                                        ((episode.primaryRatio ??
                                                    AppMedia
                                                        .resumeAspectRatio) >=
                                                1
                                            ? episode.images?.primary
                                            : null),
                                    fallback: episode.images?.primary,
                                  )),
                                  if (episode.userData.played)
                                    const Positioned(
                                      top: AppSpacing.xxs,
                                      right: AppSpacing.xxs,
                                      child: StatusCard(
                                          child: Icon(AppIcons.watched)),
                                    )
                                  else
                                    Positioned(
                                      top: AppSpacing.xxs,
                                      right: AppSpacing.xxs,
                                      child: SeenElsewhereBadge(item: episode),
                                    ),
                                  MediaProgressBar(
                                      progress: episode.userData.progress),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            '${episode.episodeRange}. ${episode.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: AppColors.textPrimary),
                          ),
                          if (episode.overview.runTime != null)
                            Text(
                              episode.overview.runTime.humanize ?? '',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  ),
                ))));
  }
}
