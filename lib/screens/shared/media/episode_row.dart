import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/stats/seen_elsewhere.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/screens/shared/media_navigation.dart';
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/screens/shared/media/series_episodes.dart'
    show episodeTime;
import 'package:kinos/util/item_base_model/item_base_model_extensions.dart';
import 'package:kinos/util/item_base_model/play_item_helpers.dart';
import 'package:kinos/util/localization_helper.dart';
import 'package:kinos/util/text_metrics.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';
import 'package:kinos/widgets/shared/glass_button.dart';
import 'package:kinos/widgets/shared/item_actions.dart';
import 'package:kinos/widgets/shared/media_progress_bar.dart';
import 'package:kinos/widgets/shared/media_thumbnail.dart';
import 'package:kinos/widgets/shared/poster_halo.dart';
import 'package:kinos/widgets/shared/poster_lift_room.dart';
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

/// Les épisodes d'une saison sur une seule rangée, qui s'ouvre sur l'épisode
/// où l'on en est, en deuxième place : le précédent reste entier à sa gauche.
/// La rangée s'arrête toujours sur un épisode entier, et ceux qui en sortent à
/// gauche s'effacent. Flèches au survol, ou ← → au clavier. Dépliée ([open]) :
/// toute la saison en grille.
class EpisodeRow extends StatefulWidget {
  const EpisodeRow(
      {required this.episodes,
      this.open = false,
      this.hides,
      this.revealed = const {},
      this.onReveal,
      this.onShown,
      super.key});
  final List<EpisodeModel> episodes;
  final bool open;

  /// Les épisodes à masquer (anti-spoil), et ceux déjà dévoilés.
  final bool Function(EpisodeModel episode)? hides;
  final Set<String> revealed;
  final ValueChanged<String>? onReveal;

  /// L'épisode survolé, ou celui qui prend le focus.
  final ValueChanged<String>? onShown;

  @override
  State<EpisodeRow> createState() => EpisodeRowState();
}

class EpisodeRowState extends State<EpisodeRow> {
  ScrollController? _scroll;
  final _nodes = <String, FocusNode>{};
  Timer? _settle;
  bool _hovered = false;

  /// Combien d'épisodes entiers tiennent, et le dernier par lequel la rangée
  /// peut commencer.
  int _visible = 1;
  int _last = 0;
  int _columns = 1;

  static const _width = AppDetailLayout.seriesEpisodeWidth;
  static const _gap = AppDetailLayout.seriesEpisodeGap;
  static const _step = _width + _gap;

  FocusNode _node(String id) => _nodes[id] ??= FocusNode(debugLabel: 'episode');

  int get _focusedIndex =>
      widget.episodes.indexWhere((e) => _nodes[e.id]?.hasFocus ?? false);

  /// Le focus est sur la première ligne : ↑ remonte aux saisons.
  bool get onFirstLine => !widget.open || _focusedIndex < _columns;

