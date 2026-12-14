import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reprises et « à suivre » : deux requêtes légères.
const homeListsEvery = Duration(minutes: 2);

/// Profil, derniers ajouts et bibliothèque : bien plus lourd.
const homeFullEvery = Duration(minutes: 10);

/// Ce que l'actualisation automatique doit relire.
enum HomeRefresh { none, lists, full }

/// Quand l'accueil d'un profil a été relu pour la dernière fois. Vit plus
/// longtemps que la page : la reconstruire ne relance pas les requêtes.
class HomeFreshness {
  String? userId;
  DateTime? lists;
  DateTime? full;

  void noteLists(String? user, DateTime now) {
    if (userId != user) full = null;
    userId = user;
    lists = now;
  }

  /// [complete] à faux (serveur injoignable) : réessayé au rythme des
  /// reprises plutôt que dix minutes plus tard.
  void noteFull(String? user, DateTime now, {bool complete = true}) {
    noteLists(user, now);
    full = complete ? now : now.subtract(homeFullEvery - homeListsEvery);
  }

  /// [idle] : personne ne regarde l'accueil (lecture en cours, fenêtre
  /// réduite, page cachée). Le retard est rattrapé au retour.
  HomeRefresh due(String? user, DateTime now, {required bool idle}) {
    if (idle || user == null) return HomeRefresh.none;
    bool late(DateTime? at, Duration every) =>
        userId != user || at == null || now.difference(at) >= every;
    if (late(full, homeFullEvery)) return HomeRefresh.full;
    if (late(lists, homeListsEvery)) return HomeRefresh.lists;
    return HomeRefresh.none;
  }
}

final homeFreshnessProvider = Provider((ref) => HomeFreshness());
