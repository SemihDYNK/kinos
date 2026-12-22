import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:kinos/letterboxd/letterboxd_matching.dart';
import 'package:kinos/letterboxd/letterboxd_model.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/plex/plex_history.dart';
import 'package:kinos/recommendations/seerr/discovery_client.dart';

import 'plex_support.dart';

int _at(int day, [int hour = 21]) =>
    DateTime(2026, 5, day, hour).millisecondsSinceEpoch ~/ 1000;

Map<String, Object> row(int id, int viewedAt,
        {Object account = 42, bool there = true, String type = 'movie'}) =>
    {
      if (there) 'ratingKey': '$id',
      'type': type,
      'title': 'Film $id',
      'originallyAvailableAt': '2001-03-04',
      'viewedAt': viewedAt,
      'accountID': account,
    };

void main() {
  late List<http.Request> sent;
  setUp(() => sent = []);

  PlexClient plex(List<Map<String, Object>> rows,
          {Object accounts = 403, Object? server, Object? history}) =>
      PlexClient(
          server: () => (url: 'https://loin.test', token: 'jeton'),
          deviceId: 'appareil',
          wait: (_) async {},
          client: fakePlex({
            '/accounts': accounts,
            '/': server ?? <String, Object>{},
            '/status/sessions/history/all': history ?? {'Metadata': rows},
          }, sent));
  Future<List<PlexSeance>> read(PlexClient plex,
          {List<PlexSeance> known = const []}) =>
      readPlexHistory(plex, accountId: '42', name: 'Léa', known: known);

  test('un invité : seulement ses lignes', () async {
    final history = await read(plex([
      for (final (i, account) in [42, 1, 7, 42, '42', 99].indexed)
        row(i, _at(20 - i), account: account)
    ]));
    expect([for (final s in history) s.itemId], ['0', '3', '4']);
    expect(history.first.viewedAt, DateTime(2026, 5, 20, 21));
    expect(history.first.released, DateTime(2001, 3, 4));
  });

  Map<String, Object> accounts(String name) => {
        'Account': [
          {'id': 0, 'name': ''},
          {'id': 1, 'name': name},
          {'id': 7, 'name': 'Max'},
        ]
      };
  final mixed = [
    row(1, _at(9), account: 1),
    row(2, _at(8), account: 7),
    row(3, _at(7), account: 42),
  ];

  test('le propriétaire : `1`, si le serveur confirme son nom', () async {
    expect((await read(plex(mixed, accounts: accounts('léa')))).single.itemId,
        '1');
    // Le nom affiché diffère du nom du compte.
    expect(
        (await read(plex(mixed,
                accounts: accounts('lea.m'),
                server: {'myPlexUsername': 'lea.m'})))
            .single
            .itemId,
        '1');
  });

  test('le propriétaire, sans confirmation : aucune ligne', () async {
    expect(await read(plex(mixed, accounts: accounts('Autre'))), isEmpty);
    expect(await read(plex(mixed, accounts: <String, Object>{})), isEmpty);
    expect(sent.where((r) => r.url.path.contains('history')), isEmpty);
    // Une panne n'est pas « un invité » : l'historique serait celui de tous.
    await expectLater(
        read(plex(mixed, accounts: 500)), throwsA(isA<PlexFailure>()));
  });

  test('trois vues, un titre retiré, et ce qui n’est pas du journal', () async {
    final history = await read(plex([
      row(1, _at(9)),
      row(1, _at(6)),
      row(1, _at(2)),
      row(5, _at(1), there: false),
      row(6, _at(1), type: 'track'),
      row(7, _at(1), type: 'clip'),
      {
        'type': 'episode',
        'ratingKey': '8',
        'title': 'Pilote',
        'grandparentTitle': 'Les Vagues',
        'parentIndex': 2,
        'index': 3,
        'viewedAt': _at(1),
        'accountID': 42,
      },
    ]));
    expect(history, hasLength(5));
    expect(history.where((s) => s.itemId == '1'), hasLength(3));
    final removed = history[3];
    expect((removed.itemId, removed.title, removed.released?.year),
        (null, 'Film 5', 2001));
    final episode = history.last;
    expect((episode.seriesTitle, episode.season, episode.episode),
        ('Les Vagues', 2, 3));
  });

  test('un épisode sans titre compte, par sa série et son numéro', () async {
    Map<String, Object> untitled({String? id, int? number, int day = 1}) => {
          'type': 'episode',
          if (id != null) 'ratingKey': id,
          'grandparentTitle': 'Les Vagues',
          'parentIndex': 2,
          if (number != null) 'index': number,
          'viewedAt': _at(day),
          'accountID': 42,
        };
    final history = await read(plex([
      untitled(id: '8', number: 3, day: 4),
      untitled(number: 4, day: 3),
      untitled(day: 2),
      // Rien ne dit ce que c'était.
      {'type': 'episode', 'viewedAt': _at(1), 'accountID': 42},
      {'type': 'movie', 'viewedAt': _at(1), 'accountID': 42},
    ]));
    expect([
      for (final s in history) (s.itemId, s.title, s.episode)
    ], [
      ('8', 'Épisode 3', 3),
      (null, 'Épisode 4', 4),
      (null, 'Épisode', null)
    ]);
    expect({for (final s in history) s.seriesTitle}, {'Les Vagues'});
  });

  test('450 lignes : trois pages, puis seulement les nouvelles', () async {
    final rows = [for (var i = 0; i < 450; i++) row(i, _at(1) - i * 60)];
    final client = plex(rows);
    final first = await read(client);
    expect(first, hasLength(450));
    int pages() => sent.where((r) => r.url.path.contains('history')).length;
    expect(pages(), 3);
    sent.clear();
    rows.insert(0, row(900, _at(2)));
    final second = await read(client, known: first);
    expect(second, hasLength(451));
    expect(second.first.itemId, '900');
    expect(pages(), 1);
  });

  test('page 2 en échec : une erreur, jamais un historique tronqué', () async {
    final client = PlexClient(
        server: () => (url: 'https://loin.test', token: 'jeton'),
        deviceId: 'appareil',
        wait: (_) async {},
        client: MockClient((request) async {
          if (request.url.path == '/accounts') return http.Response('', 403);
          if (request.headers['X-Plex-Container-Start'] != '0') {
            return http.Response('', 500);
          }
          return http.Response(
              jsonEncode({
                'MediaContainer': {
                  'Metadata': [for (var i = 0; i < 200; i++) row(i, _at(1) - i)]
                }
              }),
              200);
        }));
    await expectLater(read(client), throwsA(isA<PlexFailure>()));
  });

  group('un titre retiré, sur TMDB', () {
    PlexSeance removed(String title, int year) => (
          itemId: null,
          movie: true,
          title: title,
          seriesTitle: null,
          season: null,
          episode: null,
          released: DateTime(year),
          viewedAt: DateTime(2024)
        );
    LetterboxdWork work(String title, int year, int id,
            {List<String> aliases = const []}) =>
        LetterboxdWork(
            title: title,
            year: year,
            tmdbId: id,
            aliases: aliases,
            traits: const []);

    test('un seul de même titre et de même année, sinon rien', () async {
      final search = _Search({
        'Le Phare': [
          work('The Lighthouse', 2001, 5, aliases: ['Le Phare'])
        ],
        'Vertige': [work('Vertige', 1999, 1), work('Vertige', 1999, 2)],
        'Rivage': [work('Rivage', 1980, 3)],
      });
      final found = await matchRemoved([
        removed('Le Phare', 2001),
        removed('Le Phare', 2001),
        removed('Vertige', 1999),
        removed('Rivage', 1999),
      ], search);
      expect(found, {'Le Phare|2001': 5});
      expect(search.asked, ['Le Phare', 'Vertige', 'Rivage']);
    });
  });
}

class _Search extends LetterboxdResolver {
  _Search(this.answers)
      : super(DiscoveryClient(
            baseUrl: Uri.parse('https://seerr.test'), headers: const {}));
  final Map<String, List<LetterboxdWork>> answers;
  final asked = <String>[];
  @override
  Future<List<LetterboxdWork>> searchTitle(String title) async {
    asked.add(title);
    return answers[title] ?? const [];
  }
}