  @override
  void didUpdateWidget(EpisodeRow old) {
    super.didUpdateWidget(old);
    // Un épisode vient d'être vu : la rangée avance avec lui.
    final now = resumeEpisodeIndex(widget.episodes);
    if (!widget.open &&
        old.episodes.length == widget.episodes.length &&
        resumeEpisodeIndex(old.episodes) != now) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _goTo(now - 1));
    }
  }

  @override
  void dispose() {
    _settle?.cancel();
    _scroll?.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  /// Met l'épisode [first] au bord gauche.
  void _goTo(int first) {
    final scroll = _scroll;
    if (!mounted || scroll == null || !scroll.hasClients) return;
    final target = first.clamp(0, _last) * _step;
    if ((scroll.offset - target).abs() < .5) return;
    if (AppMotion.enabled(context)) {
      scroll.animateTo(target,
          duration: AppDurations.pillSlide, curve: AppMotion.easeOut);
    } else {
      scroll.jumpTo(target);
    }
  }

  void _page(int direction) {
    final scroll = _scroll;
    if (scroll == null || !scroll.hasClients) return;
    _goTo((scroll.offset / _step).round() +
        direction * math.max(1, _visible - 1));
  }

  /// Garde un voisin visible de part et d'autre de l'épisode focalisé.
  void _bringIn(int index) {
    final scroll = _scroll;
    if (widget.open || scroll == null || !scroll.hasClients) return;
    final first = (scroll.offset / _step).round();
    if (index <= first) {
      _goTo(index - 1);
    } else if (index >= first + _visible - 1) {
      _goTo(index - math.max(1, _visible - 2));
    }
  }

  /// Donne le focus à cet épisode, même sorti de la rangée.
  void focusEpisode(String id) {
    final index = widget.episodes.indexWhere((e) => e.id == id);
    if (index < 0) return;
    final node = _node(id);
    if (node.context == null) {
      final scroll = _scroll;
      if (scroll == null || !scroll.hasClients) return;
      scroll.jumpTo((index - 1).clamp(0, _last) * _step);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && node.context != null) node.requestFocus();
      });
      WidgetsBinding.instance.ensureVisualUpdate();
      return;
    }
    node.requestFocus();
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final delta = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight => 1,
      LogicalKeyboardKey.arrowLeft => -1,
      _ => 0,
    };
    final index = _focusedIndex, next = index + delta;
    if (delta == 0 || index < 0 || next < 0 || next >= widget.episodes.length) {
      return KeyEventResult.ignored;
    }
    final node = _node(widget.episodes[next].id);
    // Touche tenue : la rangée n'a pas encore construit le suivant.
    if (node.context != null) node.requestFocus();
    return KeyEventResult.handled;
  }

  Widget _tile(int index) {
    final episode = widget.episodes[index];
    return _RowEpisodeTile(
      episode: episode,
      focusNode: _node(episode.id),
      hidden: widget.hides?.call(episode) ?? false,
      revealed: widget.revealed.contains(episode.id),
      onReveal: () => widget.onReveal?.call(episode.id),
      onHover: () => widget.onShown?.call(episode.id),
      onFocus: () {
        widget.onShown?.call(episode.id);
        _bringIn(index);
        if (widget.open) {
          Scrollable.ensureVisible(_node(episode.id).context!,
              alignment: .5,
              duration: AppMotion.enabled(context)
                  ? AppDurations.pillSlide
                  : Duration.zero,
              curve: AppMotion.easeOut);
        }
      },
    );
  }

  /// La hauteur d'une case de cette largeur, texte et anneau de focus compris.
  double _heightFor(double width) {
    final text = Theme.of(context).textTheme;
    final ring = FocusRing.boxInset(context);
    return (width - ring) * 9 / 16 +
        AppSpacing.xs +
        measuredLineHeight(context, text.bodyMedium) +
        measuredLineHeight(context, text.bodySmall) +
        ring;
  }

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final width = constraints.maxWidth;
        return Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _onKey,
          child: widget.open ? _grid(width) : _row(width),
        );
      });

  Widget _grid(double width) {
    _columns = ((width + _gap) / (AppDetailLayout.seriesGridCell + _gap))
        .floor()
        .clamp(2, AppDetailLayout.seriesGridColumns);
    final cell = (width - _gap * (_columns - 1)) / _columns;
    return GridView.builder(
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      clipBehavior: Clip.none,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: widget.episodes.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: _columns,
          crossAxisSpacing: _gap,
          mainAxisSpacing: AppSpacing.md,
          mainAxisExtent: _heightFor(cell)),
      itemBuilder: (_, index) => _tile(index),
    );
  }

  Widget _row(double width) {
    final n = widget.episodes.length;
    final length = n * _step - _gap;
    _visible = math.max(1, ((width + _gap) / _step).floor());
    _last = math.max(0, ((length - width) / _step).ceil());
    // La fin de la rangée s'aligne aussi : elle s'arrête sur un épisode entier.
    final tail = _last == 0 ? 0.0 : _last * _step + width - length;
    final height = _heightFor(_width);
    final scroll = _scroll ??= ScrollController(
        initialScrollOffset:
            (resumeEpisodeIndex(widget.episodes) - 1).clamp(0, _last) * _step);
    Widget arrow(IconData icon, String tooltip, int direction) =>
        ListenableBuilder(
          listenable: scroll,
          builder: (context, _) {
            final first = (scroll.hasClients
                    ? scroll.offset
                    : scroll.initialScrollOffset) /
                _step;
            final shown =
                _hovered && (direction < 0 ? first > .5 : first < _last - .5);
            return IgnorePointer(
              ignoring: !shown,
              child: AnimatedOpacity(
                opacity: shown ? 1 : 0,
                duration: AppMotion.enabled(context)
                    ? AppDurations.hover
                    : Duration.zero,
                child: ExcludeFocus(
                  child: IconButton(
                    style: glassIconButtonStyle,
                    tooltip: tooltip,
                    onPressed: () => _page(direction),
                    icon: Icon(icon),
                  ),
                ),
              ),
            );
          },
        );
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: SizedBox(
        height: height,
        child: Stack(clipBehavior: Clip.none, children: [
          PosterLiftRoom(
            height: height,
            builder: (context, room) =>
                NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                _settle?.cancel();
                if (notification is ScrollEndNotification) {
                  _settle = Timer(AppDetailLayout.episodeRowSettle,
                      () => _goTo((scroll.offset / _step).round()));
                }
                return false;
              },
              child: ListView.builder(
                controller: scroll,
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                // Les voisins existent toujours : ← et → les trouvent.
                scrollCacheExtent: const ScrollCacheExtent.pixels(_step * 3),
                padding: room.copyWith(right: room.right + tail),
                itemExtent: _step,
                itemCount: n,
                itemBuilder: (context, index) => ListenableBuilder(
                  listenable: scroll,
                  child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: SizedBox(width: _width, child: _tile(index))),
                  builder: (context, child) {
                    final offset = scroll.hasClients
                        ? scroll.offset
                        : scroll.initialScrollOffset;
                    // Sorti à gauche : effacé avant d'avoir disparu, sans
                    // morceau d'image ni de halo contre la navigation.
                    final out = (offset - index * _step) / _width;
                    return IgnorePointer(
                      ignoring: out > .5,
                      child: Opacity(
                          opacity: (1 - out * 1.6).clamp(0.0, 1.0),
                          child: child),
                    );
                  },
                ),
              ),
            ),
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
      {required this.episode,
      required this.focusNode,
      required this.hidden,
      required this.revealed,
      required this.onReveal,
      required this.onHover,
      required this.onFocus});
  final EpisodeModel episode;
  final FocusNode focusNode;

  /// Masqué tant qu'on ne l'a pas dévoilé (anti-spoil).
  final bool hidden;
  final bool revealed;
  final VoidCallback onReveal;
  final VoidCallback onHover;
  final VoidCallback onFocus;

  @override
  ConsumerState<_RowEpisodeTile> createState() => _RowEpisodeTileState();
}

