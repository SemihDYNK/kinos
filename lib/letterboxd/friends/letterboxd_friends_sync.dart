import 'package:logging/logging.dart';

import 'letterboxd_friends_client.dart';
import 'letterboxd_friends_parser.dart';
import 'letterboxd_friends_store.dart';
import 'letterboxd_reviews.dart';

final _log = Logger('LetterboxdFriends');

/// Profil Letterboxd introuvable (pseudo erroné ou compte supprimé).
class LetterboxdProfileNotFound implements Exception {
  const LetterboxdProfileNotFound();
}

/// Rapatrie les notes des comptes suivis.
///
/// Premier passage complet ; ensuite, pour chaque ami, les pages de notes
/// (des plus récentes aux plus anciennes) jusqu'à la première qui
/// n'apporte rien de neuf. Un passage complet tous les [fullEvery] tient
/// compte des notes retirées.
class LetterboxdFriendsSync {
  LetterboxdFriendsSync(this.client, this.store,
      {this.fullEvery = const Duration(days: 30),
      this.maxPages = 150,
      this.reviewPagesPerPass = 10,
      this.backfillPagesPerRun = 10});
  final LetterboxdFriendsClient client;
  final LetterboxdFriendsStore store;
  final Duration fullEvery;
  final int maxPages;

  /// Pages de critiques lues par passage complet (~12 par page), puis
  /// pages anciennes reprises peu à peu ([backfill]), jusqu'à la dernière.
  final int reviewPagesPerPass;

  /// Pages anciennes lues par démarrage, tous amis confondus : le
  /// rattrapage ne doit pas provoquer un refus de Letterboxd.
  final int backfillPagesPerRun;

  /// [onFriend] est appelé après chaque ami enregistré (fait, total).
  Future<void> run(String username,
      {required bool Function() cancelled,
      void Function(int done, int total)? onFriend}) async {
    final friends = await client.following(username, cancelled: cancelled);
    if (friends == null) throw const LetterboxdProfileNotFound();
    if (cancelled()) return;
    final previous = await store.friends();
    await store.saveFriends(friends);
    final kept = {for (final f in friends) f.username};
    for (final gone in previous.where((f) => !kept.contains(f.username))) {
      await store.removeRatings(gone.username);
      await store.removeReviews(gone.username);
    }
    // Ses propres notes d'abord : affichées sur les fiches, à côté de
    // celles des amis.
    await syncFriend(LetterboxdFriend(username: username, name: username),
        cancelled: cancelled);
    onFriend?.call(0, friends.length);
    // Une passe arrêtée (refus de Letterboxd, app fermée) reprend où elle
    // en était : repartir du premier ami n'atteindrait jamais les derniers.
    final pass = await store.pass();
    final startedAt = pass?.startedAt ?? DateTime.now();
    final done = {...?pass?.done};
    for (final (i, friend) in friends.indexed) {
      if (cancelled()) return;
      if (!done.contains(friend.username)) {
        await syncFriend(friend, cancelled: cancelled);
        if (cancelled()) return;
        done.add(friend.username);
        await store.savePass(startedAt, done);
      }
      onFriend?.call(i + 1, friends.length);
    }
    if (cancelled()) return;
    await store.clearPass();
    final known = await store.account();
    await store.saveAccount(LetterboxdFriendsAccount(
        username: username,
        syncedAt: DateTime.now(),
        friendCount: friends.length,
        avatarUrl: known?.username == username ? known?.avatarUrl : null));
  }

  /// Un lot de critiques anciennes, pour [username] puis ses amis, au plus
  /// [backfillPagesPerRun] pages. Vrai si le cache a changé.
  Future<bool> backfill(String username,
      {required bool Function() cancelled}) async {
    var budget = backfillPagesPerRun;
    final friends = await store.friends();
    for (final name in [username, for (final f in friends) f.username]) {
      if (cancelled() || budget <= 0) break;
      try {
        budget -=
            await backfillReviews(name, cancelled: cancelled, maxPages: budget);
      } on LetterboxdPaused {
        rethrow;
      } catch (error) {
        budget--;
        _log.warning('Anciennes critiques de $name illisibles : $error');
      }
    }
    return budget < backfillPagesPerRun;
  }

  /// Lit la suite de l'historique des critiques de [username], au plus
  /// [reviewPagesPerPass] pages (et [maxPages]). Rend le nombre de pages
  /// lues.
  Future<int> backfillReviews(String username,
      {required bool Function() cancelled, int? maxPages}) async {
    final cached = await store.reviews(username);
    var next = cached?.nextPage;
    if (cached == null || cached.fullAt == null || next == null) return 0;
    if (next == FriendReviews.unknownPage) next = reviewPagesPerPass + 1;
    final reviews = {...cached.reviews};
    final limit = maxPages != null && maxPages < reviewPagesPerPass
        ? maxPages
        : reviewPagesPerPass;
    var read = 0;
    while (read < limit && next != null) {
      if (cancelled()) break;
      final result = await client.reviews(username, next);
      // Délié ou synchronisation lancée entre-temps : on n'écrase rien.
      if (cancelled()) break;
      read++;
      for (final review in result.items) {
        reviews.putIfAbsent(review.slug, () => review);
      }
      next = result.hasNext ? next + 1 : null;
      // Gardé page après page : une pause de Letterboxd ne perd rien.
      await store.saveReviews(username,
          FriendReviews(reviews, fullAt: cached.fullAt, nextPage: next));
    }
    return read;
  }

