import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

/// Les horaires d'une réplique, en millisecondes.
typedef SubtitleCue = ({int start, int end});

enum SubtitleAlignStatus {
  /// Un décalage sûr a été trouvé.
  aligned,

  /// Une des deux pistes a trop peu de répliques pour conclure.
  tooFewCues,

  /// Les deux pistes ne coïncident pas, ou seulement par endroits : autre
  /// film, autre montage.
  noMatch,
}

typedef SubtitleAlignment = ({
  SubtitleAlignStatus status,

  /// Le décalage à appliquer à la piste affichée. Zéro sans résultat sûr.
  Duration offset,

  /// Le facteur qui étire ses horaires, avant le décalage.
  double speed,

  /// De 0 (hasard) à 1 (chaque réplique retombe sur sa voisine).
  double confidence,
});

/// En dessous, des répliques tombent d'accord par hasard. Écarte aussi les
/// pistes forcées qui ne s'annoncent pas comme telles.
const subtitleAlignMinCues = 40;

/// Sous cette confiance, rien n'est changé.
const subtitleAlignMinConfidence = 0.25;

/// Deux débuts de réplique plus proches que cela sont tenus pour la même.
const _tolerance = 250;

/// Finesse de la recherche. Le résultat est ensuite affiné.
const _bin = 20;

const _sections = 6;

const _film = 24000 / 1001;

/// Les vitesses d'un sous-titre tiré d'une autre version du film : cinéma
/// (24), NTSC (23,976) et PAL (25 images par seconde).
const subtitleSpeeds = [
  25 / _film,
  _film / 25,
  24 / _film,
  _film / 24,
  25 / 24,
  24 / 25,
];

/// Ce qu'une autre vitesse doit gagner en confiance pour être préférée : sur
/// un épisode court, deux vitesses voisines se valent presque.
const _speedGain = 0.05;

final _clock = RegExp(
    r'(?:(\d+):)?(\d{1,2}):(\d{1,2})[,.](\d{1,3})\s*-->\s*(?:(\d+):)?(\d{1,2}):(\d{1,2})[,.](\d{1,3})');
final _ass = RegExp(
    r'^Dialogue:[^,]*,\s*(\d+):(\d{1,2}):(\d{1,2})[.:](\d{1,3})\s*,\s*(\d+):(\d{1,2}):(\d{1,2})[.:](\d{1,3})',
    multiLine: true);

/// Les horaires d'un fichier SRT, VTT, ASS ou SSA, dans l'ordre.
///
/// Le texte ne sert pas : l'encodage non plus, les horaires sont en ASCII
/// partout (en UTF-16, entrecoupés de zéros).
List<SubtitleCue> parseSubtitleCues(Uint8List bytes) {
  final text = latin1.decode(bytes).replaceAll('\x00', '');
  final cues = <SubtitleCue>{};
  for (final pattern in [_clock, _ass]) {
    for (final match in pattern.allMatches(text)) {
      int at(int group) {
        int part(int i) => int.parse(match.group(i) ?? '0');
        final fraction = match.group(group + 3)!.padRight(3, '0');
        return ((part(group) * 60 + part(group + 1)) * 60 + part(group + 2)) *
                1000 +
            int.parse(fraction);
      }

      final cue = (start: at(1), end: at(5));
      // Les effets image par image des fichiers ASS ne sont pas des répliques.
      if (cue.end - cue.start >= 200) cues.add(cue);
    }
    if (cues.isNotEmpty) break;
  }
  return cues.toList()..sort((a, b) => a.start.compareTo(b.start));
}

/// Les débuts de réplique, sans les répliques affichées ensemble.
List<int> _starts(List<SubtitleCue> cues) {
  final starts = <int>[];
  for (final cue in cues) {
    if (starts.isEmpty || cue.start - starts.last > 100) starts.add(cue.start);
  }
  return starts;
}

/// L'écart entre [time] et le début le plus proche dans [starts].
int _nearest(List<int> starts, int time) {
  var low = 0, high = starts.length;
  while (low < high) {
    final middle = (low + high) >> 1;
    starts[middle] < time ? low = middle + 1 : high = middle;
  }
  final after = low < starts.length ? starts[low] - time : 1 << 40;
  final before = low > 0 ? starts[low - 1] - time : -(1 << 40);
  return after < -before ? after : before;
}

/// Le décalage, et au besoin la vitesse, qui posent [shown] sur [reference].
SubtitleAlignment alignSubtitles(
    {required List<SubtitleCue> shown,
    required List<SubtitleCue> reference,
    Duration limit = const Duration(minutes: 5)}) {
  var best = _alignAt(1, shown, reference, limit);
  if (best.status == SubtitleAlignStatus.tooFewCues) return best;
  var needed = best.confidence + _speedGain;
  for (final speed in subtitleSpeeds) {
    final found = _alignAt(speed, shown, reference, limit);
    if (found.status == SubtitleAlignStatus.aligned &&
        (best.status != SubtitleAlignStatus.aligned ||
            found.confidence > needed)) {
      best = found;
      needed = found.confidence;
    }
  }
  return best;
}