class _RowEpisodeTileState extends ConsumerState<_RowEpisodeTile> {
  bool _hovered = false;

  /// « reste 25 min » pour l'épisode entamé, sinon sa durée.
  static String _time(EpisodeModel episode) {
    final runTime = episode.overview.runTime;
    if (runTime == null) return '';
    final progress = episode.userData.progress;
    return episode.userData.played || progress <= 0
        ? episodeTime(runTime)
        : 'reste ${episodeTime(runTime * (1 - (progress / 100).clamp(0.0, 1.0)))}';
  }

  @override
  Widget build(BuildContext context) {
    final episode = widget.episode;
    final masked = widget.hidden && !widget.revealed;
    final text = Theme.of(context).textTheme;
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
      previewImage:
          (episode.images?.thumb ?? episode.images?.primary)?.tile,
      key: ValueKey(episode.id),
      focusNode: widget.focusNode,
      builder: (context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (focused) widget.onFocus();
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
          onEnter: (_) {
            setState(() => _hovered = true);
            widget.onHover();
          },
          onExit: (_) => setState(() => _hovered = false),
          child: FocusRing(
            posterMotion: true,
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
                    PosterHalo(
                      poster: (thumbnail.thumbnail ?? thumbnail.fallback)
                          ?.tile
                          .imageProvider,
                      child: AspectRatio(
                        aspectRatio: AppMedia.resumeAspectRatio,
                        child: ClipRRect(
                          borderRadius: AppRadii.controlBorder,
                          child: Stack(fit: StackFit.expand, children: [
                            MediaArtwork(
                                child: masked
                                    ? ImageFiltered(
                                        imageFilter: ImageFilter.blur(
                                            sigmaX: AppDetailLayout.spoilerBlur,
                                            sigmaY: AppDetailLayout.spoilerBlur,
                                            tileMode: TileMode.decal),
                                        child: thumbnail)
                                    : thumbnail),
                            if (masked) ...[
                              ColoredBox(
                                  color: AppColors.scrim.withValues(
                                      alpha: AppDetailLayout.spoilerVeil)),
                              Center(
                                child: OutlinedButton(
                                  onPressed: () => widget.onReveal(),
                                  child: const Text("Afficher l'épisode"),
                                ),
                              ),
                            ],
                            if (widget.hidden && widget.revealed)
                              Positioned(
                                top: AppSpacing.xxs,
                                right: AppSpacing.xxs,
                                child: OutlinedButton(
                                  onPressed: () => widget.onReveal(),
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
                            // Vu : la coche suffit.
                            if (!episode.userData.played)
                              MediaProgressBar(
                                  progress: episode.userData.progress),
                          ]),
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
                          fontWeight: FontWeight.w600,
                          fontStyle: masked ? FontStyle.italic : null),
                    ),
                    Text(
                      _time(episode),
                      maxLines: 1,
                      style: text.bodySmall?.copyWith(
                          color: AppColors.textPrimary.withValues(
                              alpha: AppHeroLayout.secondaryOpacity)),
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
