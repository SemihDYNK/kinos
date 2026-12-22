import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:kinos/recommendations/seerr/discovery_client.dart';
import 'package:kinos/upcoming/entity/entity_search.dart';
import 'package:kinos/upcoming/entity/studio_links.dart';
import 'package:kinos/upcoming/upcoming_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/models/seerr/seerr_dashboard_model.dart';
import 'package:kinos/upcoming/entity/entity_models.dart';
import 'package:kinos/upcoming/entity/entity_providers.dart';

void main() {
  test('a Seerr credit becomes a title, with its library status', () {
    final title = EntityTitle.fromJson({
      'id': 438631,
      'mediaType': 'movie',
      'title': 'Dune',
      'releaseDate': '2021-09-15',
      'posterPath': '/d.jpg',
      'character': 'Paul Atreides',
      'popularity': 80.5,
      'mediaInfo': {'status': 5, 'jellyfinMediaId': 'abc'},
    })!;
    expect(title.identity, 'tmdb:movie:438631');
    expect(title.date, DateTime(2021, 9, 15));
    expect(title.inLibrary, isTrue);
    expect(title.status, SeerrMediaStatus.available);
    expect(title.upcoming(DateTime(2026, 11, 18)), isFalse);
    expect(EntityTitle.fromJson({'id': 1, 'mediaType': 'person'}), isNull);
    final tv = EntityTitle.fromJson({'id': 2, 'name': 'Signal'}, type: 'tv')!;
    expect(tv.upcoming(DateTime(2026, 11, 18)), isTrue);
  });

  test('appearances: self, voice, uncredited, a few episodes', () {
    EntityTitle t(String? character, {String type = 'movie', int? episodes}) =>
        EntityTitle(
            type: type,
            id: 1,
            title: 'T',
            character: character,
            episodes: episodes);
    expect(isAppearance(t('Himself')), isTrue);
    expect(isAppearance(t('Narrator (voice)')), isTrue);
    expect(isAppearance(t('Guest (uncredited)')), isTrue);
    expect(isAppearance(t('Paul Atreides')), isFalse);
    expect(isAppearance(t('Lead', type: 'tv', episodes: 2)), isTrue);
    expect(isAppearance(t('Lead', type: 'tv', episodes: 24)), isFalse);
  });

  test('a film role is main once its credits say so; a series by episodes', () {
    const film = EntityTitle(type: 'movie', id: 1, title: 'A', character: 'X');
    const series = EntityTitle(
        type: 'tv', id: 2, title: 'B', character: 'Y', episodes: 30);
    const state = EntityState(main: {'tmdb:movie:1': false});
    expect(state.isMain(film), isFalse);
    expect(const EntityState().isMain(film), isTrue);
    expect(
        const EntityState(main: {'tmdb:movie:1': true}).isMain(film), isTrue);
    expect(state.isMain(series), isTrue);
  });

  test('a studio page opens: Seerr refuses a language on studios and networks',
      () async {
    for (final (kind, detail, discover) in [
      (UpcomingFollowKind.company, 'studio/41077', 'discover/movies'),
      (UpcomingFollowKind.network, 'network/49', 'discover/tv'),
    ]) {
      final asked = <String>[];
      final http = MockClient((request) async {
        final path = request.url.path.split('/api/v1/').last;
        asked.add(path);
        if (request.url.queryParameters.containsKey('language')) {
          return Response('{"message":"Unknown query parameter"}', 400);
        }
        return Response(
            jsonEncode(path == detail
                ? {'id': 1, 'name': 'A24', 'logoPath': '/a24.png'}
                : {
                    'totalPages': 1,
                    'results': [
                      {
                        'id': 7,
                        'title': 'Moonlight',
                        'name': 'Moonlight',
                        'backdropPath': '/m.jpg'
                      }
                    ]
                  }),
            200);
      });
      final container = ProviderContainer(overrides: [
        entityClientProvider.overrideWithValue(() => DiscoveryClient(
            baseUrl: Uri.parse('http://seerr.test'),
            headers: const {},
            interval: Duration.zero,
            client: http)),
      ]);
      addTearDown(container.dispose);
      final key = (kind: kind, id: int.parse(detail.split('/').last));
      final sub = container.listen(entityProvider(key), (_, __) {});
      while (sub.read().loading) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(sub.read().failed, isFalse);
      expect(sub.read().header!.name, 'A24');
      expect(sub.read().header!.backdrop, '/m.jpg');
      expect(sub.read().catalogue.single.title, 'Moonlight');
      expect(asked, containsAll([detail, discover]));
    }
  });

  test('a studio of a title is found by its name, network before company', () {
    final details = {
      'networks': [
        {'id': 49, 'name': 'HBO'}
      ],
      'productionCompanies': [
        {'id': 3268, 'name': 'HBO'},
        {'id': 41077, 'name': 'A24'}
      ],
    };
    expect(
        studioIn(details, 'hbo'), (kind: UpcomingFollowKind.network, id: 49));
    expect(studioIn(details, 'A24'),
        (kind: UpcomingFollowKind.company, id: 41077));
    expect(studioIn(details, 'Inconnu'), isNull);
    expect(studioIn(const {}, 'A24'), isNull);
  });

  test('the known studio comes before its namesakes', () {
    final ranked = rankCompanies([
      {'id': 293354, 'name': 'A24', 'logo_path': '/autre.png'},
      {'id': 12, 'name': 'A24', 'logo_path': null},
      {'id': 41077, 'name': 'A24', 'logo_path': '/a24.png'},
      {'id': 5, 'name': 'A24 Music', 'logo_path': null},
      {'name': 'sans identifiant', 'logo_path': '/x.png'},
    ]);
    expect(ranked.map((c) => c['id']), [41077, 5, 293354, 12]);
  });
}
