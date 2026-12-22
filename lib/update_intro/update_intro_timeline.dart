import 'dart:math' as math;
import 'dart:ui';

import 'package:kinos/theme/app_theme.dart';

/// Un film : une ligne de lumière.
class IntroLine {
  const IntroLine(
      {required this.start,
      required this.offset,
      required this.depth,
      required this.width,
      required this.opacity,
      required this.phase,
      required this.near});

  /// Son arrivée, en secondes depuis la sortie de la lame.
  final double start;

  /// Son écart à l'axe, à mi-hauteur.
  final double offset;

  /// Plus elle est grande, plus la ligne est proche et glisse vite.
  final double depth;
  final double width;
  final double opacity;

  /// Où en est l'éclat qui la remonte.
  final double phase;

  /// Une des premières lignes, celles qu'on a le temps de regarder.
  final bool near;
}

/// Un film qui s'ouvre entre deux arêtes.
class IntroWindow {
  const IntroWindow(
      {required this.start,
      required this.length,
      required this.offset,
      required this.width,
      required this.line});
  final double start;
  final double length;
  final double offset;
  final double width;

  /// La ligne dont il sort.
  final int line;
}

double unit(double t, double from, double to) =>
    ((t - from) / (to - from)).clamp(0.0, 1.0);
double smooth(double t) => t * t * (3 - 2 * t);
double settle(double t) => 1 - math.pow(1 - t, 3).toDouble();

/// Tout ce qui se passe, et quand, pour [films] lignes et des films ouverts
/// ([windows] : la ligne de chacun). Ne dépend de rien d'autre : la même intro
/// à chaque fois.
class UpdateIntroTimeline {
  UpdateIntroTimeline(
      {required int films, List<int> windows = const [], this.brief = false})
      : crowd = films >= AppUpdateIntro.crowd,
        firstOpens = windows.isNotEmpty && windows.first == 0 {
    final delay = firstOpens ? AppUpdateIntro.openingDelay : 0.0;
    final random = math.Random(7);
    // En version courte, seul le premier film a son titre à côté de sa ligne.
    final near = brief
        ? 1
        : crowd
            ? AppUpdateIntro.crowdStarts.length
            : _offsets.length;
    double start(int i) {
      if (brief) {
        return i == 0
            ? 0
            : AppUpdateIntro.briefCrowdFrom +
                // Beaucoup tout de suite, les dernières plus espacées.
                AppUpdateIntro.briefCrowdTime *
                    math.pow((i - 1) / films, AppUpdateIntro.briefCrowdRush);
      }
      if (!crowd) {
        return i == 0
            ? 0
            : delay * 2 +
                AppUpdateIntro.fewFrom +
                (i - 1) * AppUpdateIntro.fewStep;
      }
      if (i < near) {
        return AppUpdateIntro.crowdStarts[i] + (i == 0 ? 0 : delay);
      }
      return AppUpdateIntro.crowdFrom +
          delay +
          (AppUpdateIntro.crowdTime - delay) *
              math.pow(
                  (i - near) / (films - near), 1 / AppUpdateIntro.crowdRush);
    }

    // Les films ouverts d'abord : leur ligne monte juste avant eux.
    var turn = -1;
    this.windows = [
      for (final line in windows)
        if (line == 0)
          IntroWindow(
              start: brief
                  ? AppUpdateIntro.briefOpeningFrom
                  : AppUpdateIntro.openingFrom,
              length: brief
                  ? AppUpdateIntro.briefOpeningLength
                  : AppUpdateIntro.openingLength,
              offset: 0,
              width: AppUpdateIntro.openingWidth,
              line: 0)
        else
          IntroWindow(
              start: brief
                  ? AppUpdateIntro.briefFilmsFrom +
                      ++turn * AppUpdateIntro.briefFilmsStep
                  : crowd
                      ? 4.2 + delay + ++turn * .6
                      // Les titres des premières lignes sont passés.
                      : 3.6 + delay * 2 + ++turn * 1.05,
              length: brief
                  ? AppUpdateIntro.briefFilmLength
                  : crowd
                      ? 1.75
                      : 1.9,
              offset: AppUpdateIntro.filmOffsets[turn],
              width: AppUpdateIntro.filmWidths[turn],
              line: line),
    ];
    final opened = {for (final w in this.windows) w.line: w};
    lines = [
      for (var i = 0; i < films; i++)
        () {
          final window = opened[i];
          final close = i < near || window != null;
          final depth = close
              ? 1.0
              : .35 + 1.5 * math.pow(random.nextDouble(), 2.4).toDouble();
          final wide = depth > 1.15;
          return IntroLine(
            start: window == null || i == 0
                ? start(i)
                : window.start - AppUpdateIntro.lineLead,
            offset: window != null
                ? window.offset
                : close
                    ? _offsets[i]
                    : (random.nextDouble() - .5) *
                        AppUpdateIntro.spread *
                        (.6 + .5 * depth),
            depth: depth,
            width: close
                ? AppUpdateIntro.nearWidth
                : wide
                    ? lerpDouble(3, 9, (depth - 1.15) / .7)!
                    : lerpDouble(.9, 2.1, depth)!,
            opacity: close
                ? AppUpdateIntro.nearOpacity
                : lerpDouble(.26, .74, random.nextDouble())! * (wide ? .75 : 1),
            phase: random.nextDouble() * 2000,
            near: close && (window == null || i == 0),
          );
        }(),
    ];
    final lastLine = lines.fold(0.0, (last, l) => math.max(last, l.start));
    final lastWindow = this.windows.isEmpty
        ? 0.0
        : this.windows.last.start + this.windows.last.length - .4;
    gather = math.max(
        brief
            ? AppUpdateIntro.briefGather
            : crowd
                ? AppUpdateIntro.gatherAfter
                : lastLine + 1.1,
        lastWindow);
  }

  static const _offsets = AppUpdateIntro.nearOffsets;

  /// Celle de chaque démarrage, en huit secondes.
  final bool brief;
  final bool crowd;

  /// Le moment où les lignes arrivent par dizaines.
  double get rush =>
      brief ? AppUpdateIntro.briefCrowdFrom : AppUpdateIntro.crowdFrom;

  /// Le premier film s'ouvre sur la première ligne.
  final bool firstOpens;
  late final List<IntroLine> lines;
  late final List<IntroWindow> windows;

  /// Les lignes commencent à se courber vers l'axe.
  late final double gather;

  /// Elles ne font plus qu'un faisceau, qui s'affine.
  double get gathered =>
      gather +
      (brief ? AppUpdateIntro.briefGatherTime : AppUpdateIntro.gatherTime);

  /// L'impact : « KINOS » s'allume.
  double get impact =>
      gathered + (brief ? AppUpdateIntro.briefHush : AppUpdateIntro.hush);

  /// Le faisceau se dédouble et ouvre l'accueil.
  double get opening =>
      impact + (brief ? AppUpdateIntro.briefHold : AppUpdateIntro.hold);
  double get end =>
      opening + (brief ? AppUpdateIntro.briefOpen : AppUpdateIntro.open);

  /// Les moments où une note sonne : les lignes nommées, puis les films. Le
  /// premier film s'ouvre sur la note de sa ligne.
  late final List<double> notes = [
    for (final line in lines)
      if (line.near) line.start,
    for (final window in windows)
      if (window.line != 0) window.start,
  ]..sort();
}