/// Le décalage constant qui pose [shown] sur [reference], deux pistes du
/// même film, même dans deux langues.
///
/// Les répliques d'un film commencent avec les voix, quelle que soit la
/// langue : au bon décalage, les débuts des deux pistes tombent ensemble
/// bien plus souvent que par hasard. Chaque paire de débuts vote pour son
/// écart ; le plus voté l'emporte, s'il tient d'un bout à l'autre du film.
SubtitleAlignment _alignAt(double speed, List<SubtitleCue> shown,
    List<SubtitleCue> reference, Duration limit) {
  SubtitleAlignment refused(SubtitleAlignStatus status,
          [double confidence = 0]) =>
      (status: status, offset: Duration.zero, speed: 1, confidence: confidence);

  final a = [for (final start in _starts(shown)) (start * speed).round()];
  final b = _starts(reference);
  if (min(a.length, b.length) < subtitleAlignMinCues) {
    return refused(SubtitleAlignStatus.tooFewCues);
  }

  final reach = limit.inMilliseconds;
  final votes = Float64List(2 * reach ~/ _bin + 1);
  const spread = _tolerance ~/ _bin;
  var from = 0;
  for (final start in a) {
    while (from < b.length && b[from] < start - reach) {
      from++;
    }
    for (var j = from; j < b.length && b[j] <= start + reach; j++) {
      final center = (b[j] - start + reach) ~/ _bin;
      // Un vote franc au centre, plus faible autour.
      for (var k = max(0, center - spread);
          k <= min(votes.length - 1, center + spread);
          k++) {
        votes[k] += 1 - (k - center).abs() / (spread + 1);
      }
    }
  }
  var best = 0;
  for (var k = 1; k < votes.length; k++) {
    if (votes[k] > votes[best]) best = k;
  }
  var offset = best * _bin - reach;

  // Affiné sur l'écart médian des répliques qui se répondent.
  final gaps = [
    for (final start in a)
      if (_nearest(b, start + offset) case final gap
          when gap.abs() <= _tolerance)
        gap,
  ]..sort();
  if (gaps.isEmpty) return refused(SubtitleAlignStatus.noMatch);
  offset += gaps[gaps.length ~/ 2];

  // La piste la plus courte est celle dont on attend que tout réponde.
  final (few, many, sign) = a.length <= b.length ? (a, b, 1) : (b, a, -1);

  /// Ce que la part d'accord dépasse le hasard, ramené entre 0 et 1.
  double agreement(int from, int to) {
    double share(int shift) {
      var hits = 0;
      for (var i = from; i < to; i++) {
        if (_nearest(many, few[i] + shift).abs() <= _tolerance) hits++;
      }
      return hits / (to - from);
    }

    // Le hasard se mesure sur les mêmes répliques, à de mauvais décalages.
    var chance = 0.0;
    const wrong = [-13700, -9100, -5300, -2900, 3100, 5900, 8300, 14900];
    for (final shift in wrong) {
      chance += share(sign * offset + shift) / wrong.length;
    }
    return max(0, (share(sign * offset) - chance) / (1 - min(chance, 0.95)));
  }

  final confidence = agreement(0, few.length);
  if (confidence < subtitleAlignMinConfidence) {
    return refused(SubtitleAlignStatus.noMatch, confidence);
  }
  // Un autre montage n'est juste que par endroits.
  for (var s = 0; s < _sections; s++) {
    final local = agreement(
        few.length * s ~/ _sections, few.length * (s + 1) ~/ _sections);
    if (local < confidence * 0.4) {
      return refused(SubtitleAlignStatus.noMatch, confidence);
    }
  }
  return (
    status: SubtitleAlignStatus.aligned,
    offset: Duration(milliseconds: offset),
    speed: speed,
    confidence: confidence,
  );
}

/// Hors du fil de l'interface. Ici, et non chez l'appelant : la fonction
/// envoyée ne doit rien emporter d'autre que ses données.
Future<List<SubtitleCue>> parseSubtitleCuesInBackground(Uint8List bytes) =>
    Isolate.run(() => parseSubtitleCues(bytes));

Future<SubtitleAlignment> alignSubtitlesInBackground(
        {required List<SubtitleCue> shown,
        required List<SubtitleCue> reference,
        required Duration limit}) =>
    Isolate.run(
        () => alignSubtitles(shown: shown, reference: reference, limit: limit));
