import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/screens/shared/startup_video.dart';

void main() {
  test('the blade edge is a line through its two points', () {
    const line = BladeLine(.2, 0, .4, 1);
    expect(line.xAt(0), closeTo(.2, 1e-9));
    expect(line.xAt(.5), closeTo(.3, 1e-9));
    expect(line.xAt(1), closeTo(.4, 1e-9));
  });

  test('the track picks the frame shown, and holds the last one', () {
    final track = BladeTrack.parse('{"fps": 60, "frames": ['
        '[0, 0, 0, 1, 0.1, 0, 0.1, 1], [0.5, 0, 0.5, 1, 0.6, 0, 0.6, 1]]}');
    expect(track.at(Duration.zero).back.x0, 0);
    expect(track.at(const Duration(milliseconds: 17)).back.x0, .5);
    expect(track.at(const Duration(seconds: 5)).front.x0, .6);
  });

  test('the shipped track crosses the screen, back edge last', () {
    final track = BladeTrack.parse(
        File('assets/intro/blade_track.json').readAsStringSync());
    final first = track.frames.first, last = track.frames.last;
    // Hors champ à gauche au départ, sortie à droite à la fin.
    expect(first.front.xAt(0) < 0 && first.front.xAt(1) < 0, isTrue);
    expect(last.back.xAt(0) > 1 && last.back.xAt(1) > 1, isTrue);
    for (final edges in track.frames) {
      expect(edges.back.xAt(.5), lessThan(edges.front.xAt(.5)));
    }
    expect(track.frames.length / track.fps,
        closeTo(StartupVideo.bladeDuration.inMilliseconds / 1000, .02));
  });
}
