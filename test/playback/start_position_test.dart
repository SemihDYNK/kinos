import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/wrappers/players/start_position.dart';

void main() {
  const resume = Duration(minutes: 40);

  test('sans départ demandé, toute position est vraie', () {
    final start = StartPosition();
    expect(start.accepts(Duration.zero), isTrue);
    expect(start.accepts(const Duration(minutes: 3)), isTrue);
    expect(start.missed(Duration.zero), isNull);
  });

  test('parti de zéro au lieu de la reprise : rien ne compte avant le rattrapage', () {
    final start = StartPosition()..expect(resume);
    expect(start.accepts(const Duration(milliseconds: 40)), isFalse);
    expect(start.missed(const Duration(milliseconds: 40)), resume);
    // mpv part de l'image clé d'avant.
    expect(start.accepts(resume - const Duration(seconds: 3)), isTrue);
  });

  test('une fois arrivé, on revient au début librement', () {
    final start = StartPosition()..expect(resume);
    expect(start.accepts(resume), isTrue);
    expect(start.accepts(const Duration(seconds: 1)), isTrue);
    expect(start.missed(Duration.zero), isNull);
  });

  test('un saut avant l\'ouverture remplace le départ, même en arrière', () {
    final start = StartPosition()..expect(resume);
    const earlier = Duration(minutes: 10);
    start.expect(earlier);
    expect(start.accepts(resume), isFalse);
    expect(start.missed(resume), earlier);
    expect(start.accepts(earlier), isTrue);
  });
}
