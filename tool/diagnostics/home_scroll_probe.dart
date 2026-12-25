// Mesure le défilement de l'accueil, dans la vraie app, à la molette :
//   fvm flutter build linux --profile -t tool/diagnostics/home_scroll_probe.dart
// À lancer sur une copie des données (XDG_DATA_HOME, XDG_CACHE_HOME), jamais
// sur les vraies, et sans rien d'autre qui occupe la machine.
import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:kinos/main.dart' as app;

final _frames = <FrameTiming>[];
bool _recording = false;

void main(List<String> args) {
  app.main(args);
  unawaited(_probe());
}

Future<void> _wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

Future<void> _probe() async {
  await _wait(int.parse(Platform.environment['PROBE_START'] ?? '25000'));
  SchedulerBinding.instance.addTimingsCallback((timings) {
    if (_recording) _frames.addAll(timings);
  });
  final view = PlatformDispatcher.instance.views.first;
  final size = view.physicalSize / view.devicePixelRatio;
  final position = Offset(size.width * .45, size.height * .6);
  final binding = GestureBinding.instance;
  binding.handlePointerEvent(
      PointerAddedEvent(device: 77, position: position));
  binding.handlePointerEvent(
      PointerHoverEvent(device: 77, position: position));
  stdout.writeln('PROBE fenêtre ${size.width} × ${size.height}, écran ${view.display.refreshRate} Hz');

  Future<void> pass(String name, double step, int every, int count) async {
    _frames.clear();
    _recording = true;
    for (var i = 0; i < count; i++) {
      binding.handlePointerEvent(PointerScrollEvent(
          device: 77, position: position, scrollDelta: Offset(0, step)));
      await _wait(every);
    }
    await _wait(1200);
    _recording = false;
    _report(name);
  }

  await pass('molette bas 1', 100, 70, 70);
  await pass('molette haut 1', -100, 70, 70);
  await pass('molette bas 2', 100, 70, 70);
  await pass('molette haut 2', -100, 70, 70);
  // Le clic molette de Hyprland : beaucoup de petits pas.
  await pass('continu bas', 12, 8, 600);
  await pass('continu haut', -12, 8, 600);
  exit(0);
}

void _report(String name) {
  double ms(Duration d) => d.inMicroseconds / 1000;
  String line(List<double> values) {
    values.sort();
    double at(double p) => values[((values.length - 1) * p).round()];
    return '${at(.5).toStringAsFixed(1)}/${at(.9).toStringAsFixed(1)}/'
        '${at(.99).toStringAsFixed(1)}/${values.last.toStringAsFixed(1)}';
  }

  final gaps = <double>[
    for (var i = 1; i < _frames.length; i++)
      (_frames[i].timestampInMicroseconds(FramePhase.rasterFinish) -
              _frames[i - 1].timestampInMicroseconds(FramePhase.rasterFinish)) /
          1000
  ];
  final total = gaps.fold(0.0, (a, b) => a + b);
  final stalled = gaps.where((g) => g > 16.7).length;
  stdout.writeln('PROBE $name : ${_frames.length} images, '
      '${(_frames.length / total * 1000).round()} par s ; '
      'construction ${line([for (final f in _frames) ms(f.buildDuration)])} ; '
      'rendu ${line([for (final f in _frames) ms(f.rasterDuration)])} ; '
      'écart ${line(gaps)} ; $stalled écarts > 16,7 ms');
}
