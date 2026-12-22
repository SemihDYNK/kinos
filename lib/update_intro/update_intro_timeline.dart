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
      required this.width});
  final double start;
  final double length;
  final double offset;
  final double width;
}

double unit(double t, double from, double to) =>
    ((t - from) / (to - from)).clamp(0.0, 1.0);
double smooth(double t) => t * t * (3 - 2 * t);
double settle(double t) => 1 - math.pow(1 - t, 3).toDouble();

/// Tout ce qui se passe, et quand, pour [films] lignes et [windows] films
/// ouverts. Ne dépend de rien d'autre : la même intro à chaque fois.
class UpdateIntroTimeline {
  UpdateIntroTimeline({required int films, required int windows})
      : crowd = films >= AppUpdateIntro.crowd {
    final random = math.Random(7);
    final near = crowd ? AppUpdateIntro.crowdStarts.length : _offsets.length;
    double start(int i) {
      if (!crowd) {
        return i == 0
            ? 0
            : AppUpdateIntro.fewFrom + (i - 1) * AppUpdateIntro.fewStep;
      }
      if (i < near) return AppUpdateIntro.crowdStarts[i];
      return AppUpdateIntro.crowdFrom +
          AppUpdateIntro.crowdTime *
              math.pow(
                  (i - near) / (films - near), 1 / AppUpdateIntro.crowdRush);
    }

    lines = [
      for (var i = 0; i < films; i++)
        () {
          final close = i < near;
          final depth = close
              ? 1.0
              : .35 + 1.5 * math.pow(random.nextDouble(), 2.4).toDouble();
          final wide = depth > 1.15;
          return IntroLine(
            start: start(i),
            offset: close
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
                : lerpDouble(.2, .62, random.nextDouble())! * (wide ? .75 : 1),
            phase: random.nextDouble() * 2000,
            near: close,
          );
        }(),
    ];
    this.windows = [
      for (var i = 0; i < windows; i++)
        IntroWindow(
            start: crowd ? 4.2 + i * .6 : 2.8 + i * 1.05,
            length: crowd ? 1.75 : 1.9,
            offset: AppUpdateIntro.filmOffsets[i],
            width: AppUpdateIntro.filmWidths[i]),
    ];
    final lastLine = lines.isEmpty ? 0.0 : lines.last.start;
    final lastWindow = this.windows.isEmpty
        ? 0.0
        : this.windows.last.start + this.windows.last.length - .55;
    gather = math.max(
        crowd ? AppUpdateIntro.gatherAfter : lastLine + 1.1, lastWindow);
  }

  static const _offsets = AppUpdateIntro.nearOffsets;

  final bool crowd;
  late final List<IntroLine> lines;
  late final List<IntroWindow> windows;

  /// Les lignes commencent à se courber vers l'axe.
  late final double gather;

  /// Elles ne font plus qu'un faisceau, qui s'affine.
  double get gathered => gather + AppUpdateIntro.gatherTime;

  /// L'impact : « KINOS 1.0 » s'allume.
  double get impact => gathered + AppUpdateIntro.hush;

  /// Le faisceau se dédouble et ouvre l'accueil.
  double get opening => impact + AppUpdateIntro.hold;
  double get end => opening + AppUpdateIntro.open;

  /// Les moments où une note sonne : les lignes nommées, puis les films.
  late final List<double> notes = [
    for (final line in lines)
      if (line.near) line.start,
    if (crowd)
      for (final window in windows) window.start,
  ];
}
