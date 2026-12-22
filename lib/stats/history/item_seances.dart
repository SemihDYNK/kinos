import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/ratings/kinos_rating_button.dart' show formatStars;
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/appear_in.dart';

import '../stats_screen.dart' show viewingEventsProvider;
import '../viewing_backfill.dart' show sameWork, shownWork;
import 'history_model.dart' show Seance, SeanceVenue;
import 'history_providers.dart';
import 'history_section.dart';
import 'history_share.dart';

/// « Vos séances » sur la fiche d'un film ou d'un épisode déjà vu : ses
/// tickets, la plus récente devant. Revu : une pile qui s'étale au survol
/// ou au focus. Rien si le titre n'a jamais été vu.
class ItemSeancesSection extends ConsumerWidget {
  const ItemSeancesSection({required this.item, this.tmdbId, super.key});

  final ItemBaseModel item;

  /// Le film TMDB : relie les séances venues de Letterboxd seul.
  final int? tmdbId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(viewingEventsProvider).valueOrNull;
    if (events == null || events.isEmpty) return const SizedBox.shrink();
    final items = {item.id: item};
    // Toutes les séances : le numéro de chaque ticket est celui du journal.
    final all = watchSeances(ref, events, items: items);
    final shown = shownWork(item,
        tmdbId: tmdbId, serverKey: ref.watch(activeServerKeyProvider));
    final seances = [
      for (final s in all)
        if (sameWork(s.event, shown))
          s,
    ];
    if (seances.isEmpty) return const SizedBox.shrink();
    final serials = seanceSerials(all);
    final chosen = ref.watch(seanceVenuesProvider).valueOrNull ?? const {};
    final text = Theme.of(context).textTheme;
    return AppearIn(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Vos séances', style: text.headlineMedium),
          const SizedBox(height: AppSpacing.sm),
          SeancePile(
            count: seances.length,
            aside: _SeancesText(
                seances: seances, items: items, chosen: chosen),
            builder: (i) => SeanceTile(
              key: ValueKey(seances[i].id),
              seance: seances[i],
              serial: serials[seances[i].id],
              items: items,
              chosen: chosen,
              showFiche: false,
              revealOnFocus: false,
              onOpen: () => showSeanceShare(context,
                  seances: seances, index: i, items: items, serials: serials),
            ),
          ),
        ],
      ),
    );
  }
}

/// « Vu deux fois ».
String seenTimes(int n) => 'Vu ${switch (n) {
      1 => 'une',
      2 => 'deux',
      3 => 'trois',
      4 => 'quatre',
      5 => 'cinq',
      6 => 'six',
      7 => 'sept',
      8 => 'huit',
      9 => 'neuf',
      _ => '$n',
    }} fois';

/// Ce que disent les tickets d'une pile fermée : la date, le lieu, la note et
/// la critique de chaque séance, la plus récente d'abord.
class _SeancesText extends ConsumerWidget {
  const _SeancesText(
      {required this.seances, required this.items, required this.chosen});
  final List<Seance> seances;
  final Map<String, ItemBaseModel> items;
  final Map<String, SeanceVenue> chosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final secondary = text.bodyMedium
        ?.copyWith(color: AppColors.textPrimary.withValues(alpha: .75));
    final shown = [
      for (final s in seances.take(AppHistoryLayout.asideSeances))
        watchResolvedSeance(ref, s, items: items, chosen: chosen)
    ];
    final rating = shown.first.rating;
    final others = seances.length - shown.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (seances.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(
                [
                  seenTimes(seances.length),
                  if (rating != null && rating > 0) formatStars(rating),
                ].join('  '),
                style: text.titleLarge),
          ),
        for (final s in shown) ...[
          Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: s.event.knowsDay
                      ? DateFormat('d MMMM y', 'fr').format(s.event.at)
                      : 'Date inconnue',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              TextSpan(
                  text: switch (s.venue) {
                SeanceVenue.home => ', à la maison',
                SeanceVenue.cinema => s.format == null
                    ? ', au cinéma'
                    : ', au cinéma (${s.format!.label})',
                SeanceVenue.elsewhere => ', ailleurs',
              }),
              if ((seances.length == 1 ? s.rating : null) ?? s.review?.rating
                  case final stars? when stars > 0)
                TextSpan(text: '   ${formatStars(stars)}'),
            ]),
            style: text.bodyLarge?.copyWith(color: AppColors.textPrimary),
          ),
          if (s.review?.excerpt.trim() case final review?
              when review.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxs),
              child: Text('« ${review.replaceAll(RegExp(r'\s+'), ' ')} »',
                  maxLines: seances.length == 1 ? 6 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: secondary),
            ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (others > 0)
          Text(others == 1 ? 'et une autre' : 'et $others autres',
              style: secondary),
      ],
    );
  }
}

