import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:kinos/playback/subtitle_align.dart';

/// Un film de deux heures : des scènes bavardes, des silences.
List<SubtitleCue> film(int seed, {int count = 1400}) {
  final random = Random(seed);
  final cues = <SubtitleCue>[];
  var at = 60000;
  for (var i = 0; i < count; i++) {
    final length = 900 + random.nextInt(3200);
    cues.add((start: at, end: at + length));
    at += length + 80 + random.nextInt(1400);
    if (random.nextInt(25) == 0) at += random.nextInt(60000);
  }
  return cues;
}

/// [cues] telles qu'une autre équipe les aurait posées : [keep] des
/// répliques, des débuts à [jitter] ms près, [offset] en plus.
List<SubtitleCue> variant(List<SubtitleCue> cues,
    {int offset = 0, double keep = 1, int jitter = 0, double speed = 1}) {
  final random = Random(7);
  int near() => jitter == 0 ? 0 : random.nextInt(2 * jitter) - jitter;
  return [
    for (final cue in cues)
      if (random.nextDouble() < keep)
        (
          start: (cue.start * speed).round() + offset + near(),
          end: (cue.end * speed).round() + offset + near(),
        ),
  ];
}

void main() {
  final reference = film(1);

  test('une piste décalée est recalée', () {
    for (final offset in [2500, -2500, 41000, -290000]) {
      final found = alignSubtitles(
          shown: variant(reference, offset: offset), reference: reference);
      expect(found.status, SubtitleAlignStatus.aligned, reason: '$offset');
      expect(found.offset.inMilliseconds, closeTo(-offset, 20));
      expect(found.confidence, greaterThan(0.9));
    }
  });

  test('des répliques manquantes et des débuts approximatifs passent', () {
    final found = alignSubtitles(
        shown: variant(reference, offset: 3200, keep: 0.6, jitter: 150),
        reference: variant(reference, keep: 0.8));
    expect(found.status, SubtitleAlignStatus.aligned);
    expect(found.offset.inMilliseconds, closeTo(-3200, 60));
  });

  test('deux films sans rapport ne sont jamais rapprochés', () {
    for (var seed = 2; seed < 22; seed++) {
      final found = alignSubtitles(shown: film(seed), reference: reference);
      expect(found.status, SubtitleAlignStatus.noMatch, reason: '$seed');
      expect(found.offset, Duration.zero);
      expect(found.confidence, lessThan(subtitleAlignMinConfidence / 2));
    }
  });

  test('une autre vitesse est retrouvée, avec son décalage', () {
    for (final speed in subtitleSpeeds) {
      // Un film entier, puis un épisode de vingt minutes.
      for (final count in [1400, 300]) {
        final original = film(3, count: count);
        final found = alignSubtitles(
            shown: variant(original, speed: 1 / speed, jitter: 100)
                .map((cue) => (start: cue.start + 4000, end: cue.end + 4000))
                .toList(),
            reference: original);
        expect(found.status, SubtitleAlignStatus.aligned,
            reason: '$speed, $count');
        expect(found.speed, speed, reason: '$count');
        expect(found.offset.inMilliseconds, closeTo(-4000 * speed, 60));
      }
    }
  });

  test('à la bonne vitesse, elle ne change pas', () {
    for (var seed = 1; seed < 12; seed++) {
      final original = film(seed, count: 250);
      final found = alignSubtitles(
          shown: variant(original, offset: 1800, keep: 0.6, jitter: 200),
          reference: original);
      expect(found.status, SubtitleAlignStatus.aligned, reason: '$seed');
      expect(found.speed, 1, reason: '$seed');
    }
  });

  test('un autre montage est refusé', () {
    final recut = [
      ...reference.take(900),
      ...variant(reference.skip(900).toList(), offset: 20000),
    ];
    final found = alignSubtitles(shown: recut, reference: reference);
    expect(found.status, SubtitleAlignStatus.noMatch);
    expect(found.offset, Duration.zero);
  });

  test('une piste forcée ne sert pas de repère', () {
    expect(
        alignSubtitles(shown: reference, reference: reference.take(11).toList())
            .status,
        SubtitleAlignStatus.tooFewCues);
    expect(alignSubtitles(shown: const [], reference: const []).status,
        SubtitleAlignStatus.tooFewCues);
  });

  test('les horaires se lisent en SRT, VTT, ASS et UTF-16', () {
    Uint8List bytes(String text) => utf8.encode(text);
    const srt = '1\r\n01:02:03,450 --> 01:02:05,000\r\nÇa va ?\r\n';
    const expected = [(start: 3723450, end: 3725000)];
    expect(parseSubtitleCues(bytes(srt)), expected);
    expect(
        parseSubtitleCues(Uint8List.fromList([
          0xFF,
          0xFE,
          for (final unit in srt.codeUnits) ...[unit & 0xFF, unit >> 8],
        ])),
        expected);
    expect(
        parseSubtitleCues(
            bytes('WEBVTT\n\n02:03.450 --> 02:05.000 line:90%\nSalut\n')),
        [(start: 123450, end: 125000)]);
    expect(
        parseSubtitleCues(bytes('[Events]\n'
            'Dialogue: 0,1:02:03.45,1:02:05.00,Default,,0,0,0,,Salut\n'
            'Dialogue: 0,1:02:03.45,1:02:03.49,Fx,,0,0,0,,effet\n'
            'Comment: 0,0:00:00.00,0:00:05.00,Default,,0,0,0,,note\n')),
        expected);
    expect(parseSubtitleCues(bytes('rien')), isEmpty);
  });
}