  Future<void> syncFriend(LetterboxdFriend friend,
      {required bool Function() cancelled}) async {
    await _syncRatings(friend, cancelled: cancelled);
    if (cancelled()) return;
    // Les critiques sont un plus : leur échec n'arrête pas les notes des
    // autres amis, il est consigné et retenté à la prochaine passe.
    try {
      await syncReviews(friend, cancelled: cancelled);
    } on LetterboxdPaused {
      // Letterboxd demande une pause : on arrête tout, pas seulement lui.
      rethrow;
    } catch (error) {
      _log.warning('Critiques de ${friend.username} illisibles : $error');
    }
  }

  /// Critiques écrites : même principe que les notes — complet la première
  /// fois (et tous les [fullEvery]), puis jusqu'à la première page sans
  /// nouveauté.
  Future<void> syncReviews(LetterboxdFriend friend,
      {required bool Function() cancelled}) async {
    final cached = await store.reviews(friend.username);
    final fullAt = cached?.fullAt;
    final full = cached == null ||
        fullAt == null ||
        DateTime.now().difference(fullAt) > fullEvery;
    final known = {
      for (final r in cached?.reviews.values ?? const <LetterboxdReview>[]) r.id
    };
    final fetched = <String, LetterboxdReview>{};
    var complete = false;
    var capped = false;
    final pages = full ? reviewPagesPerPass : maxPages;
    for (var page = 1; page <= pages; page++) {
      if (cancelled()) return;
      final result = await client.reviews(friend.username, page);
      for (final review in result.items) {
        // La plus récente d'abord : une critique plus ancienne du même
        // film ne la remplace pas.
        fetched.putIfAbsent(review.slug, () => review);
      }
      final nothingNew =
          !full && result.items.every((r) => known.contains(r.id));
      // Un passage complet s'arrête au plafond : les critiques plus
      // anciennes sont laissées, le passage compte comme terminé.
      if (!result.hasNext || nothingNew || (full && page == pages)) {
        complete = true;
        capped = full && result.hasNext;
        break;
      }
    }
    if (full && complete && !capped) {
      await store.saveReviews(
          friend.username, FriendReviews(fetched, fullAt: DateTime.now()));
      return;
    }
    // Où en était la reprise de l'historique ; à défaut, après le plafond.
    final resume = fullAt != null
        ? cached?.nextPage
        : capped
            ? pages + 1
            : null;
    // Au plafond, les critiques plus anciennes déjà connues sont gardées ;
    // les récentes disparues (retirées) ne le sont pas.
    final dates = fetched.values.map((r) => r.date).nonNulls;
    final oldest =
        dates.isEmpty ? null : dates.reduce((a, b) => a.isBefore(b) ? a : b);
    await store.saveReviews(
        friend.username,
        FriendReviews({
          for (final e in (cached?.reviews ?? const {}).entries)
            if (!capped ||
                oldest == null ||
                (e.value.date?.isBefore(oldest) ?? true))
              e.key: e.value,
          ...fetched,
        },
            fullAt: full && complete ? DateTime.now() : fullAt,
            nextPage: resume));
  }

  Future<void> _syncRatings(LetterboxdFriend friend,
      {required bool Function() cancelled}) async {
    final cached = await store.ratings(friend.username);
    final fullAt = cached?.fullAt;
    final full = cached == null ||
        fullAt == null ||
        DateTime.now().difference(fullAt) > fullEvery;
    final fetched = <String, int>{};
    var complete = false;
    for (var page = 1; page <= maxPages; page++) {
      if (cancelled()) return;
      final result = await client.ratings(friend.username, page);
      fetched.addAll(result.items);
      final nothingNew = !full &&
          result.items.entries.every((e) => cached.ratings[e.key] == e.value);
      if (!result.hasNext || nothingNew) {
        complete = true;
        break;
      }
    }
    // Un passage complet interrompu ne doit pas effacer les notes connues.
    if (full && complete) {
      await store.saveRatings(
          friend.username, FriendRatings(fetched, fullAt: DateTime.now()));
    } else {
      await store.saveRatings(
          friend.username,
          FriendRatings({...?cached?.ratings, ...fetched},
              fullAt: complete && full ? DateTime.now() : fullAt));
    }
  }
}
