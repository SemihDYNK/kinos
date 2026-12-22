import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/images_models.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/items/series_model.dart';
import 'package:kinos/profiles/servers/server_item_resolver.dart';
import 'package:kinos/ratings/kinos_rating_button.dart' show formatStars;
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/screens/dashboard/recommendation_tile.dart';
import 'package:kinos/screens/dashboard/thread_model.dart';
import 'package:kinos/screens/shared/kinos_notification_overlay.dart';
import 'package:kinos/screens/shared/media_navigation.dart';
import 'package:kinos/stats/history/history_providers.dart';
import 'package:kinos/stats/stats_screen.dart' show viewingEventsProvider;
import 'package:kinos/stats/viewing_log.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/upcoming/upcoming_models.dart';
import 'package:kinos/upcoming/upcoming_providers.dart';
import 'package:kinos/upcoming/upcoming_screen.dart';
import 'package:kinos/util/kinos_image.dart';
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

/// « Votre fil » : une rangée qui s'ouvre sur aujourd'hui, les séances du
/// journal à gauche, les sorties suivies à droite. Rien sans l'un ni l'autre.
class ThreadSection extends ConsumerWidget {
  const ThreadSection({required this.contentPadding, super.key});
  final EdgeInsets contentPadding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const empty = SliverToBoxAdapter(child: SizedBox.shrink());
    final events = ref.watch(viewingEventsProvider).valueOrNull;
    final upcoming = ref.watch(_threadUpcomingProvider);
    // Les deux côtés ensemble : la rangée se place sur aujourd'hui une fois.
    if (events == null || upcoming.isLoading && !upcoming.hasValue) {
      return empty;
    }
    final now = DateTime.now();
    final locale = Localizations.localeOf(context).toLanguageTag();
    final past = threadPast(events, ref.watch(kinosRatingsProvider));
    final next = threadNext(upcoming.valueOrNull ?? const [], now);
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
          marker: _Today(now: now, locale: locale),
          itemBuilder: (index, focusNode) => index < past.length
              ? _SeanceCard(
                  key: ValueKey(past[index].event.key),
                  seance: past[index],
                  date: threadDay(past[index].event.at, now, locale),
                  focusNode: focusNode)
              : _ReleaseCard(
                  key: ValueKey(next[index - past.length].identity),
                  entry: next[index - past.length],
                  date: threadDay(next[index - past.length].date!, now, locale),
                  locale: locale,
                  focusNode: focusNode),
        ),
      ),
    );
  }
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
      child: Column(children: [
        // Un trait qui s'éteint à ses deux bouts, à la hauteur des affiches.
        Expanded(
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
      ]),
    );
  }
}

/// Le titre vu : le film, ou la série d'un épisode, s'il est sur le serveur
/// ouvert.
ItemBaseModel? _localTitle(ViewingEvent event, ServerItemResolver resolver,
    List<ItemBaseModel> library) {
  if (event.isMovie) {
    final id = resolver.knownId(event);
    return library
        .where((item) =>
            item is MovieModel &&
            (item.id == id ||
                event.tmdbId != null &&
                    item.overview.tmdbId == '${event.tmdbId}'))
        .firstOrNull;
  }
  final name = event.seriesTitle?.trim().toLowerCase();
  final series = library.whereType<SeriesModel>();
  return series
          .where((s) =>
              event.seriesTmdbId != null &&
              s.overview.tmdbId == '${event.seriesTmdbId}')
          .firstOrNull ??
      series
          .where((s) => name != null && s.name.trim().toLowerCase() == name)
          .firstOrNull;
}

class _SeanceCard extends ConsumerWidget {
  const _SeanceCard(
      {required this.seance,
      required this.date,
      required this.focusNode,
      super.key});
  final ThreadSeance seance;
  final String date;
  final FocusNode focusNode;

