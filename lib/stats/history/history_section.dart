import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:kinos/letterboxd/friends/letterboxd_friends_providers.dart'
    show letterboxdReviewTextProvider;
import 'package:kinos/letterboxd/friends/letterboxd_reviews.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/ratings/kinos_rating_button.dart' show StarRow;
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/frosted_surface.dart';

import '../viewing_log.dart';
import '../viewing_stats.dart' show StatsPeriod;
import 'history_model.dart';
import 'history_providers.dart';
import 'history_share.dart';
import 'history_ticket.dart';

/// Ce qu'un ticket montre d'une séance une fois tout connu : le lieu (et
/// la séance spéciale) affiné par la date de sortie, l'image, la teinte.
class SeanceVisual {
  const SeanceVisual(
      {required this.seance, required this.tint, this.image, this.item});
  final Seance seance;
  final Color tint;
  final ImageProvider? image;
  final ItemBaseModel? item;
}

/// Lit, pour [seance], la fiche Jellyfin ([items], sinon demandée), la
/// fiche TMDB d'un film vu hors de la maison (sortie en salle, affiche),
/// puis la teinte de l'image.
SeanceVisual watchSeanceVisual(WidgetRef ref, Seance seance,
    {required Map<String, ItemBaseModel> items,
    required Map<String, SeanceVenue> chosen}) {
  final event = seance.event;
  final id = event.jellyfinId;
  final item = id == null
      ? null
      : items[id] ?? ref.watch(seanceItemProvider(id)).valueOrNull;
  final home = seance.venue == SeanceVenue.home;
  final film = event.isMovie && event.tmdbId != null && (!home || item == null)
      ? ref.watch(seanceFilmProvider(event.tmdbId!)).valueOrNull
      : null;
  final venue =
      venueOf(event, chosen: chosen[event.key], release: film?.release);
  final special = venue == SeanceVenue.cinema
      ? specialOf(event, release: film?.release, year: event.year)
      : null;
  final resolved = seance.copyWith(
      venue: venue,
      special: special?.$1,
      specialDetail: special?.$2,
      clearSpecial: special == null);
  final image = (item?.getPosters?.primary ?? item?.images?.primary)
          ?.imageProvider ??
      (film?.poster == null
          ? null
          : ImageData(path: film!.poster!, key: film.poster!).imageProvider);
  final tint = image == null
      ? AppColors.heroFallback
      : ref
              .watch(seanceTintProvider((
                id: 'seance:${id ?? event.tmdbId ?? event.identity}',
                image: image
              )))
              .valueOrNull ??
          AppColors.heroFallback;
  return SeanceVisual(seance: resolved, tint: tint, image: image, item: item);
}

/// Les filtres de l'historique.
enum HistoryFilter {
  all('Tout'),
  movies('Films'),
  episodes('Épisodes'),
  away('Ailleurs'),
  rewatch('Revus'),
  reviewed('Avec critique');

  const HistoryFilter(this.label);
  final String label;

  bool accepts(Seance s) => switch (this) {
        all => true,
        movies => s.event.isMovie,
        episodes => !s.event.isMovie,
        away => s.venue != SeanceVenue.home,
        rewatch => s.rewatch,
        reviewed => s.review != null,
      };
}

/// « N° 2026-0112 » : le rang de chaque séance dans son année.
Map<String, String> seanceSerials(List<Seance> seances) {
  final byYear = <int, int>{};
  final serials = <String, String>{};
  for (final s in seances.reversed) {
    final year = s.event.at.year;
    final n = byYear[year] = (byYear[year] ?? 0) + 1;
    serials[s.id] = 'N° $year-${n.toString().padLeft(4, '0')}';
  }
  return serials;
}

