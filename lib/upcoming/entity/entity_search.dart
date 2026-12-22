import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kinos/letterboxd/letterboxd_import_controller.dart'
    show letterboxdDiscoveryClient;
import 'package:kinos/providers/user_provider.dart';

import '../upcoming_models.dart';
import '../upcoming_strings.dart';

/// Une personne ou un studio trouvé par la recherche.
class EntityResult {
  const EntityResult(
      {required this.kind,
      required this.id,
      required this.name,
      this.image,
      this.detail = ''});
  final UpcomingFollowKind kind;
  final int id;
  final String name;

  /// Photo ou logo (chemin TMDB).
  final String? image;

  /// « Interprétation · Dune, Wonka », « Studio · US ».
  final String detail;
}

/// Seuls les plus connus : la recherche rapide reste une courte liste.
const _people = 4;
const _companies = 2;

/// TMDB ne classe pas les homonymes (deux « A24 »). Celui qui a un logo passe
/// devant, puis le plus ancien de TMDB : le studio connu y est entré d'abord.
/// Les autres suivent, après les noms différents.
List<Map<String, dynamic>> rankCompanies(List<Map<String, dynamic>> found) {
  bool logo(Map<String, dynamic> c) =>
      tmdbPath(c['logo_path'] ?? c['logoPath']) != null;
  final byName = <String, List<Map<String, dynamic>>>{};
  for (final c in found) {
    if (c['id'] is! int) continue;
    byName.putIfAbsent('${c['name']}'.trim().toLowerCase(), () => []).add(c);
  }
  for (final same in byName.values) {
    same.sort((a, b) => logo(a) != logo(b)
        ? (logo(a) ? -1 : 1)
        : (a['id'] as int).compareTo(b['id'] as int));
  }
  return [
    for (final same in byName.values) same.first,
    for (final same in byName.values) ...same.skip(1),
  ];
}

/// Personnes et studios de TMDB (par Seerr) pour la recherche de la
/// capsule. Vide sans Seerr ; une erreur ne prive jamais des autres
/// résultats.
final entitySearchProvider = FutureProvider.autoDispose
    .family<List<EntityResult>, ({String query, String language})>(
        (ref, search) async {
  final query = search.query.trim();
  if (query.length < 2) return const [];
  final client = letterboxdDiscoveryClient(
      ref.read(userProvider)?.seerrCredentials,
      interval: Duration.zero);
  if (client == null) return const [];
  ref.onDispose(client.close);
  List<Map<String, dynamic>> list(Object? value) => value is List
      ? value.whereType<Map<String, dynamic>>().toList()
      : const [];
  // Seerr valide la requête après l'avoir décodée : elle part encodée,
  // comme pour la recherche de titres.
  final encoded = Uri.encodeComponent(query);
  final language = search.language.split('-').first;
  Future<Map<String, dynamic>> safe(Future<Map<String, dynamic>> request) =>
      request.catchError((_) => <String, dynamic>{});
  {
    final (people, companies) = await (
      safe(client.get('search',
          query: {'query': encoded, 'page': '1'}, language: language)),
      // Les studios : Seerr passe la requête telle quelle à TMDB (pas de
      // double encodage) et rend sa réponse brute, en snake_case.
      safe(client.get('search/company', query: {'query': query, 'page': '1'})),
    ).wait;
    return [
      for (final p in list(people['results'])
          .where((r) => r['mediaType'] == 'person' && r['id'] is int)
          .take(_people))
        EntityResult(
            kind: UpcomingFollowKind.person,
            id: p['id'] as int,
            name: p['name'] as String? ?? '',
            image: tmdbPath(p['profilePath']),
            detail: [
              switch (EntityStrings.department(
                  p['knownForDepartment'] as String?)) {
                '' => EntityStrings.person,
                final department => department,
              },
              [
                for (final k in list(p['knownFor']).take(2))
                  if ((k['title'] ?? k['name']) case final String t) t
              ].join(', '),
            ].where((s) => s.isNotEmpty).join(' · ')),
      for (final c
          in rankCompanies(list(companies['results'])).take(_companies))
        EntityResult(
            kind: UpcomingFollowKind.company,
            id: c['id'] as int,
            name: c['name'] as String? ?? '',
            image: tmdbPath(c['logo_path'] ?? c['logoPath']),
            detail: [
              EntityStrings.studio,
              if ((c['origin_country'] ?? c['originCountry'])
                  case final String country when country.isNotEmpty)
                country,
            ].join(' · ')),
    ];
  }
});
