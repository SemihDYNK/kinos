import 'dart:async';

import 'package:kinos/theme/app_theme.dart';

/// Sépare un clic d'un double clic sur l'image : le premier appui attend un
/// instant, et un second dans ce délai prend sa place. Un double clic ne met
/// donc plus en pause avant de passer en plein écran.
///
/// L'appui suffit (pas besoin de relâcher sans bouger) : un clic qui glisse
/// un peu compte quand même.
class PointerClicks {
  PointerClicks({required this.onClick, required this.onDoubleClick});
  final void Function() onClick;
  final void Function() onDoubleClick;
  Timer? _pending;

  void press() {
    if (_pending?.isActive ?? false) {
      _pending!.cancel();
      onDoubleClick();
      return;
    }
    _pending = Timer(AppDurations.doubleClick, onClick);
  }

  void dispose() => _pending?.cancel();
}