/// « Fins de saison » sur la page d'une série : le ticket du dernier épisode
/// de chaque saison vue, et celui de la fin de la série si elle est terminée
/// (avec la note de la série entière). Rien si aucun n'a été vu.
class SeriesEndsSection extends ConsumerWidget {
  const SeriesEndsSection(
      {required this.series, required this.padding, super.key});

  final ItemBaseModel series;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(viewingEventsProvider).valueOrNull;
    final ends = ref.watch(seriesEndsProvider(series.id)).valueOrNull;
    if (events == null || events.isEmpty || ends == null) {
      return const SizedBox.shrink();
    }
    final all = watchSeances(ref, events);
    final name = series.name.trim().toLowerCase();
    // Les séances des derniers épisodes, rangées par saison.
    final bySeason = <int, List<Seance>>{};
    for (final s in all) {
      if (s.event.isMovie ||
          s.event.seriesTitle?.trim().toLowerCase() != name ||
          ends.endOf(s.event.season, s.event.episode) == null) {
        continue;
      }
      bySeason.putIfAbsent(s.event.season!, () => []).add(s);
    }
    if (bySeason.isEmpty) return const SizedBox.shrink();
    // La dernière saison devant, comme la dernière séance d'un film.
    final seasons = bySeason.keys.toList()..sort((a, b) => b.compareTo(a));
    final flat = [for (final n in seasons) ...bySeason[n]!];
    final serials = seanceSerials(all);
    final chosen = ref.watch(seanceVenuesProvider).valueOrNull ?? const {};
    final text = Theme.of(context).textTheme;
    return AppearIn(
      child: Padding(
        padding: padding.copyWith(top: AppSpacing.xl, bottom: 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Fins de saison', style: text.headlineMedium),
            const SizedBox(height: AppSpacing.sm),
            SeancePile(
              count: flat.length,
              aside: _SeasonEndsText(
                  ends: ends,
                  seasons: [for (final n in seasons) bySeason[n]!.first],
                  chosen: chosen),
              builder: (i) => SeanceTile(
                key: ValueKey(flat[i].id),
                seance: flat[i],
                serial: serials[flat[i].id],
                items: const {},
                chosen: chosen,
                revealOnFocus: false,
                onOpen: () => showSeanceShare(context,
                    seances: flat,
                    index: i,
                    items: const {},
                    serials: serials),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ce que disent les tickets d'une pile de fins de saison : chaque saison finie,
/// sa date et sa note, la dernière d'abord.
class _SeasonEndsText extends ConsumerWidget {
  const _SeasonEndsText(
      {required this.ends, required this.seasons, required this.chosen});
  final SeriesEnds ends;

  /// La dernière séance de chaque saison finie.
  final List<Seance> seasons;
  final Map<String, SeanceVenue> chosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final shown = [
      for (final s in seasons.take(AppHistoryLayout.asideSeasons))
        watchResolvedSeance(ref, s, items: const {}, chosen: chosen)
    ];
    final others = seasons.length - shown.length;
    // Une série cochée d'un coup n'a aucune date : on ne le répète pas.
    final dated = shown.any((s) => s.event.knowsDay);
    final last = ends.endOf(seasons.first.event.season, seasons.first.event.episode);
    final over = last != null && ends.isFinale(last);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (over || seasons.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(
                [
                  over ? 'Série terminée' : '${seasons.length} saisons finies',
                  // La note du ticket de fin est celle de la série entière.
                  if (over && (shown.first.rating ?? 0) > 0)
                    formatStars(shown.first.rating!),
                ].join('  '),
                style: text.titleLarge),
          ),
        for (final s in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: 'Saison ${s.event.season}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                TextSpan(
                    text: s.event.knowsDay
                        ? ', ${DateFormat('d MMMM y', 'fr').format(s.event.at)}'
                        : dated ? ', date inconnue' : ''),
                if (s.rating case final stars?
                    when stars > 0 && !(over && s == shown.first))
                  TextSpan(text: '   ${formatStars(stars)}'),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.bodyLarge?.copyWith(color: AppColors.textPrimary),
            ),
          ),
        if (others > 0)
          Text(others == 1 ? 'et une autre' : 'et $others autres',
              style: text.bodyMedium?.copyWith(
                  color: AppColors.textPrimary.withValues(alpha: .75))),
      ],
    );
  }
}

/// Les tickets en pile : au repos, les plus anciens dépassent derrière le
/// plus récent, un peu de biais ; au survol ou au focus, ils s'étalent
/// côte à côte. Un seul mouvement, d'un bout à l'autre : la zone survolée
/// couvre toujours toute la pile, intervalles compris, et ne se referme
/// donc pas entre deux tickets.
class SeancePile extends StatefulWidget {
  const SeancePile(
      {required this.count, required this.builder, this.aside, super.key});
  final int count;