  Future<void> _open(
      BuildContext context, WidgetRef ref, ItemBaseModel? title) async {
    final event = seance.event;
    var item = title;
    if (!event.isMovie && seance.count == 1) {
      // Un seul épisode : sa fiche à lui, s'il est ici.
      try {
        final id = await ref.read(serverItemResolverProvider).localId(event);
        if (id != null) item = await ref.read(seanceItemProvider(id).future);
      } catch (_) {
        // La série, à défaut.
      }
      item ??= title;
    }
    if (!context.mounted) return;
    if (item != null) {
      await openMediaDetails(context, item);
    } else if (event.isMovie && event.tmdbId != null) {
      await RecommendationTile.request(
              tmdbId: event.tmdbId!, title: event.title, year: event.year)
          .navigate(context);
    } else {
      KinosSnack.show(
          '${event.seriesTitle ?? event.title} n\'est pas sur ce serveur');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = seance.event;
    final resolver = ref.watch(serverItemResolverProvider);
    final title = _localTitle(event, resolver, ref.watch(openLibraryProvider));
    final origin = title == null ? resolver.originOf(event) : null;
    final elsewhere = origin == null
        ? null
        : ref.watch(originPosterProvider(origin)).valueOrNull;
    final film = title == null &&
            elsewhere == null &&
            event.isMovie &&
            event.tmdbId != null
        ? ref.watch(seanceFilmProvider(event.tmdbId!)).valueOrNull?.poster
        : null;
    final image = title?.getPosters?.primary ??
        elsewhere ??
        (film == null ? null : ImageData(path: film, key: film));
    final name = event.isMovie ? event.title : event.seriesTitle ?? event.title;
    final detail = [
      if (seance.count > 1)
        '${seance.count} épisodes'
      else if (!event.isMovie && event.season != null && event.episode != null)
        'S${event.season} É${event.episode}',
      if (seance.rating case final rating?) formatStars(rating),
    ].join(' · ');
    return Tooltip(
      message: name,
      child: RecommendationTileCard(
        focusNode: focusNode,
        tile: RecommendationTile(
          identity: ('fil', event.key),
          previewImage: image,
          title: date,
          subtitle: detail.isEmpty ? name : detail,
          item: title,
          navigate: (context) => _open(context, ref, title),
          buildPoster: (context) => _PunchedPoster(image: image, name: name),
        ),
      ),
    );
  }
}

/// Une affiche poinçonnée : elle a été vue.
class _PunchedPoster extends StatelessWidget {
  const _PunchedPoster({required this.image, required this.name});
  final ImageData? image;
  final String name;

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        if (image case final image?)
          KinosImage(image: image, fit: BoxFit.cover)
        else
          Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Center(
                child: Text(name,
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium)),
          ),
        PositionedDirectional(
          top: AppThreadRow.holeInset,
          end: AppThreadRow.holeInset,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.background,
              border: Border.all(
                  color: AppColors.textPrimary
                      .withValues(alpha: AppThreadRow.holeEdge)),
            ),
            child: const SizedBox.square(dimension: AppThreadRow.hole),
          ),
        ),
      ]);
}

class _ReleaseCard extends StatelessWidget {
  const _ReleaseCard(
      {required this.entry,
      required this.date,
      required this.locale,
      required this.focusNode,
      super.key});
  final UpcomingEntry entry;
  final String date;
  final String locale;
  final FocusNode focusNode;

  @override
  Widget build(BuildContext context) {
    final tile = upcomingTile(entry, locale, pill: false, label: false);
    return Tooltip(
      message: entry.title,
      child: RecommendationTileCard(
        focusNode: focusNode,
        tile: RecommendationTile(
          identity: ('fil', entry.identity),
          previewImage: tile.previewImage,
          title: date,
          subtitle: threadRelease(entry),
          buildPoster: tile.buildPoster,
          navigate: tile.navigate,
          shortcuts: tile.shortcuts,
        ),
      ),
    );
  }
}
