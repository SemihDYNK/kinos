import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/models/items/item_shared_models.dart';
import 'package:kinos/playback/jump_target.dart';

void main() {
  const jump = Duration(seconds: 10);
  const film = Duration(hours: 2);

  test('un saut reste dans le titre', () {
    expect(jumpTarget(const Duration(minutes: 1), jump, duration: film), const Duration(minutes: 1, seconds: 10));
    expect(jumpTarget(const Duration(seconds: 4), -jump, duration: film), Duration.zero);
    expect(jumpTarget(film - const Duration(seconds: 4), jump, duration: film), film);
    expect(jumpTarget(film, jump, duration: film), film);
  });

  test('une durée inconnue, ou celle du titre d\'avant, ne ramène pas au début', () {
    for (final duration in [Duration.zero, const Duration(minutes: 20)]) {
      expect(
        jumpTarget(const Duration(minutes: 40), jump, duration: duration),
        const Duration(minutes: 40, seconds: 10),
      );
    }
  });

  test('un titre de durée inconnue est commencé, jamais vu en entier', () {
    expect(UserData.isPlayed(const Duration(minutes: 40), Duration.zero), isFalse);
    expect(UserData.isPlayed(Duration.zero, Duration.zero), isNull);
    expect(UserData.isPlayed(const Duration(minutes: 115), film), isTrue);
  });
}
