import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

import 'package:kinos/models/item_base_model.dart';
import 'package:kinos/models/items/episode_model.dart';
import 'package:kinos/models/items/movie_model.dart';
import 'package:kinos/profiles/servers/kinos_profile.dart';
import 'package:kinos/profiles/servers/profile_providers.dart';
import 'package:kinos/profiles/servers/server_session.dart';
import 'package:kinos/providers/api_provider.dart';
import 'package:kinos/providers/user_provider.dart';

import 'kinos_ratings.dart';

final _log = Logger('EndRating');

/// Vrai pour un film ou un épisode : ce que la fin de lecture propose de noter.
bool ratableAtEnd(ItemBaseModel? item) =>
    item is MovieModel || item is EpisodeModel;

/// L'identité de la note d'un titre en lecture. Un épisode a la sienne, celle
/// de sa séance dans le journal : son TMDB n'est pas celui de la série.
String playedRatingIdentity(ItemBaseModel item, String serverKey) =>
    item is EpisodeModel
        ? localIdentity(serverKey, item.id)
        : itemRatingIdentity(item, serverKey);

final endRatingsProvider = Provider<EndRatings>(EndRatings.new);

/// Les titres notés pendant leur générique : ils comptent comme vus, même
/// arrêtés avant la fin.
///
/// La note est gardée tout de suite. Le « vu », lui, attend le rapport d'arrêt
/// de la lecture, qui écrirait sinon par-dessus une position de reprise.
class EndRatings {
  EndRatings(this.ref);
  final Ref ref;

  final _seen = <(ServerSession?, String)>{};

  (ServerSession?, String) _key(String itemId) =>
      (ref.read(serverSessionProvider), itemId);

  /// Note [item], sur 10.
  Future<void> rate(ItemBaseModel item, int value) {
    _seen.add(_key(item.id));
    return ref.read(kinosRatingsProvider.notifier).set(
        playedRatingIdentity(item, ref.read(activeServerKeyProvider)), value);
  }

  /// Vrai si ce titre vient d'être noté : sa séance est entière.
  bool countsAsSeen(String? itemId) =>
      itemId != null && _seen.contains(_key(itemId));

  /// L'arrêt de [itemId] est rapporté : le titre noté est marqué vu, sauf si
  /// le serveur l'a déjà fait (un second marquage compterait deux lectures
  /// sur Plex).
  Future<void> reported(String? itemId) async {
    if (itemId == null || !_seen.remove(_key(itemId))) return;
    try {
      await onThisServer(ref, (check) async {
        final item = (await ref
                .read(jellyApiProvider)
                .usersUserIdItemsItemIdGet(itemId: itemId))
            .body;
        check();
        final data = item?.userData;
        if (data != null && data.played && data.playbackPositionTicks == 0) {
          return;
        }
        await ref.read(userProvider.notifier).markAsPlayed(true, itemId);
      });
    } catch (error) {
      _log.warning('Titre noté mais pas marqué vu ($itemId) : $error');
    }
  }
}
