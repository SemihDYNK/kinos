import 'package:flutter/material.dart';
import 'package:kinos/theme/app_theme.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

class AnimatedFadeSize extends ConsumerWidget {
  final Duration duration;
  final Widget child;
  final Alignment alignment;
  const AnimatedFadeSize({
    this.duration = AppDurations.fadeSizeSwap,
    required this.child,
    this.alignment = Alignment.center,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AnimatedSize(
      duration: duration,
      alignment: alignment,
      curve: Curves.easeInOutCubic,
      // Une étape remplace l'autre sans se superposer : l'ancienne sort,
      // puis la nouvelle entre, pendant que la taille s'ajuste.
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: AppMotion.swapIn,
        switchOutCurve: AppMotion.swapOut,
        child: child,
      ),
    );
  }
}
