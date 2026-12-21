import 'dart:ui' show ImageFilter;

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/stats/seen_elsewhere.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/screens/shared/media_navigation.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/humanize_duration.dart';
import 'package:kinos/util/item_base_model/item_base_model_extensions.dart';
import 'package:kinos/util/item_base_model/play_item_helpers.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/text_metrics.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/glass_button.dart';
import 'package:kinos/widgets/shared/item_actions.dart';
import 'package:kinos/widgets/shared/media_progress_bar.dart';
import 'package:kinos/widgets/shared/media_thumbnail.dart';
import 'package:kinos/widgets/shared/status_card.dart';

/// L'épisode où l'on en est : celui entamé, sinon le premier pas vu, sinon
/// le premier.
int resumeEpisodeIndex(List<EpisodeModel> episodes) {
  final started =
      episodes.indexWhere((e) => !e.userData.played && e.userData.progress > 0);
  if (started >= 0) return started;
  final unseen = episodes.indexWhere((e) => !e.userData.played);
  return unseen >= 0 ? unseen : 0;
}

/// Les épisodes d'une saison sur une seule rangée, qui s'ouvre sur
/// l'épisode où l'on en est (le précédent reste visible à gauche).
/// Molette, flèches au survol, ou ← → au clavier ; l'épisode qui prend le
/// focus vient se placer dans la vue.
class EpisodeRow extends ConsumerStatefulWidget {
  const EpisodeRow({required this.episodes, super.key});
  final List<EpisodeModel> episodes;

  @override
  ConsumerState<EpisodeRow> createState() => _EpisodeRowState();
}

class _EpisodeRowState extends ConsumerState<EpisodeRow> {
  late final _scroll = ScrollController();
  bool _hovered = false;

  static const _width = AppDetailLayout.seriesEpisodeWidth;
  static const _gap = AppSpacing.md;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final index = resumeEpisodeIndex(widget.episodes);
      // L'épisode d'avant reste en vue : on sait d'où l'on vient.
      final target =
          (index - 1).clamp(0, widget.episodes.length) * (_width + _gap);
      _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _page(int direction) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    _scroll.animateTo(
        (position.pixels + direction * position.viewportDimension * .8)
            .clamp(0.0, position.maxScrollExtent),
        duration:
            AppMotion.enabled(context) ? AppDurations.pillSlide : Duration.zero,
        curve: AppMotion.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final spoilers =
        ref.watch(clientSettingsProvider.select((s) => s.blurUpcomingEpisodes));
    final resume = resumeEpisodeIndex(widget.episodes);
    final text = Theme.of(context).textTheme;
    final height = _width * 9 / 16 +
        AppSpacing.xs +
        measuredLineHeight(context, text.bodyMedium) +
        measuredLineHeight(context, text.bodySmall) +
        FocusRing.contentInset(context) +
        AppSpacing.sm * 2;
    Widget arrow(IconData icon, String tooltip, int direction) =>
        AnimatedOpacity(
          opacity: _hovered ? 1 : 0,
          duration:
              AppMotion.enabled(context) ? AppDurations.hover : Duration.zero,
          child: IconButton(
            style: glassIconButtonStyle,
            tooltip: tooltip,
            onPressed: () => _page(direction),
            icon: Icon(icon),
          ),
        );
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: SizedBox(
        height: height,
        child: Stack(clipBehavior: Clip.none, children: [
          ListView.separated(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            itemCount: widget.episodes.length,
            separatorBuilder: (_, __) => const SizedBox(width: _gap),
            itemBuilder: (context, index) {
              final episode = widget.episodes[index];
              final seen =
                  episode.userData.played || episode.userData.progress > 0;
              return SizedBox(
                width: _width,
                child: _RowEpisodeTile(
                  episode: episode,
                  current: index == resume,
                  // Anti-spoil : pas vu, et pas celui qu'on va reprendre.
                  hidden: spoilers && !seen && index != resume,
                ),
              );
            },
          ),
          // Les flèches restent dans la rangée : hors de ses limites, un
          // bouton ne reçoit pas la souris, et la survoler l'efface.
          Positioned(
              left: AppSpacing.xs,
              top: _width * 9 / 32 - AppSpacing.md,
              child:
                  arrow(Icons.chevron_left_rounded, 'Épisodes précédents', -1)),
          Positioned(
              right: AppSpacing.xs,
              top: _width * 9 / 32 - AppSpacing.md,
              child:
                  arrow(Icons.chevron_right_rounded, 'Épisodes suivants', 1)),
        ]),
      ),
    );
  }
}

class _RowEpisodeTile extends ConsumerStatefulWidget {
  const _RowEpisodeTile(
      {required this.episode, required this.current, required this.hidden});
  final EpisodeModel episode;
  final bool current;

