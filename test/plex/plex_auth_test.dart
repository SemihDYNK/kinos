import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:kinos/plex/plex_auth.dart';
import 'package:kinos/plex/plex_client.dart';

void main() {
  late List<http.Request> sent;
  late DateTime clock;

  PlexAuth auth(http.Response Function(http.Request) answer) => PlexAuth(
      deviceId: 'appareil',
      now: () => clock,
      wait: (delay) async => clock = clock.add(delay),
      client: MockClient((request) async {
        sent.add(request);
        return answer(request);
      }));

  http.Response json(Object? body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);

  PlexPin pin({int seconds = 1800}) => (
        id: 7,
        code: 'CODE',
        page: Uri.parse('https://app.plex.tv/auth'),
        expiresAt: clock.add(Duration(seconds: seconds))
      );

  setUp(() {
    sent = [];
    clock = DateTime(2026, 12, 22);
  });

  test('the page to approve names the device and the code', () async {
    final started = await auth(
        (_) => json({'id': 7, 'code': 'CODE', 'expiresIn': 1800}, 201)).start();
    expect(sent.single.method, 'POST');
    expect('${sent.single.url}', 'https://plex.tv/api/v2/pins?strong=true');
    expect('${started.page}',
        startsWith('https://app.plex.tv/auth#?clientID=appareil&code=CODE'));
    expect(started.expiresAt, clock.add(const Duration(minutes: 30)));
  });

  test('approved at the third try', () async {
    var tries = 0;
    final token = await auth(
            (_) => json({'id': 7, 'authToken': ++tries < 3 ? null : 'jeton'}))
        .waitForApproval(pin(), cancelled: () => false);
    expect(token, 'jeton');
    expect(sent, hasLength(3));
  });

  test('cancelled: nothing more is asked', () async {
    expect(
        await auth((_) => json({'authToken': 'jeton'}))
            .waitForApproval(pin(), cancelled: () => true),
        isNull);
    expect(sent, isEmpty);
  });

  test('cancelled while plex.tv answers: the approval is dropped', () async {
    var closed = false;
    final token = await auth((_) {
      closed = true;
      return json({'authToken': 'jeton'});
    }).waitForApproval(pin(), cancelled: () => closed);
    expect(token, isNull);
  });

  test('expired', () async {
    expect(
        await auth((_) => json({'authToken': null}))
            .waitForApproval(pin(seconds: 5), cancelled: () => false),
        isNull);
    expect(sent, hasLength(2));
    expect(
        await auth((_) => json({}, 404))
            .waitForApproval(pin(), cancelled: () => false),
        isNull);
  });

  test('a cut does not end the wait', () async {
    var tries = 0;
    final token = await auth((request) {
      if (++tries == 1) throw http.ClientException('coupé', request.url);
      if (tries == 2) return json({}, 502);
      return json({'authToken': 'jeton'});
    }).waitForApproval(pin(), cancelled: () => false);
    expect(token, 'jeton');
  });

  test('the account', () async {
    final account = await auth((_) => json({
          'id': 42,
          'title': 'Léa',
          'username': 'lea',
          'thumb': 'https://p'
        })).account('jeton');
    expect(
        account, (id: '42', name: 'Léa', avatar: 'https://p', token: 'jeton'));
    expect(sent.single.headers['X-Plex-Token'], 'jeton');
    await expectLater(auth((_) => json({}, 401)).account('vieux'),
        throwsA(isA<PlexUnauthorized>()));
  });

  test('only servers that open are kept, each with its own token', () async {
    Map<String, Object?> device(String id, String provides, String? token) => {
          'name': 'Chez $id',
          'provides': provides,
          'clientIdentifier': id,
          'owned': false,
          'accessToken': token,
          'connections': [
            {'uri': 'https://$id.test:32400', 'local': true, 'relay': false},
            {'uri': 'https://r.test:8443', 'local': false, 'relay': true},
          ],
        };
    final servers = await auth((_) => json([
          device('a', 'server', 'jeton-a'),
          device('tele', 'client,player', 'x'),
          device('b', 'client,server', 'jeton-b'),
          device('ferme', 'server', null),
        ])).servers('jeton');
    expect(servers.map((s) => (s.machineId, s.token)),
        [('a', 'jeton-a'), ('b', 'jeton-b')]);
    expect(servers.first.addresses.map((a) => (a.local, a.relay)),
        [(true, false), (false, true)]);
  });
}
