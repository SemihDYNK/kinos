import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/stats/wrapped/wrapped_motion.dart';

void main() {
  // Un titre qui passe juste sur deux lignes à son espacement final : ses
  // lettres plus espacées au début de l'entrée ne doivent pas l'envoyer
  // sur une troisième.
  testWidgets('a title keeps its line count while its letters close in',
      (tester) async {
    final progress = AnimationController(vsync: const TestVSync());
    addTearDown(progress.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 382,
          child: WrappedClock(
            duration: 10,
            motion: true,
            progress: progress,
            child: const WrappedText(
                'Spider-Man : Across the Spider-Verse',
                style: TextStyle(fontSize: 20, height: 1),
                at: 0),
          ),
        ),
      ),
    ));
    final heights = <double>[];
    for (final p in [.02, .08, .15, .25, 1.0]) {
      progress.value = p;
      await tester.pump();
      heights.add(tester.getSize(find.byType(WrappedText)).height);
    }
    expect(heights.toSet(), hasLength(1), reason: '$heights');
    expect(tester.takeException(), isNull);
  });
}