  /// À droite de la pile fermée. À l'ouverture, il s'efface d'abord, puis les
  /// tickets s'étalent à sa place ; sans lui, « ×3 ».
  final Widget? aside;
  final Widget Function(int index) builder;

  @override
  State<SeancePile> createState() => _SeancePileState();
}

class _SeancePileState extends State<SeancePile>
    with SingleTickerProviderStateMixin {
  late final _spread = AnimationController(
      vsync: this,
      duration: AppDurations.pageSwap,
      reverseDuration: AppDurations.pageSwap);
  late final _curve = CurvedAnimation(
      parent: _spread,
      curve: AppMotion.enterCurve,
      reverseCurve: AppMotion.enterCurve.flipped);
  late final _late = CurvedAnimation(
      parent: _spread,
      curve: const Interval(AppHistoryLayout.pileStart, 1,
          curve: AppMotion.enterCurve),
      reverseCurve: Interval(AppHistoryLayout.pileStart, 1,
          curve: AppMotion.enterCurve.flipped));
  bool _hovered = false;
  bool _focused = false;

  void _hover(bool hovered) {
    if (_hovered == hovered) return;
    _hovered = hovered;
    _update();
  }

  void _update() {
    final open = _hovered || _focused;
    if (!AppMotion.enabled(context)) {
      _spread.value = open ? 1 : 0;
    } else if (open) {
      _spread.forward();
    } else {
      _spread.reverse();
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _late.dispose();
    _spread.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final aside = widget.aside;
    return LayoutBuilder(builder: (context, constraints) {
      final closed = _closedWidth(widget.count) + AppSpacing.lg;
      final room = math.min(
          constraints.maxWidth - closed, AppHistoryLayout.asideWidth);
      return aside == null || room < AppHistoryLayout.asideMinWidth
          ? _pile(context, null, 0,
              constraints.maxWidth - AppSpacing.lg - AppHistoryLayout.pileCount * 2)
          : _pile(context, aside, room, constraints.maxWidth);
    });
  }

  /// Fermée, la pile ne montre que ses trois premiers tickets : au-delà, elle
  /// s'étendrait sur « ×7 » ou sur ses informations.
  static int _layer(int i) => math.min(i, AppHistoryLayout.asideSeances - 1);

  /// La largeur de cette pile fermée, coin penché du dernier compris.
  static double _closedWidth(int count) {
    const scale = AppHistoryLayout.ficheScale;
    final last = _layer(count - 1);
    return AppHistoryLayout.ticketWidth * scale +
        AppHistoryLayout.pilePeek * last +
        AppHistoryLayout.ticketHeight *
            scale *
            math.sin(AppHistoryLayout.pileTilt * last);
  }

  Widget _pile(BuildContext context, Widget? aside, double room,
      double maxWidth) {
    const scale = AppHistoryLayout.ficheScale;
    const width = AppHistoryLayout.ticketWidth * scale;
    const height = AppHistoryLayout.ticketHeight * scale;
    final n = widget.count;
    // Le petit ticket de la bande, réduit : ses mesures restent les siennes.
    final tickets = [
      for (var i = 0; i < n; i++)
        SizedBox(
          width: width,
          height: height,
          child: FittedBox(
            child: SizedBox(
                width: AppHistoryLayout.ticketWidth,
                height: AppHistoryLayout.ticketHeight,
                child: widget.builder(i)),
          ),
        ),
    ];
    if (n == 1) {
      if (aside == null) return tickets.first;
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          tickets.first,
          const SizedBox(width: AppSpacing.lg),
          SizedBox(width: room, child: aside),
        ],
      );
    }

    const lift = AppHistoryLayout.pileLift;
    final closed = _closedWidth(n);
    // Trop de tickets pour la fenêtre : étalés, ils se recouvrent un peu.
    final spread = math.min(
        width + AppHistoryLayout.pileGap, (maxWidth - width) / (n - 1));
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        _focused = focused;
        _update();
      },
      child: MouseRegion(
        // Opaque : les intervalles entre les tickets étalés comptent.
        opaque: true,
        hitTestBehavior: HitTestBehavior.opaque,
        // Lire les informations n'ouvre pas la pile : il faut atteindre ses
        // tickets.
        onEnter: (e) => _hover(aside == null || e.localPosition.dx < closed),
        onHover: (e) {
          if (e.localPosition.dx < closed) _hover(true);
        },
        onExit: (_) => _hover(false),
        child: AnimatedBuilder(
          animation: _spread,
          builder: (context, _) {
            final t = aside == null ? _curve.value : _late.value;
            double left(int i) => lerpDouble(
                AppHistoryLayout.pilePeek * _layer(i), spread * i, t)!;
            final count = Opacity(
              opacity: (1 - t * 2).clamp(0.0, 1.0),
              child: Text('×$n',
                  style: AppTypography.cardTitle.copyWith(
                      color: AppColors.textPrimary,
                      fontSize: AppHistoryLayout.pileCount)),
            );
            final pile = math.max(closed, width + left(n - 1));
            return SizedBox(
              width: aside == null
                  ? pile + AppSpacing.lg + AppHistoryLayout.pileCount * 2
                  : math.max(pile, closed + AppSpacing.lg + room),
              height: height + lift * _layer(n - 1),
              child: Stack(clipBehavior: Clip.none, children: [
                // Les plus anciens d'abord : le plus récent est devant.
                for (var i = n - 1; i >= 0; i--)
                  Positioned(
                    left: left(i),
                    top: lift * _layer(n - 1) - lift * _layer(i) * (1 - t),
                    child: Transform.rotate(
                      angle: AppHistoryLayout.pileTilt * _layer(i) * (1 - t),
                      alignment: Alignment.bottomCenter,
                      child: tickets[i],
                    ),
                  ),
                if (aside == null)
                  Positioned(
                    left: pile + AppSpacing.md,
                    top: height / 2,
                    child: IgnorePointer(child: count),
                  )
                else
                  Positioned(
                    left: closed + AppSpacing.lg,
                    top: lift * _layer(n - 1),
                    width: room,
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: (1 - _spread.value / AppHistoryLayout.asideOut)
                            .clamp(0.0, 1.0),
                        child: aside,
                      ),
                    ),
                  ),
              ]),
            );
          },
        ),
      ),
    );
  }
}