/// Toutes les séances du journal, avec leur note et leur critique.
List<Seance> watchSeances(WidgetRef ref, List<ViewingEvent> events) {
  final chosen = ref.watch(seanceVenuesProvider).valueOrNull ?? const {};
  final reviews =
      ref.watch(myLetterboxdReviewsProvider).valueOrNull ?? const {};
  final ratings = ref.watch(kinosRatingsProvider);
  return buildSeances(events,
      chosen: chosen,
      ratingOf: (e) => e.isMovie ? ratings[e.identity]?.value : null,
      reviews: reviews);
}

/// L'historique : chaque séance de la période en ticket, la plus récente
/// d'abord, dans une bande qui défile. Au focus, le jour du ticket
/// s'allume dans « Jour par jour » ([focusedDay]).
class HistorySection extends ConsumerStatefulWidget {
  const HistorySection({
    required this.events,
    required this.period,
    required this.items,
    required this.focusedDay,
    super.key,
  });

  final List<ViewingEvent> events;
  final StatsPeriod period;
  final Map<String, ItemBaseModel> items;
  final ValueNotifier<DateTime?> focusedDay;

  @override
  ConsumerState<HistorySection> createState() => _HistorySectionState();
}

class _HistorySectionState extends ConsumerState<HistorySection> {
  HistoryFilter _filter = HistoryFilter.all;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(HistorySection old) {
    super.didUpdateWidget(old);
    if (old.period != widget.period && _scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final all = watchSeances(ref, widget.events);
    final serials = seanceSerials(all);
    final chosen = ref.watch(seanceVenuesProvider).valueOrNull ?? const {};
    final inPeriod =
        all.where((s) => widget.period.contains(s.event.at)).toList();
    final shown = inPeriod.where(_filter.accepts).toList();
    final meta = AppTypography.meta.copyWith(color: AppColors.textSecondary);

    // Le nom du mois avant la première séance de chaque mois.
    final entries = <Object>[];
    String? month;
    for (final s in shown) {
      final label = s.event.precision == DatePrecision.year
          ? '${s.event.at.year}'
          : DateFormat(widget.period.year == null ? 'MMMM y' : 'MMMM', 'fr')
              .format(s.event.at);
      if (label != month) entries.add(label.toUpperCase());
      month = label;
      entries.add(s);
    }
    final ringInset = FocusRing.boxInset(context);
    final bandHeight =
        AppHistoryLayout.ticketHeight + ringInset + AppSpacing.xl;

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(
          spacing: AppSpacing.lg,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: 'Historique', style: text.headlineMedium),
              TextSpan(
                  text: '  chaque séance, la plus récente d\'abord · '
                      '${inPeriod.length}',
                  style:
                      text.bodySmall?.copyWith(color: AppColors.textSecondary)),
            ])),
            Wrap(
                spacing: AppSpacing.xxs,
                runSpacing: AppSpacing.xxs,
                children: [
                  for (final f in HistoryFilter.values)
                    _FilterChip(f.label,
                        selected: _filter == f,
                        onTap: () => setState(() => _filter = f)),
                ]),
            Text(
                '← → parcourir · Entrée ouvrir · P partager · L critique · '
                'clic droit : menu',
                style: meta),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
            child: Text(
                inPeriod.isEmpty
                    ? 'Aucune séance sur cette période.'
                    : 'Aucune séance pour ce filtre.',
                style: meta),
          )
        else
          SizedBox(
            height: bandHeight,
            child: FocusTraversalGroup(
              child: ListView.builder(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                padding: const EdgeInsets.only(right: AppSpacing.xxl),
                itemCount: entries.length,
                itemBuilder: (context, i) {
                  final entry = entries[i];
                  if (entry is String) {
                    return Padding(
                      padding: EdgeInsets.only(
                          left: i == 0 ? 0 : AppHistoryLayout.gap,
                          right: AppSpacing.xs,
                          bottom: AppSpacing.xl),
                      child: SizedBox(
                        width: AppHistoryLayout.monthColumn,
                        child: RotatedBox(
                          quarterTurns: 3,
                          child: Center(
                            child: Text(entry,
                                style: AppTypography.meta.copyWith(
                                    letterSpacing: 3,
                                    color: AppColors.textPrimary)),
                          ),
                        ),
                      ),
                    );
                  }
                  final seance = entry as Seance;
                  return Padding(
                    padding: const EdgeInsets.only(
                        right: AppHistoryLayout.gap - AppSpacing.xs,
                        bottom: AppSpacing.xl),
                    child: _SeanceTile(
                      seance: seance,
                      serial: serials[seance.id],
                      items: widget.items,
                      chosen: chosen,
                      focusedDay: widget.focusedDay,
                      onShare: () => showSeanceShare(context,
                          seances: shown,
                          index: shown.indexOf(seance),
                          items: widget.items,
                          serials: serials),
                    ),
                  );
                },
              ),
            ),
          ),
      ]),
    );
  }
}

