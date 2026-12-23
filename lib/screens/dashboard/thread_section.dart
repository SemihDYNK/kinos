import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:kinos/ratings/kinos_rating_button.dart' show formatStars;
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/screens/dashboard/recommendation_tile.dart';
import 'package:kinos/screens/dashboard/thread_model.dart';
import 'package:kinos/stats/history/history_model.dart';
import 'package:kinos/stats/history/history_providers.dart';
import 'package:kinos/stats/history/history_section.dart';
import 'package:kinos/stats/history/history_share.dart';
import 'package:kinos/stats/stats_screen.dart' show viewingEventsProvider;
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/upcoming/upcoming_models.dart';
import 'package:kinos/upcoming/upcoming_providers.dart';
import 'package:kinos/upcoming/upcoming_screen.dart';
import 'package:kinos/widgets/shared/poster_caption.dart';
import 'package:kinos/widgets/shared/poster_scroll_row.dart';

const _refreshDelay = Duration(seconds: 20);

/// La dernière frise de Prochainement, relue sur le disque.
final _threadUpcomingProvider =
    FutureProvider.autoDispose<List<UpcomingEntry>>((ref) async {
  if (!ref.watch(upcomingAvailableProvider)) return const [];
  final upcoming = ref.read(upcomingProvider.notifier);
  // Relue au plus une fois par jour, une fois l'accueil installé : le fil ne
  // dépend pas de l'ouverture de Prochainement.
  final timer = Timer(_refreshDelay, upcoming.refresh);
  ref.onDispose(timer.cancel);
  await upcoming.showCached();
  return ref.watch(upcomingProvider.select((s) => s.entries)) ?? const [];
});

/// Le passé du fil et les numéros des tickets. Gardés ici : relire tout le
/// journal à chaque reconstruction de la rangée arrêtait le défilement.
final _threadPastProvider = Provider.autoDispose<
    ({
      List<({List<Seance> seances, String detail})> past,
      Map<String, String> serials
    })?>((ref) {
  final events = ref.watch(viewingEventsProvider).valueOrNull;
  if (events == null) return null;
  // Toutes les séances : le numéro de chaque ticket est celui du journal.
  final all = seancesWith(ref.watch, events);
  final byId = {for (final s in all) s.id: s};
  return (
    past: [
      for (final p in threadPast(events, ref.watch(kinosRatingsProvider)))
        (
          seances: [
            for (final e in p.events)
              if (byId[e.key] case final s?) s
          ],
          detail: _seanceDetail(p),
        )
    ].where((p) => p.seances.isNotEmpty).toList(),
    serials: seanceSerials(all),
  );
});

/// « Votre fil » : une rangée qui s'ouvre sur aujourd'hui, les séances du
/// journal à gauche, les sorties suivies à droite. Rien sans l'un ni l'autre.
class ThreadSection extends ConsumerWidget {
  const ThreadSection({required this.contentPadding, super.key});
  final EdgeInsets contentPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const empty = SliverToBoxAdapter(child: SizedBox.shrink());
    final journal = ref.watch(_threadPastProvider);
    final upcoming = ref.watch(_threadUpcomingProvider);
    // Les deux côtés ensemble : la rangée se place sur aujourd'hui une fois.
    if (journal == null || upcoming.isLoading && !upcoming.hasValue) {
      return empty;
    }
    final now = DateTime.now();
    final locale = Localizations.localeOf(context).toLanguageTag();
    final (:past, :serials) = journal;
    final chosen = ref.watch(seanceVenuesProvider).valueOrNull ?? const {};
    final persons = {
      for (final f in ref.watch(upcomingProvider.select((s) => s.follows)))
        if (f.kind == UpcomingFollowKind.person) f.name
    };
    final next =
        threadNext(upcoming.valueOrNull ?? const [], now, persons: persons);
    if (past.isEmpty && next.isEmpty) return empty;
    return SliverPadding(
      padding: contentPadding.copyWith(top: AppSpacing.xl),
      sliver: SliverToBoxAdapter(
        child: PosterScrollRow(
          key: ValueKey(past.length),
          title: 'Votre fil',
          itemCount: past.length + next.length,
          markerIndex: past.length,
          markerWidth: AppThreadRow.markerWidth,
          leadingWidth: (height) =>
              _posterBox(context, height).height * _ticketRatio,
          marker: _Today(now: now, locale: locale),
          itemBuilder: (index, focusNode) => index < past.length
              ? _SeanceCard(
                  key: ValueKey(past[index].seances.first.id),
                  seances: past[index].seances,
                  serials: serials,
                  chosen: chosen,
                  date: threadDay(
                      past[index].seances.first.event.at, now, locale),
                  detail: past[index].detail,
                  focusNode: focusNode)
              : _ReleaseCard(
                  key: ValueKey(next[index - past.length].identity),
                  entry: next[index - past.length],
                  person: threadPerson(next[index - past.length], persons),
                  date: switch (next[index - past.length].date) {
                    final at? => threadDay(at, now, locale),
                    null => 'Date à venir',
                  },
                  locale: locale,
                  focusNode: focusNode),
        ),
      ),
    );
  }
}

