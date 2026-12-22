import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/services/update_intro_sounds.dart';
import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/update_intro/update_intro_timeline.dart';

void main() {
  test('every sound of the 1.0 intro is bundled and credited', () {
    final notice = File('NOTICE').readAsStringSync();
    for (final name in ['note_1', 'note_6', 'rise', 'impact']) {
      expect(notice, contains('intro_1_0_$name.ogg'));
    }
    for (final name in [
      for (var i = 1; i <= 6; i++) 'note_$i',
      'rise',
      'impact'
    ]) {
      expect(File('assets/sounds/intro_1_0_$name.ogg').existsSync(), isTrue,
          reason: name);
    }
  });

  test('a note never cuts one that has just started', () {
    for (final (films, windows, brief) in [
      (400, [0, 4, 5, 6, 7, 8, 9, 10], false),
      (40, [0, 4, 5], false),
      (12, [0, 4, 5, 6, 7, 8], false),
      (3, [0, 1, 2], false),
      (400, [0, 1, 2, 3], true),
    ]) {
      final notes =
          UpdateIntroTimeline(films: films, windows: windows, brief: brief)
              .notes;
      final last = <int, double>{};
      for (final (i, at) in notes.indexed) {
        final pitch = UpdateIntroSounds.pitchOf(i);
        final before = last[pitch];
        if (before != null) expect(at - before, greaterThan(1.7));
        last[pitch] = at;
      }
    }
  });

  test('the silence before the impact is kept', () {
    expect(AppUpdateIntro.impactPickup, lessThan(AppUpdateIntro.hush / 1.5));
  });
}
