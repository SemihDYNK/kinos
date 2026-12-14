import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/util/request_pacing.dart';

void main() {
  group('RequestGate', () {
    test('never runs more than its limit, keeps arrival order', () async {
      final gate = RequestGate(2);
      final ends = List.generate(5, (_) => Completer<void>());
      final started = <int>[];
      final all = [
        for (var i = 0; i < 5; i++)
          gate.run(() {
            started.add(i);
            return ends[i].future;
          })
      ];
      await pumpEventQueue();
      expect(started, [0, 1]);
      ends[1].complete();
      await pumpEventQueue();
      expect(started, [0, 1, 2]);
      for (final end in ends) {
        if (!end.isCompleted) end.complete();
      }
      await Future.wait(all);
      expect(started, [0, 1, 2, 3, 4]);
    });

    test('a failure gives its place back', () async {
      final gate = RequestGate(1);
      await expectLater(
          gate.run<void>(() async => throw StateError('x')), throwsStateError);
      expect(await gate.run(() async => 7), 7);
    });
  });

  group('waitsItsTurn', () {
    const id = '0123456789abcdef0123456789abcdef';
    bool waits(String path, {String method = 'GET', bool search = false}) =>
        waitsItsTurn(method, Uri.parse('https://host/jellyfin$path'),
            search: search);

    test('lists wait', () {
      expect(waits('/Items'), isTrue);
      expect(waits('/Users/$id/Items'), isTrue);
      expect(waits('/Shows/NextUp'), isTrue);
    });

    test('actions, search and opened titles do not', () {
      expect(waits('/Items', method: 'POST'), isFalse);
      expect(waits('/Items', search: true), isFalse);
      expect(waits('/Users/$id/Items/$id'), isFalse);
      expect(waits('/Shows/$id/Episodes'), isFalse);
    });
  });

  group('sendPaced', () {
    late List<Duration> waits;
    Future<void> wait(Duration delay) async => waits.add(delay);
    Future<int> never() => Completer<int>().future;
    const short = Duration(milliseconds: 5);
    setUp(() => waits = []);

    test('a stalled read is resent later, once the server answers', () async {
      var sent = 0;
      final result = await sendPaced(
          () => ++sent == 1 ? never() : Future.value(1),
          repeatable: true,
          serverAnswers: () async => true,
          timeout: short,
          wait: wait);
      expect(result, 1);
      expect(sent, 2);
      expect(waits, [stalledRetryDelays.first]);
    });

    test('nothing is resent while the server stays silent', () async {
      var sent = 0, stalls = 0;
      await expectLater(
          sendPaced(() {
            sent++;
            return never();
          },
              repeatable: true,
              serverAnswers: () async => false,
              onStalled: () => stalls++,
              timeout: short,
              wait: wait),
          throwsA(isA<TimeoutException>()));
      expect(sent, 1);
      expect(stalls, 2);
      expect(waits, stalledRetryDelays);
    });

    test('a stalled read is sent three times at most', () async {
      var sent = 0;
      await expectLater(
          sendPaced(() {
            sent++;
            return never();
          },
              repeatable: true,
              serverAnswers: () async => true,
              timeout: short,
              wait: wait),
          throwsA(isA<TimeoutException>()));
      expect(sent, 3);
    });

    test('a broken connection is retried quickly', () async {
      var sent = 0;
      final result = await sendPaced<int>(
          () async => ++sent < 3 ? throw const SocketException('x') : 1,
          repeatable: true,
          serverAnswers: () async => fail('no check needed'),
          wait: wait);
      expect(result, 1);
      expect(waits.every((d) => d < const Duration(seconds: 1)), isTrue);
    });

    test('an action is never resent', () async {
      var sent = 0;
      await expectLater(
          sendPaced<int>(() async {
            sent++;
            throw const SocketException('x');
          }, repeatable: false, serverAnswers: () async => true, wait: wait),
          throwsA(isA<SocketException>()));
      expect(sent, 1);
    });

    test('the place is free during the wait', () async {
      final gate = RequestGate(1);
      var sent = 0;
      final result = await sendPaced(
          () => ++sent == 1 ? never() : Future.value(1),
          repeatable: true,
          serverAnswers: () async => true,
          gate: gate,
          timeout: short,
          wait: (_) async => expect(await gate.run(() async => 2), 2));
      expect(result, 1);
    });

    test('home rows outlast every retry', () {
      final longest = requestTimeout * 3 +
          stalledRetryDelays.reduce((a, b) => a + b) +
          const Duration(seconds: 12);
      expect(homeRequestPatience, greaterThan(longest));
    });
  });
}
