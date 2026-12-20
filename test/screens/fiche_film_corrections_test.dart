import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kinos/ratings/kinos_rating_button.dart';
import 'package:kinos/screens/details_screens/components/media_meta_line.dart';

void main() {
  test('la note de la ligne de métadonnées porte une étoile', () {
    expect(
        buildMediaMetaLine(
            year: 2019,
            extras: ['2h 10m'],
            communityRating: 7.8,
            genres: ['Comédie']),
        '2019 · 2h 10m · ★ 7,8 · Comédie');
    expect(buildMediaMetaLine(year: 2019, communityRating: 0), '2019');
  });

  testWidgets('les étoiles gardent la même taille, quel que soit le nombre',
      (tester) async {
    Future<Set<double>> sizes(int value) async {
      await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr, child: StarRow(value: value)));
      return {
        for (final icon in tester.widgetList<Icon>(find.byType(Icon)))
          icon.size!
      };
    }

    final all = <double>{};
    for (final value in [0, 1, 3, 5, 7, 10]) {
      final found = await sizes(value);
      expect(found.length, 1, reason: 'une seule taille pour $value/10');
      expect(tester.widgetList<Icon>(find.byType(Icon)).length, 5);
      all.addAll(found);
    }
    expect(all.length, 1);
  });
}
