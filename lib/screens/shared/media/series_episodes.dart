import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/season_model.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/providers/settings/client_settings_provider.dart';
import 'package:kinos/ratings/end_rating.dart' show playedRatingIdentity;
import 'package:kinos/ratings/kinos_rating_button.dart' show formatStars;
import 'package:kinos/ratings/kinos_ratings.dart' show kinosRatingsProvider;
import 'package:kinos/screens/shared/media/episode_row.dart';
import 'package:kinos/stats/stats_screen.dart' show viewingEventsProvider;
import 'package:kinos/stats/viewing_backfill.dart' show sameWork, shownWork;
import 'package:kinos/stats/viewing_log.dart' show ViewingEvent;
import 'package:kinos/theme/app_icons.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/util/text_metrics.dart';
import 'package:kinos/widgets/shared/appear_in.dart' show SmoothSize;
import 'package:kinos/widgets/shared/glass_button.dart';
import 'package:kinos/widgets/shared/glass_tabs.dart';
import 'package:kinos/widgets/shared/poster_halo.dart';

/// « 25 min », « 3 h 20 ».
String episodeTime(Duration time) {
  final minutes = (time.inSeconds / 60).round();
  if (minutes < 60) return '$minutes min';
  final rest = minutes % 60;
  return rest == 0
      ? '${minutes ~/ 60} h'
      : '${minutes ~/ 60} h ${'$rest'.padLeft(2, '0')}';
}

/// Où l'on en est d'une saison : « 4 vus sur 9, reste 3 h 20 »,
/// « 22 épisodes, 7 h 40 », « 7 épisodes, tous vus ».
String seasonProgress(List<EpisodeModel> episodes) {
  final total = episodes.length;
  final count = '$total épisode${total > 1 ? 's' : ''}';
  final seen = episodes.where((e) => e.userData.played).length;
  if (seen == total) return '$count, ${total > 1 ? 'tous vus' : 'vu'}';
  var left = Duration.zero;
  for (final e in episodes) {
    if (e.userData.played || e.status != EpisodeStatus.available) continue;
    left += (e.overview.runTime ?? Duration.zero) *
        (1 - (e.userData.progress / 100).clamp(0.0, 1.0));
  }
  final time = left > Duration.zero ? episodeTime(left) : null;
  final begun = seen > 0 ||
      episodes.any((e) => !e.userData.played && e.userData.progress > 0);
  return begun
      ? [
          '$seen vu${seen > 1 ? 's' : ''} sur $total',
          if (time != null) 'reste $time'
        ].join(', ')
      : [count, if (time != null) time].join(', ');
}

/// Les saisons d'une série : les onglets et l'avancée, une rangée d'épisodes
/// ouverte là où l'on en est (ou toute la saison dépliée), et un seul résumé
/// dessous, celui de l'épisode survolé ou focalisé.
class SeriesEpisodes extends ConsumerStatefulWidget {
  const SeriesEpisodes(
      {required this.seasons,
      required this.selected,
      required this.labelOf,
      required this.padding,
      required this.onSelected,
      required this.onMark,
      super.key});
  final List<SeasonModel> seasons;
  final SeasonModel selected;
  final String Function(SeasonModel season) labelOf;
  final EdgeInsets padding;
  final ValueChanged<SeasonModel> onSelected;

  /// Toute la saison au journal ; le menu s'ouvre au point donné.
  final void Function(SeasonModel season, Offset? at) onMark;

  @override
  ConsumerState<SeriesEpisodes> createState() => _SeriesEpisodesState();
}

class _SeriesEpisodesState extends ConsumerState<SeriesEpisodes> {
  /// Sens du dernier changement de saison : la rangée arrive de ce côté.
  int _direction = 1;
  bool _open = false;

  /// L'épisode que raconte le résumé ; null : celui où l'on en est.
  final _shown = ValueNotifier<String?>(null);

  /// Les épisodes masqués (anti-spoil) que l'on a dévoilés.
  final _revealed = <String>{};