class _SeanceTile extends ConsumerWidget {
  const _SeanceTile({
    required this.seance,
    required this.serial,
    required this.items,
    required this.chosen,
    required this.focusedDay,
    required this.onShare,
  });

  final Seance seance;
  final String? serial;
  final Map<String, ItemBaseModel> items;
  final Map<String, SeanceVenue> chosen;
  final ValueNotifier<DateTime?> focusedDay;
  final VoidCallback onShare;

  static const _menuKeys = [
    SingleActivator(LogicalKeyboardKey.contextMenu),
    SingleActivator(LogicalKeyboardKey.f10, shift: true),
  ];

  Future<void> _setVenue(WidgetRef ref, SeanceVenue? venue) async {
    await ref.read(seanceVenueStoreProvider)?.set(seance.id, venue);
    ref.invalidate(seanceVenuesProvider);
  }

  Future<void> _menu(BuildContext context, WidgetRef ref, SeanceVisual visual,
      Offset at) async {
    final s = visual.seance;
    final item = visual.item;
    final review = s.review;
    final manual = chosen.containsKey(s.id);
    PopupMenuItem<VoidCallback> line(String label, VoidCallback action,
            {String? key, bool checked = false}) =>
        PopupMenuItem<VoidCallback>(
          value: action,
          child: Row(children: [
            SizedBox(
                width: AppSpacing.lg,
                child: checked
                    ? const Icon(Icons.check_rounded, size: AppSpacing.md)
                    : null),
            Expanded(child: Text(label)),
            if (key != null)
              Text(key,
                  style: AppTypography.meta
                      .copyWith(color: AppColors.textSecondary)),
          ]),
        );
    final chosenAction = await showGlassMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      constraints: const BoxConstraints(
          minWidth: AppMenu.minWidth, maxWidth: AppMenu.maxWidth),
      items: [
        line('Partager le ticket', onShare, key: 'P'),
        if (item != null)
          line('Ouvrir la fiche', () => item.navigateTo(context, ref: ref),
              key: 'Entrée'),
        if (review != null)
          line('Lire la critique', () => showSeanceReview(context, s),
              key: 'L'),
        const PopupMenuDivider(height: 3),
        for (final venue in SeanceVenue.values)
          line(
              switch (venue) {
                SeanceVenue.home => 'Vu à la maison',
                SeanceVenue.cinema => 'Vu au cinéma',
                SeanceVenue.elsewhere => 'Vu ailleurs',
              },
              () => _setVenue(ref, venue),
              checked: s.venue == venue),
        if (manual) line('Lieu deviné par Kinos', () => _setVenue(ref, null)),
      ],
    );
    chosenAction?.call();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visual = watchSeanceVisual(ref, seance, items: items, chosen: chosen);
    final s = visual.seance;
    final review = s.review;
    final wide = review != null;
    final size = Size(
        wide ? AppHistoryLayout.wideWidth : AppHistoryLayout.ticketWidth,
        AppHistoryLayout.ticketHeight);
    final item = visual.item;
    void open() => item?.navigateTo(context, ref: ref);
    void atTicket() {
      final box = context.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      _menu(context, ref, visual,
          box.localToGlobal(box.size.center(Offset.zero)));
    }

