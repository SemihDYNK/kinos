import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/models/items/series_model.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_item_resolver.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/status_card.dart';

import 'stats_screen.dart' show viewingEventsProvider;
import 'viewing_log.dart';
import 'viewing_recorder.dart' show viewingLogStoreProvider;

/// Les titres du serveur ouvert déjà vus sur un autre serveur du profil, par
/// leur identifiant d'ici. Le serveur, lui, n'en sait rien : on ne modifie
/// jamais son état « vu ».
@immutable
class SeenElsewhere {
  const SeenElsewhere(
      {this.films = const {},
      this.series = const {},
      this.episodes = const {}});

  /// Ce que [events] dit des titres de [library], celle du serveur
  /// [serverKey]. Une séance Letterboxd seule ne compte pas : elle n'a pas
  /// de serveur.
  factory SeenElsewhere.of(List<ViewingEvent> events,
      List<ItemBaseModel> library, String serverKey) {
    final films = <int, DateTime>{};
    final episodes = <int, Set<String>>{};
    for (final e in events) {
      if (!e.completed || e.servers.isEmpty || e.servers.contains(serverKey)) {
        continue;
      }
      if (e.isMovie) {
        final last = films[e.tmdbId];
        if (e.tmdbId case final id? when last == null || e.at.isAfter(last)) {
          films[id] = e.at;
        }
      } else if (e.seriesTmdbId case final id?) {
        (episodes[id] ??= {}).add('${e.season}|${e.episode}');
      }
    }
    if (films.isEmpty && episodes.isEmpty) return const SeenElsewhere();
    final seenFilms = <String, DateTime>{};
    final seenSeries = <String>{};
    final seenEpisodes = <String>{};
    for (final item in library) {
      final tmdb = int.tryParse(item.overview.tmdbId ?? '');
      if (item is MovieModel) {
        if (films[tmdb] case final at?) seenFilms[item.id] = at;
      } else if (item is SeriesModel) {
        if (episodes[tmdb] case final seen?) {
          seenSeries.add(item.id);
          seenEpisodes.addAll(seen.map((e) => '${item.id}|$e'));
        }
      }
    }
    return SeenElsewhere(
        films: seenFilms, series: seenSeries, episodes: seenEpisodes);
  }

  /// Le film, et sa dernière séance.
  final Map<String, DateTime> films;

  /// Les séries dont un épisode au moins a été vu.
  final Set<String> series;

  /// `série|saison|numéro`.
  final Set<String> episodes;

  // Une séance d'ici n'y change rien : l'accueil ne se recalcule pas.
  @override
  bool operator ==(Object other) =>
      other is SeenElsewhere &&
      mapEquals(other.films, films) &&
      setEquals(other.series, series) &&
      setEquals(other.episodes, episodes);

  @override
  int get hashCode => Object.hash(films.length, series.length, episodes.length);

  /// La vignette de [item] porte « Déjà vu » : un film ou un épisode, pas
  /// une série entière pour un seul épisode.
  bool marks(ItemBaseModel item) =>
      !item.userData.played &&
      switch (item) {
        final MovieModel film => films.containsKey(film.id),
        final EpisodeModel e => e.episode > 0 &&
            episodes.contains('${e.parentId}|${e.season}|${e.episode}'),
        _ => false,
      };

  /// [id] n'est plus une découverte.
  bool knows(String id) => films.containsKey(id) || series.contains(id);

  /// Les films de [library] vus ailleurs, comme s'ils l'avaient été ici :
  /// ils comptent dans les goûts.
  List<ItemBaseModel> asPlayed(List<ItemBaseModel> library) => [
        for (final item in library)
          if (films[item.id] case final at? when !item.userData.played)
            item.copyWith(
                userData: item.userData.copyWith(played: true, lastPlayed: at)),
      ];
}

/// Pour les vignettes ; vide avec un seul serveur.
final seenElsewhereProvider = Provider.autoDispose<SeenElsewhere>((ref) {
  if (!ref.watch(currentProfileProvider
      .select((profile) => (profile?.servers.length ?? 1) > 1))) {
    return const SeenElsewhere();
  }
  return SeenElsewhere.of(
      ref.watch(viewingEventsProvider).valueOrNull ?? const [],
      ref.watch(openLibraryProvider),
      ref.watch(activeServerKeyProvider));
});

/// Le même, lu une fois pour [library] : un calcul de recommandations ne
/// doit pas repartir à chaque relecture du journal.
Future<SeenElsewhere> readSeenElsewhere(
    Ref ref, List<ItemBaseModel> library) async {
  if ((ref.read(currentProfileProvider)?.servers.length ?? 1) < 2) {
    return const SeenElsewhere();
  }
  final serverKey = ref.read(activeServerKeyProvider);
  final events = await ref.read(viewingLogStoreProvider)?.all();
  return SeenElsewhere.of(events ?? const [], library, serverKey);
}

/// « Déjà vu », sur la vignette d'un titre vu sur un autre serveur.
class SeenElsewhereBadge extends ConsumerWidget {
  const SeenElsewhereBadge({required this.item, super.key});
  final ItemBaseModel item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(seenElsewhereProvider.select((seen) => seen.marks(item)))) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: StatusCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: Text('Déjà vu',
              maxLines: 1,
              style: AppTypography.meta.copyWith(color: AppColors.textPrimary)),
        ),
      ),
    );
  }
}