/// « 3 épisodes », « S1 É7 », les étoiles ; le titre à défaut.
String _seanceDetail(ThreadSeance p) {
  final event = p.events.first;
  final detail = [
    if (p.count > 1)
      '${p.count} épisodes'
    else if (!event.isMovie && event.season != null && event.episode != null)
      'S${event.season} É${event.episode}',
    if (p.rating case final rating?) formatStars(rating),
  ].join(' · ');
  return detail.isEmpty ? event.seriesTitle ?? event.title : detail;
}

/// « Hier », « lun. 14 déc. », et l'année si ce n'est pas celle-ci.
String threadDay(DateTime at, DateTime now, String locale) {
  final days = DateTime.utc(at.year, at.month, at.day)
      .difference(DateTime.utc(now.year, now.month, now.day))
      .inDays;
  return switch (days) {
    0 => 'Aujourd\'hui',
    -1 => 'Hier',
    1 => 'Demain',
    _ => DateFormat(at.year == now.year ? 'EEE d MMM' : 'd MMM y', locale)
        .format(at),
  };
}

class _Today extends StatelessWidget {
  const _Today({required this.now, required this.locale});
  final DateTime now;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final clear = AppColors.textPrimary.withValues(alpha: 0);
    final light =
        AppColors.textPrimary.withValues(alpha: AppThreadRow.lineOpacity);
    return Padding(
      // La gouttière suit déjà la tuile de gauche.
      padding: const EdgeInsetsDirectional.only(end: AppSpacing.gridGap),
      child: LayoutBuilder(builder: (context, constraints) {
        final poster = _posterBox(context, constraints.maxHeight);
        return Column(children: [
          SizedBox(height: poster.top),
          // Un trait qui s'éteint à ses deux bouts, à la hauteur des affiches.
          SizedBox(
            height: poster.height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [clear, light, light, clear],
                      stops: const [0, .3, .7, 1])),
              child: const SizedBox(width: AppThreadRow.line),
            ),
          ),
          // Sur la même ligne que les autres dates.
          SizedBox(
            height: posterCaptionHeight(context),
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: Column(children: [
                  Text('Aujourd\'hui', maxLines: 1, style: text.titleMedium),
                  Text(DateFormat('EEE d MMM', locale).format(now),
                      maxLines: 1, style: text.bodySmall),
                ]),
              ),
            ),
          ),
        ]);
      }),
    );
  }
}

/// Une séance : son ticket, celui de l'historique, à la hauteur des affiches.
/// Plusieurs épisodes du même jour : celui du dernier, avec l'affiche de la
/// saison.
class _SeanceCard extends StatefulWidget {
  const _SeanceCard(
      {required this.seances,
      required this.serials,
      required this.chosen,
      required this.date,
      required this.detail,
      required this.focusNode,
      super.key});
  final List<Seance> seances;
  final Map<String, String> serials;
  final Map<String, SeanceVenue> chosen;
  final String date;
  final String detail;
  final FocusNode focusNode;