    final day = DateTime(s.event.at.year, s.event.at.month, s.event.at.day);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyP): onShare,
        if (review != null)
          const SingleActivator(LogicalKeyboardKey.keyL): () =>
              showSeanceReview(context, s),
        for (final key in _menuKeys) key: atTicket,
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (focused) {
            focusedDay.value = s.event.knowsDay ? day : null;
            Scrollable.ensureVisible(context,
                alignment: .3,
                duration: AppMotion.enabled(context)
                    ? AppDurations.rowScroll
                    : Duration.zero,
                curve: AppMotion.easeOut);
          } else if (focusedDay.value == day) {
            focusedDay.value = null;
          }
        },
        child: GestureDetector(
          onSecondaryTapDown: (d) =>
              _menu(context, ref, visual, d.globalPosition),
          child: Semantics(
            label: '${seanceTitle(s.event)}, '
                '${DateFormat('d MMMM y', 'fr').format(s.event.at)}',
            child: FocusRing(
              borderRadius: BorderRadius.circular(AppHistoryLayout.radius + 2),
              onActivate: item == null ? onShare : open,
              child: Stack(clipBehavior: Clip.none, children: [
                SeanceTicket(
                  seance: s,
                  tint: visual.tint,
                  image: visual.image,
                  layout: wide ? TicketLayout.wide : TicketLayout.compact,
                  size: size,
                  serial: serial,
                  review: review?.excerpt,
                  more: review != null &&
                      (review.truncated ||
                          review.excerpt.length > AppHistoryLayout.longReview),
                ),
                if (review != null)
                  // « Lire la suite » : la zone de la critique.
                  Positioned(
                    left: AppHistoryLayout.widePosterWidth,
                    right: 0,
                    top: 0,
                    bottom: size.height - AppHistoryLayout.cut,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () => showSeanceReview(context, s),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Une puce de filtre.
class _FilterChip extends StatelessWidget {
  const _FilterChip(this.label, {required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: FocusRing(
          borderRadius: AppRadii.controlBorder,
          onActivate: onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: selected ? AppColors.textPrimary : Colors.transparent,
              border: Border.all(
                  color: selected
                      ? AppColors.textPrimary
                      : AppColors.borderStrong),
              borderRadius: AppRadii.controlBorder,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
              child: Text(label,
                  style: AppTypography.meta.copyWith(
                      color: selected
                          ? AppColors.background
                          : AppColors.textPrimary)),
            ),
          ),
        ),
      );
}

/// La critique entière, dans une fenêtre de verre.
Future<void> showSeanceReview(BuildContext context, Seance seance) {
  final review = seance.review;
  if (review == null) return Future.value();
  return showDialog<void>(
    context: context,
    builder: (context) => GlassDialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
            maxWidth: AppHistoryLayout.sharePanelWidth * 1.6),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: _ReviewBody(seance: seance, review: review),
        ),
      ),
    ),
  );
}

class _ReviewBody extends ConsumerWidget {
  const _ReviewBody({required this.seance, required this.review});
  final Seance seance;
  final LetterboxdReview review;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = ref.watch(letterboxdReviewTextProvider(review));
    final theme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(seanceTitle(seance.event), style: theme.headlineSmall),
        const SizedBox(height: AppSpacing.xxs),
        Row(children: [
          if (seance.rating case final rating?) ...[
            StarRow(value: rating),
            const SizedBox(width: AppSpacing.sm),
          ],
          Text(
              'Letterboxd · ${DateFormat('d MMMM y', 'fr').format(seance.event.at)}',
              style:
                  AppTypography.meta.copyWith(color: AppColors.textSecondary)),
        ]),
        const SizedBox(height: AppSpacing.lg),
        Flexible(
          child: SingleChildScrollView(
            child: Text(text.valueOrNull ?? review.excerpt,
                style: AppTypography.body.copyWith(height: 1.6)),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
              autofocus: true,
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fermer (Échap)')),
        ),
      ],
    );
  }
}