  final _tabs = <String, FocusNode>{};
  final _mark = FocusNode(debugLabel: 'season-mark');
  final _rows = <String, GlobalKey<EpisodeRowState>>{};
  final _section = FocusNode(
      debugLabel: 'series-episodes',
      canRequestFocus: false,
      skipTraversal: true);
  final _line = FocusNode(
      debugLabel: 'season-line', canRequestFocus: false, skipTraversal: true);
  final _body = FocusNode(
      debugLabel: 'season-episodes',
      canRequestFocus: false,
      skipTraversal: true);

  List<EpisodeModel> get _episodes => widget.selected.episodes;
  String get _view => '${widget.selected.id}${_open ? ':all' : ''}';

  FocusNode _tab(String id) =>
      _tabs[id] ??= FocusNode(debugLabel: 'season-tab');
  FocusNode get _entry =>
      widget.seasons.length > 1 ? _tab(widget.selected.id) : _mark;

  /// L'onglet ouvert, dans la vue quand il y a trop de saisons pour la ligne.
  void _showTab() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final tab = _tabs[widget.selected.id]?.context;
        if (!mounted || tab == null) return;
        final line = Scrollable.maybeOf(tab, axis: Axis.horizontal);
        final box = tab.findRenderObject();
        if (line == null || box == null) return;
        line.position.ensureVisible(box, alignment: .5);
      });

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_fromOutside);
    _showTab();
  }

  @override
  void didUpdateWidget(SeriesEpisodes old) {
    super.didUpdateWidget(old);
    if (old.selected.id != widget.selected.id) _showTab();
    if (old.selected.id != widget.selected.id ||
        old.selected.episodes[resumeEpisodeIndex(old.selected.episodes)].id !=
            _episodes[resumeEpisodeIndex(_episodes)].id) {
      _shown.value = null;
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_fromOutside);
    _shown.dispose();
    for (final node in _tabs.values) {
      node.dispose();
    }
    _mark.dispose();
    _section.dispose();
    _line.dispose();
    _body.dispose();
    super.dispose();
  }

  void _focusEpisode() => _rows[_view]?.currentState?.focusEpisode(
      _shown.value ?? _episodes[resumeEpisodeIndex(_episodes)].id);

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown && _line.hasFocus) {
      _focusEpisode();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp &&
        _body.hasFocus &&
        (_rows[_view]?.currentState?.onFirstLine ?? true)) {
      _entry.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// On entre par le haut sur la saison ouverte, par le bas sur le dernier
  /// épisode montré, où que soit l'élément d'où l'on vient. Laissé à lui-même,
  /// Flutter saute les rangées qui défilent de côté.
  KeyEventResult _fromOutside(KeyEvent event) {
    final down = event.logicalKey == LogicalKeyboardKey.arrowDown;
    if (event is KeyUpEvent ||
        !down && event.logicalKey != LogicalKeyboardKey.arrowUp) {
      return KeyEventResult.ignored;
    }
    final focus = FocusManager.instance.primaryFocus;
    final scope = _section.nearestScope;
    if (!mounted ||
        scope == null ||
        focus == null ||
        focus is FocusScopeNode ||
        focus.context == null ||
        focus.nearestScope != scope ||
        _section.hasFocus) {
      return KeyEventResult.ignored;
    }
    final here = focus.rect, section = _section.rect;
    // La navigation latérale garde ses flèches.
    if (here.right <= section.left ||
        (down
            ? here.center.dy > section.top
            : here.center.dy < section.bottom)) {
      return KeyEventResult.ignored;
    }
    // Un autre élément est plus proche : c'est à lui.
    final closer = scope.traversalDescendants.any((node) {
      if (node == focus || node.context == null) return false;
      final rect = node.rect, y = rect.center.dy;
      return rect.right > section.left &&
          (down
              ? y > here.bottom && y < section.top
              : y < here.top && y > section.bottom);
    });
    if (closer) return KeyEventResult.ignored;
    down ? _entry.requestFocus() : _focusEpisode();
    return KeyEventResult.handled;
  }

  void _select(SeasonModel season) {
    if (season.id == widget.selected.id) return;
    _direction =
        widget.seasons.indexOf(season) > widget.seasons.indexOf(widget.selected)
            ? 1
            : -1;
    widget.onSelected(season);
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final episodes = _episodes;
    final text = Theme.of(context).textTheme;
    final motion = AppMotion.enabled(context);
    final allSeen = episodes.every((e) => e.userData.played);
    final spoilers =
        ref.watch(clientSettingsProvider.select((s) => s.blurUpcomingEpisodes));
    final resume = resumeEpisodeIndex(episodes);
    // Anti-spoil : pas vu, et pas celui qu'on va reprendre.
    bool hides(EpisodeModel e) =>
        spoilers &&
        !e.userData.played &&
        e.userData.progress <= 0 &&
        e.id != episodes[resume].id;
    final view = _view;
    // Posée sur le bas de l'image : blanc à 75 %, pas un gris de fond plat.
    final progressStyle = text.bodyMedium?.copyWith(
        color: AppColors.textPrimary
            .withValues(alpha: AppHeroLayout.secondaryOpacity));
    final progress = Text(seasonProgress(episodes),
        maxLines: 1, overflow: TextOverflow.ellipsis, style: progressStyle);
    final tabs =
        GlassTabs(activeIndex: widget.seasons.indexOf(selected), children: [
      for (final season in widget.seasons)
        // Clic droit : toute la saison au journal.
        GestureDetector(
          onSecondaryTapDown: (details) =>
              widget.onMark(season, details.globalPosition),
          child: GlassTab(
            compact: true,
            focusNode: _tab(season.id),
            label: widget.labelOf(season),
            active: season.id == selected.id,
            onTap: () => _select(season),
          ),
        ),
    ]);

    return Padding(
      padding: widget.padding.copyWith(top: 0, bottom: 0),
      child: Focus(
        focusNode: _section,
        onKeyEvent: _onKey,
        child: HaloLayer(
          child: FocusTraversalGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Focus(
                  focusNode: _line,
                  // Les onglets prennent toute la place que l'avancée leur
                  // laisse ; au-delà, ils défilent.
                  child: LayoutBuilder(builder: (context, constraints) {
                    final said = TextPainter(
                        text: TextSpan(
                            text: seasonProgress(episodes),
                            style: progressStyle),
                        textDirection: Directionality.of(context),
                        textScaler: MediaQuery.textScalerOf(context))
                      ..layout();
                    final room = constraints.maxWidth -
                        said.width -
                        AppDetailLayout.seasonLineControls;
                    said.dispose();
                    return Row(children: [
                      if (widget.seasons.length > 1)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                              maxWidth: math.max(
                                  room,
                                  constraints.maxWidth *
                                      AppDetailLayout.seasonTabsMinShare)),
                          child: _FadedEnds(
                            child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal, child: tabs),
                          ),
                        )
                      else
                        Text(widget.labelOf(selected),
                            style: AppTypography.sectionTitleSmall),
                      const SizedBox(width: AppSpacing.xs),
                      _MarkSeason(
                          focusNode: _mark,
                          seen: allSeen,
                          onTap: (at) => widget.onMark(selected, at)),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(child: progress),
                      if (episodes.length > AppDetailLayout.seriesRowFull)
                        GlassTab(
                            compact: true,
                            label: _open ? 'Replier' : 'Tout voir',
                            active: false,
                            onTap: () => setState(() => _open = !_open)),
                    ]);
                  }),
                ),
                const SizedBox(height: AppSpacing.xs),
                Focus(
                  focusNode: _body,
                  child: SmoothSize(
                    clipBehavior: Clip.none,
                    child: AnimatedSwitcher(
                      duration: motion ? AppDurations.pillSlide : Duration.zero,
                      // L'ancienne rangée sort d'abord (le premier tiers), la
                      // nouvelle n'entre qu'ensuite : jamais deux rangées, ni
                      // leurs titres, superposées.
                      switchInCurve: const Interval(
                          AppDetailLayout.seasonSwapGap, 1,
                          curve: Curves.easeOutCubic),
                      switchOutCurve: const Interval(
                          1 - AppDetailLayout.seasonSwapGap, 1,
                          curve: Curves.easeInCubic),
                      layoutBuilder: (current, previous) => Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.topLeft,
                          children: [
                            // La rangée qui sort ne tient plus la hauteur.
                            for (final child in previous)
                              Positioned(
                                  left: 0, right: 0, top: 0, child: child),
                            if (current != null) current,
                          ]),
                      transitionBuilder: (child, animation) {
                        final incoming = child.key == ValueKey(view);
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                              position: Tween(
                                      begin: Offset(
                                          AppDetailLayout.episodeRowSlide *
                                              _direction *
                                              (incoming ? 1 : -1),
                                          0),
                                      end: Offset.zero)
                                  .animate(animation),
                              child: child),
                        );
                      },
                      child: KeyedSubtree(
                        key: ValueKey(view),
                        child: EpisodeRow(
                          key: _rows[view] ??= GlobalKey<EpisodeRowState>(),
                          episodes: episodes,
                          open: _open,
                          hides: hides,
                          revealed: _revealed,
                          onReveal: (id) => setState(() {
                            if (!_revealed.remove(id)) _revealed.add(id);
                          }),
                          onShown: (id) => _shown.value = id,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                ValueListenableBuilder(
                  valueListenable: _shown,
                  builder: (context, id, _) {
                    final episode =
                        episodes.firstWhereOrNull((e) => e.id == id) ??
                            episodes[resume];
                    return EpisodeSummary(
                        episode: episode,
                        hidden:
                            hides(episode) && !_revealed.contains(episode.id));
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Trop de saisons pour la ligne : les onglets s'effacent du côté où il en
/// reste, au lieu d'être coupés net.
class _FadedEnds extends StatefulWidget {
  const _FadedEnds({required this.child});
  final Widget child;

  @override
  State<_FadedEnds> createState() => _FadedEndsState();
}

class _FadedEndsState extends State<_FadedEnds> {
  bool _before = false;
  bool _after = false;

  bool _read(ScrollMetrics metrics) {
    final before = metrics.extentBefore > 1, after = metrics.extentAfter > 1;
    if (before != _before || after != _after) {
      setState(() {
        _before = before;
        _after = after;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) => _read(n.metrics),
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) => _read(n.metrics),
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) {
              final fade =
                  (AppDetailLayout.seasonTabsFade / rect.width).clamp(0.0, .5);
              Color end(bool more) =>
                  Colors.white.withValues(alpha: more ? 0 : 1);
              return LinearGradient(
                stops: [0, fade, 1 - fade, 1],
                colors: [end(_before), Colors.white, Colors.white, end(_after)],
              ).createShader(rect);
            },
            child: widget.child,
          ),
        ),
      );
}

/// La coche au bout des onglets : toute la saison au journal. Le même menu
/// s'ouvre au clic droit sur l'onglet de la saison.
class _MarkSeason extends StatelessWidget {
  const _MarkSeason(
      {required this.focusNode, required this.seen, required this.onTap});
  final FocusNode focusNode;
  final bool seen;
  final ValueChanged<Offset?> onTap;

  @override
  Widget build(BuildContext context) => Builder(builder: (button) {
        void open() {
          final box = button.findRenderObject() as RenderBox?;
          onTap(box != null && box.hasSize
              ? box.localToGlobal(box.size.bottomLeft(Offset.zero))
              : null);
        }

        return FocusRing(
          focusNode: focusNode,
          borderRadius: AppMaterial.pill,
          onActivate: open,
          child: ExcludeFocus(
            child: IconButton(
              tooltip: seen
                  ? 'Saison vue · modifier la date'
                  : 'Marquer la saison vue',
              onPressed: open,
              icon: Icon(seen ? AppIcons.watchedSelected : AppIcons.watched),
            ),
          ),
        );
      });
}

/// Le résumé d'un épisode, à hauteur fixe : la page ne bouge pas quand on passe
/// d'un épisode à l'autre. L'ancien texte sort, puis le nouveau entre.
class EpisodeSummary extends ConsumerWidget {
  const EpisodeSummary(
      {required this.episode, required this.hidden, super.key});
  final EpisodeModel episode;

  /// Masqué tant qu'on ne l'a pas dévoilé (anti-spoil).
  final bool hidden;

  static const _in = Duration(milliseconds: 160);
  static const _out = Duration(milliseconds: 90);

  static String _seenOn(ViewingEvent event) => DateFormat(
          event.at.year == DateTime.now().year ? 'EEEE d MMMM' : 'd MMMM y',
          'fr')
      .format(event.at);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final line = text.bodySmall;
    final body = text.bodyMedium?.copyWith(
        color: AppColors.textPrimary,
        fontSize: AppDetailLayout.episodeSummarySize,
        height: AppDetailLayout.episodeSummaryHeight);
    ViewingEvent? seen;
    int? rating;
    if (episode.userData.played) {
      final server = ref.watch(activeServerKeyProvider);
      final work = shownWork(episode, serverKey: server);
      for (final event in ref.watch(viewingEventsProvider).valueOrNull ??
          const <ViewingEvent>[]) {
        if (!event.isMovie &&
            event.knowsDay &&
            (seen == null || event.at.isAfter(seen.at)) &&
            sameWork(event, work)) {
          seen = event;
        }
      }
      final ratings = ref.watch(kinosRatingsProvider);
      rating = (ratings[playedRatingIdentity(episode, server)] ??
              ratings[seen?.identity] ??
              ratings[seen?.localKey])
          ?.value;
    }
    final aired = episode.dateAired;
    final facts = Text.rich(
      TextSpan(children: [
        TextSpan(
            text: [
          [
            'Épisode ${episode.episodeRange}',
            if (aired != null)
              '${aired.isAfter(DateTime.now()) ? 'prévu' : 'diffusé'} le '
                  '${DateFormat('d MMMM y', 'fr').format(aired)}',
          ].join(', '),
          if (seen != null) 'vu ${_seenOn(seen)}',
        ].join(' · ')),
        if (rating != null && rating > 0)
          TextSpan(
              text: '   ${formatStars(rating)}',
              style: TextStyle(
                  color: GlassTint.lightOf(context) ?? AppColors.textPrimary)),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: line?.copyWith(
          color: AppColors.textPrimary
              .withValues(alpha: AppHeroLayout.secondaryOpacity)),
    );
    final summary = episode.overview.summary.trim();
    final height = measuredLineHeight(context, line) +
        AppSpacing.xxs +
        measuredLineHeight(context, body) * AppDetailLayout.episodeSummaryLines;
    return ConstrainedBox(
      constraints: BoxConstraints(
          maxWidth: AppDetailLayout.episodeSummaryWidth, minHeight: height),
      child: AnimatedSwitcher(
        duration: AppMotion.enabled(context) ? _in + _out : Duration.zero,
        reverseDuration: AppMotion.enabled(context) ? _out : Duration.zero,
        switchInCurve: Interval(
            _out.inMilliseconds / (_in + _out).inMilliseconds, 1,
            curve: Curves.easeOut),
        layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topLeft,
            children: [...previous, if (current != null) current]),
        child: Column(
          key: ValueKey((episode.id, hidden)),
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            facts,
            const SizedBox(height: AppSpacing.xxs),
            Text(
                hidden
                    ? 'Résumé masqué tant que l’épisode n’est pas vu.'
                    : summary.isEmpty
                        ? 'Pas de résumé.'
                        : summary,
                maxLines: AppDetailLayout.episodeSummaryLines,
                overflow: TextOverflow.ellipsis,
                style: body),
          ],
        ),
      ),
    );
  }
}
