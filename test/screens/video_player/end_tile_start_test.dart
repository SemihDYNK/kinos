import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/models/settings/video_player_settings.dart';
import 'package:kinos/screens/video_player/components/video_player_next_wrapper.dart';

void main() {
  const film = Duration(minutes: 120);
  const last = Duration(minutes: 119, seconds: 28);

  test('la tuile vient dès le générique repéré', () {
    expect(
        endTileStart(film, AutoNextType.smart,
            creditsStart: const Duration(minutes: 110)),
        const Duration(minutes: 110));
  });

  test('une scène après le générique ne le fait plus ignorer', () {
    // Le générique finit 5 min avant la fin du fichier.
    expect(
        endTileStart(film, AutoNextType.smart,
            creditsStart: const Duration(minutes: 105)),
        const Duration(minutes: 105));
  });

  test('sans générique, ou réglé à 30 s, la toute fin', () {
    expect(endTileStart(film, AutoNextType.smart), last);
    expect(
        endTileStart(film, AutoNextType.static,
            creditsStart: const Duration(minutes: 110)),
        last);
  });

  test('un générique repéré trop tôt est une erreur', () {
    expect(
        endTileStart(film, AutoNextType.smart,
            creditsStart: const Duration(minutes: 30)),
        last);
  });
}
