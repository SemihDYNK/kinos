import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:kinos/plex/plex_account.dart';
import 'package:kinos/plex/plex_client.dart';
import 'package:kinos/profiles/servers/server_session.dart';

const _address = 'https://1-2-3-4.abc.plex.direct:32400';

void main() {
  late List<http.Request> sent;
  late List<Duration> waits;

  PlexClient client(Future<http.Response> Function(http.Request) answer,
          {void Function()? check, void Function()? onStalled}) =>
      PlexClient(
          server: () => (url: _address, token: 'jeton-secret'),
          deviceId: 'appareil',
          check: check,
          onStalled: onStalled,
          wait: (delay) async => waits.add(delay),
          client: MockClient((request) {
            sent.add(request);
            return answer(request);
          }));

  http.Response ok(Map<String, Object?> container) => http.Response.bytes(
      utf8.encode(jsonEncode({'MediaContainer': container})), 200);

  setUp(() {
    sent = [];
    waits = [];
  });

  test('a Jellyfin server is never taken for a Plex one', () {
    expect(isPlexServer('plex-abc'), isTrue);
    expect(isPlexServer('0f3c9a7be2d14c5f8a6b1d2e3f405162'), isFalse);
    expect(isPlexServer(''), isFalse);
    expect(isPlexServer(null), isFalse);
    expect(plexMachineId(plexServerId('abc')), 'abc');
  });

  test('the same account on two servers is two users', () {
    expect(plexUserId('42', 'abc'), '42-abc');
    expect(plexUserId('42', 'abc'), isNot(plexUserId('42', 'def')));
  });

  test('the token is in the header, never in the address', () async {
    final plex = client((_) async => ok({'title': 'Café'}));
    expect(await plex.get('/library/sections', query: {'sort': 'a:desc'}),
        {'title': 'Café'});
    expect(sent.single.headers['X-Plex-Token'], 'jeton-secret');
    expect(sent.single.headers['X-Plex-Client-Identifier'], 'appareil');
    expect(
        '${sent.single.url}',
        allOf(startsWith('$_address/library/sections?'),
            isNot(contains('jeton'))));
  });

  test('a page is asked in the headers', () async {
    await client((_) async => ok({})).get('/x', start: 200, size: 50);
    expect(sent.single.headers['X-Plex-Container-Start'], '200');
    expect(sent.single.headers['X-Plex-Container-Size'], '50');
  });

  test('refusals and errors are told apart', () async {
    await expectLater(client((_) async => http.Response('', 401)).get('/x'),
        throwsA(isA<PlexUnauthorized>()));
    await expectLater(
        client((_) async => http.Response('', 404)).get('/x'),
        throwsA(isA<PlexFailure>()
            .having((e) => e.statusCode, 'statusCode', 404)
            .having((e) => e.path, 'path', '/x')));
    await expectLater(
        client((_) async => http.Response('<html>', 200)).get('/x'),
        throwsA(isA<PlexFailure>()));
  });

  test('a starting server is waited for, twice at most', () async {
    final busy = http.Response('', 503, headers: {'retry-after': '2'});
    var left = 1;
    expect(
        await client((_) async => left-- > 0 ? busy : ok({'size': 1}))
            .get('/x'),
        {'size': 1});
    expect(waits, [const Duration(seconds: 2)]);
    sent.clear();
    await expectLater(
        client((_) async => busy).get('/x'), throwsA(isA<PlexFailure>()));
    expect(sent, hasLength(3));
  });

  test('an answer after a change of server is dropped', () async {
    var changed = false;
    final plex = client((_) async {
      changed = true;
      return ok({});
    }, check: () {
      if (changed) throw const ServerChangedException();
    });
    await expectLater(plex.get('/x'), throwsA(isA<ServerChangedException>()));
  });

  test('a cut names neither the address nor the token', () async {
    var stalled = 0;
    final plex = client(
        (request) async => throw http.ClientException('coupé', request.url),
        onStalled: () => stalled++);
    Object? error;
    try {
      await plex.get('/x');
    } catch (e) {
      error = e;
    }
    expect(error, isA<PlexUnreachable>());
    expect('$error',
        allOf(isNot(contains('jeton-secret')), isNot(contains('plex.direct'))));
    expect(sent, hasLength(4));
    expect(stalled, 1);
  });

  test('an action is never sent twice', () async {
    final plex = client(
        (request) async => throw http.ClientException('coupé', request.url));
    await expectLater(plex.send('/:/scrobble', query: {'key': '1'}),
        throwsA(isA<PlexUnreachable>()));
    expect(sent, hasLength(1));
  });
}
