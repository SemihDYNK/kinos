import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/wrappers/players/load_retry.dart';

void main() {
  const every = Duration(seconds: 5);

  test('un flux muet est rouvert toutes les cinq secondes, une minute au plus',
      () {
    fakeAsync((time) {
      var opened = 0;
      LoadRetry().start((_) async => opened++);
      time.elapse(const Duration(seconds: 4));
      expect(opened, 0);
      time.elapse(const Duration(seconds: 1));
      expect(opened, 1);
      time.elapse(const Duration(minutes: 5));
      expect(opened, inInclusiveRange(11, 12));
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('arrêté, il ne rouvre plus rien', () {
    fakeAsync((time) {
      var opened = 0;
      final retry = LoadRetry()..start((_) async => opened++);
      time.elapse(const Duration(seconds: 3));
      retry.cancel();
      time.elapse(const Duration(minutes: 2));
      expect(opened, 0);
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('arrêté au milieu d\'un essai : l\'essai le sait, et rien ne suit', () {
    fakeAsync((time) {
      final ready = Completer<void>();
      var opened = 0;
      final retry = LoadRetry()
        ..start((wanted) async {
          await ready.future;
          if (wanted()) opened++;
        });
      time.elapse(every);
      retry.cancel();
      ready.complete();
      time.elapse(const Duration(minutes: 2));
      expect(opened, 0);
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('un nouveau titre remplace l\'ancien', () {
    fakeAsync((time) {
      final opened = <String>[];
      final retry = LoadRetry()..start((_) async => opened.add('ancien'));
      time.elapse(const Duration(seconds: 3));
      retry.start((_) async => opened.add('nouveau'));
      time.elapse(every);
      expect(opened, ['nouveau']);
      retry.cancel();
    });
  });
}
