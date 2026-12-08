import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:kinos/recommendations/seerr/discovery_client.dart';
import 'package:kinos/seasonal/season.dart';
import 'package:kinos/seasonal/season_requests.dart';

void main() {
  test('seuls les films absents et jamais demandés sont proposés', () async {
    final client = DiscoveryClient(
      baseUrl: Uri.parse('http://seerr.test'),
      headers: const {},
      interval: Duration.zero,
      client: MockClient((request) async {
        final results = request.url.path.endsWith('search/keyword')
            ? [
                {'id': 7, 'name': 'christmas'}
              ]
            : [
                {
                  'id': 1,
                  'title': 'Possédé',
                  'genreIds': [35]
                },
                {
                  'id': 2,
                  'title': 'Demandé',
                  'genreIds': [35],
                  'mediaInfo': {'status': 2}
                },
                {
                  'id': 3,
                  'title': 'Absent',
                  'releaseDate': '2001-12-01',
                  'genreIds': [10751]
                },
                {
                  'id': 4,
                  'title': 'Horreur',
                  'genreIds': [35, 27]
                },
              ];
        return http.Response.bytes(
            utf8.encode(jsonEncode({'results': results})), 200,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
    addTearDown(client.close);
    final films = await seasonRequests(client, Season.christmas,
        owned: {1}, language: 'fr', now: DateTime(2026, 12, 7));
    expect(films.map((f) => (f.tmdbId, f.year)), [(3, 2001)]);
  });
}
