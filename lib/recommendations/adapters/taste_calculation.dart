import 'package:kinos/letterboxd/letterboxd_matching.dart';
import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/ratings/kinos_ratings.dart';
import 'package:kinos/recommendations/adapters/jellyfin_watch_event_adapter.dart';
import 'package:kinos/recommendations/engine/taste_profile_builder.dart';
import 'package:kinos/recommendations/models/library_trait_stats.dart';
import 'package:kinos/recommendations/models/taste_profile.dart';
import 'package:kinos/recommendations/models/watch_event.dart';
import 'package:kinos/stats/seen_elsewhere.dart';

/// Les goûts du profil : le même calcul pour « Pour vous » et pour les
/// rangées par thème, qui sans cela ne tenaient pas compte des mêmes
/// visionnages ni des notes.
///
/// [ratings], données dans Kinos ou reprises de Letterboxd, fixent le poids
/// d'un visionnage. Un titre de [seenElsewhere], vu sur un autre serveur du
/// profil, compte comme vu.
({List<WatchEvent> events, TasteProfile profile}) calculateTaste({
  required List<ItemBaseModel> played,
  required List<ItemBaseModel> resumable,
  required List<ItemBaseModel> unwatched,
  required SeenElsewhere seenElsewhere,
  required List<LetterboxdRecord> letterboxd,
  required Map<String, KinosRating> ratings,
  required LibraryTraitStats libraryStats,
  required String serverKey,
  required DateTime now,
}) {
  final library = [...played, ...resumable, ...unwatched];
  final identities = {
    for (final item in library)
      item.id: ratingIdentity(
          movie: item.type == KinosItemType.movie,
          tmdbId: item.overview.tmdbId,
          jellyfinId: item.id,
          serverKey: serverKey)
  };
  final events = applyKinosRatings(
      mergeLetterboxdEvents([
        ...buildJellyfinWatchEvents(played, now: now),
        ...buildJellyfinWatchEvents(resumable, now: now),
        ...buildJellyfinWatchEvents(seenElsewhere.asPlayed(unwatched),
            now: now),
      ], letterboxd, letterboxdLibraryWorks(library, serverKey: serverKey)),
      ratings,
      (id) => identities[id]);
  // Réglages par défaut de TasteProfileBuilder (saturation sqrt, genres
  // sous-pondérés) — cf. `defaultTraitKindWeights`/`AccumulationSaturation`.
  return (
    events: events,
    profile: const TasteProfileBuilder()
        .build(events, now: now, libraryStats: libraryStats),
  );
}