  @override
  State<_SeanceCard> createState() => _SeanceCardState();
}

class _SeanceCardState extends State<_SeanceCard> {
  ScrollPosition? _position;

  /// Un ticket coûte cher à dessiner : il ne l'est qu'à moins d'un écran de
  /// la vue.
  bool _near = false;

  /// Le ticket ne vole que vers son partage, jamais entre deux pages.
  bool _sharing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_near) return;
    _position?.removeListener(_check);
    _position = Scrollable.maybeOf(context)?.position?..addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (_near || !mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final screen = MediaQuery.sizeOf(context).width;
    final x = box.localToGlobal(Offset.zero).dx;
    if (x < -screen || x > 2 * screen) return;
    _position?.removeListener(_check);
    setState(() => _near = true);
  }

  @override
  void dispose() {
    _position?.removeListener(_check);
    super.dispose();
  }

  Future<void> _share() async {
    setState(() => _sharing = true);
    await showSeanceShare(context,
        seances: widget.seances,
        index: 0,
        items: const {},
        serials: widget.serials);
    // Le temps du vol de retour.
    await Future<void>.delayed(AppDurations.pageSwap);
    if (mounted) setState(() => _sharing = false);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final poster = _posterBox(context, constraints.maxHeight);
          final seance = widget.seances.first;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: poster.top),
              SizedBox(
                height: poster.height,
                width: poster.height * _ticketRatio,
                child: !_near
                    ? null
                    : HeroMode(
                        enabled: _sharing,
                        child: FittedBox(
                          child: SizedBox(
                            width: AppHistoryLayout.ticketWidth,
                            height: AppHistoryLayout.ticketHeight,
                            child: SeanceTile(
                              seance: seance,
                              serial: widget.serials[seance.id],
                              items: const {},
                              chosen: widget.chosen,
                              seasonCover: widget.seances.length > 1,
                              revealOnFocus: false,
                              halo: true,
                              focusNode: widget.focusNode,
                              onOpen: _share,
                            ),
                          ),
                        ),
                      ),
              ),
              PosterCaption(title: widget.date, subtitle: widget.detail),
            ],
          );
        },
      );
}

const _ticketRatio =
    AppHistoryLayout.ticketWidth / AppHistoryLayout.ticketHeight;

/// Où tombe l'affiche dans une tuile de la rangée haute de [height] : le
/// ticket et le repère s'y alignent.
({double top, double height}) _posterBox(BuildContext context, double height) {
  final inset = FocusRing.boxInset(context);
  final content = FocusRing.contentInset(context);
  final width = (height - posterCaptionHeight(context) - content) /
          AppMedia.posterHeightRatio +
      content;
  return (top: inset / 2, height: (width - inset) * AppMedia.posterHeightRatio);
}

class _ReleaseCard extends StatelessWidget {
  const _ReleaseCard(
      {required this.entry,
      required this.date,
      required this.locale,
      required this.focusNode,
      this.person,
      super.key});
  final UpcomingEntry entry;

  /// La personne suivie qui l'amène : son nom, plutôt que le type de sortie.
  final String? person;
  final String date;
  final String locale;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final tile = upcomingTile(entry, locale, pill: false, label: false);
    return Tooltip(
      message: [
        entry.title,
        if (person != null && entry.date != null) threadRelease(entry),
      ].join(' · '),
      child: RecommendationTileCard(
        focusNode: focusNode,
        tile: RecommendationTile(
          identity: ('fil', entry.identity),
          previewImage: tile.previewImage,
          title: date,
          subtitle: person ?? threadRelease(entry),
          buildPoster: tile.buildPoster,
          navigate: tile.navigate,
          shortcuts: tile.shortcuts,
        ),
      ),
    );
  }
}
