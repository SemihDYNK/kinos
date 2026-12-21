import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/appear_in.dart';

import '../stats_screen.dart' show viewingEventsProvider;
import '../viewing_backfill.dart' show sameWork, shownWork;
import 'history_model.dart' show Seance;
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
    final seasons = bySeason.keys.toList()..sort();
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
            Text('Fins de saison',
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.lg,
              runSpacing: AppSpacing.lg,
              children: [
                for (final n in seasons)
                  SeancePile(
                    count: bySeason[n]!.length,
                    builder: (i) => SeanceTile(
                      key: ValueKey(bySeason[n]![i].id),
                      seance: bySeason[n]![i],
                      serial: serials[bySeason[n]![i].id],
                      items: const {},
                      chosen: chosen,
                      revealOnFocus: false,
                      onOpen: () => showSeanceShare(context,
                          seances: flat,
                          index: flat.indexOf(bySeason[n]![i]),
                          items: const {},
                          serials: serials),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Les tickets en pile : au repos, les plus anciens dépassent derrière le
/// plus récent, un peu de biais ; au survol ou au focus, ils s'étalent
/// côte à côte. Un seul mouvement, d'un bout à l'autre : la zone survolée
/// couvre toujours toute la pile, intervalles compris, et ne se referme
/// donc pas entre deux tickets.
class SeancePile extends StatefulWidget {
  const SeancePile({required this.count, required this.builder, super.key});
  final int count;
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
  bool _hovered = false;
  bool _focused = false;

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
    _spread.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
    if (n == 1) return tickets.first;

    const lift = AppHistoryLayout.pileLift;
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
        onEnter: (_) {
          _hovered = true;
          _update();
        },
        onExit: (_) {
          _hovered = false;
          _update();
        },
        child: AnimatedBuilder(
          animation: _curve,
          builder: (context, _) {
            final t = _curve.value;
            final step = lerpDouble(AppHistoryLayout.pilePeek,
                width + AppHistoryLayout.pileGap, t)!;
            final count = Opacity(
              opacity: (1 - t * 2).clamp(0.0, 1.0),
              child: Text('×$n',
                  style: AppTypography.cardTitle.copyWith(
                      color: AppColors.textPrimary,
                      fontSize: AppHistoryLayout.pileCount)),
            );
            final pile = width + step * (n - 1);
            return SizedBox(
              width: pile + AppSpacing.lg + AppHistoryLayout.pileCount * 2,
              height: height + lift * (n - 1),
              child: Stack(clipBehavior: Clip.none, children: [
                // Les plus anciens d'abord : le plus récent est devant.
                for (var i = n - 1; i >= 0; i--)
                  Positioned(
                    left: step * i,
                    top: lift * (n - 1) - lift * i * (1 - t),
                    child: Transform.rotate(
                      angle: AppHistoryLayout.pileTilt * i * (1 - t),
                      alignment: Alignment.bottomCenter,
                      child: tickets[i],
                    ),
                  ),
                Positioned(
                  left: pile + AppSpacing.md,
                  top: height / 2,
                  child: IgnorePointer(child: count),
                ),
              ]),
            );
          },
        ),
      ),
    );
  }
}