  /// Masqué tant qu'on ne l'a pas dévoilé (anti-spoil).
  final bool hidden;

  @override
  ConsumerState<_RowEpisodeTile> createState() => _RowEpisodeTileState();
}

class _RowEpisodeTileState extends ConsumerState<_RowEpisodeTile> {
  bool _revealed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final episode = widget.episode;
    final masked = widget.hidden && !_revealed;
    final text = Theme.of(context).textTheme;
    final motion = AppMotion.enabled(context);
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

    final thumbnail = MediaThumbnail(
      thumbnail: episode.images?.thumb ??
          episode.images?.backDrop?.firstOrNull ??
          ((episode.primaryRatio ?? AppMedia.resumeAspectRatio) >= 1
              ? episode.images?.primary
              : null),
      fallback: episode.images?.primary,
    );

    return MediaNavigation(
      previewImage: episode.images?.thumb ?? episode.images?.primary,
      key: ValueKey(episode.id),
      builder: (context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        // L'épisode qui prend le focus vient dans la vue.
        onFocusChange: (focused) {
          if (!focused) return;
          Scrollable.ensureVisible(context,
              alignment: .5,
              duration: motion ? AppDurations.pillSlide : Duration.zero,
              curve: AppMotion.easeOut);
        },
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
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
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
                hoverColor: Colors.transparent,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedScale(
                      scale: _hovered ? AppDetailLayout.episodeHoverScale : 1,
                      duration: motion ? AppDurations.hover : Duration.zero,
                      curve: AppMotion.easeOut,
                      child: AspectRatio(
                        aspectRatio: AppMedia.resumeAspectRatio,
                        child: DecoratedBox(
                          position: DecorationPosition.foreground,
                          decoration: BoxDecoration(
                            borderRadius: AppRadii.controlBorder,
                            // L'épisode en cours : un liseré de la teinte
                            // claire de la fiche.
                            border: widget.current
                                ? Border.all(
                                    color: GlassTint.lightOf(context) ??
                                        AppColors.textPrimary,
                                    width: 2)
                                : null,
                          ),
                          child: ClipRRect(
                            borderRadius: AppRadii.controlBorder,
                            child: Stack(fit: StackFit.expand, children: [
                              MediaArtwork(
                                  child: masked
                                      ? ImageFiltered(
                                          imageFilter: ImageFilter.blur(
                                              sigmaX:
                                                  AppDetailLayout.spoilerBlur,
                                              sigmaY:
                                                  AppDetailLayout.spoilerBlur,
                                              tileMode: TileMode.decal),
                                          child: thumbnail)
                                      : thumbnail),
                              if (masked) ...[
                                ColoredBox(
                                    color: AppColors.scrim.withValues(
                                        alpha: AppDetailLayout.spoilerVeil)),
                                Center(
                                  child: OutlinedButton(
                                    onPressed: () =>
                                        setState(() => _revealed = true),
                                    child: const Text("Afficher l'épisode"),
                                  ),
                                ),
                              ],
                              if (widget.hidden && _revealed)
                                Positioned(
                                  top: AppSpacing.xxs,
                                  right: AppSpacing.xxs,
                                  child: OutlinedButton(
                                    onPressed: () =>
                                        setState(() => _revealed = false),
                                    child: const Text('Masquer'),
                                  ),
                                ),
                              // Le clic lance l'épisode : on l'annonce.
                              if (_hovered && !masked)
                                const Positioned(
                                  top: AppSpacing.xxs,
                                  left: AppSpacing.xxs,
                                  child: StatusCard(child: Icon(AppIcons.play)),
                                ),
                              if (episode.userData.played)
                                const Positioned(
                                  top: AppSpacing.xxs,
                                  right: AppSpacing.xxs,
                                  child:
                                      StatusCard(child: Icon(AppIcons.watched)),
                                )
                              else
                                Positioned(
                                  top: AppSpacing.xxs,
                                  right: AppSpacing.xxs,
                                  child: SeenElsewhereBadge(item: episode),
                                ),
                              MediaProgressBar(
                                  progress: episode.userData.played
                                      ? 100
                                      : episode.userData.progress),
                            ]),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      masked
                          ? '${context.localized.episode(1)} ${episode.episodeRange}'
                          : '${episode.episodeRange}. ${episode.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyMedium?.copyWith(
                          color: AppColors.textPrimary,
                          fontStyle: masked ? FontStyle.italic : null),
                    ),
                    Text(
                      widget.current && episode.userData.progress > 0
                          ? 'Reprendre'
                          : episode.overview.runTime.humanize ?? '',
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
