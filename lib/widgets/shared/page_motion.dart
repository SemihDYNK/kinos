import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:kinos/theme/app_theme.dart';

Route<T> mediaPageRoute<T>(
    BuildContext context, Widget child, AutoRoutePage<T> page) {
  final enabled = AppMotion.enabled(context);
  return PageRouteBuilder<T>(
      settings: page,
      maintainState: page.maintainState,
      fullscreenDialog: page.fullscreenDialog,
      transitionDuration: enabled ? AppDurations.pageSwap : Duration.zero,
      reverseTransitionDuration:
          enabled ? AppDurations.pageSwap : Duration.zero,
      pageBuilder: (_, __, ___) => child,
      transitionsBuilder: mediaRouteTransition);
}

Route<T> catalogPageRoute<T>(
        BuildContext context, Widget child, AutoRoutePage<T> page) =>
    PageRouteBuilder<T>(
        settings: page,
        maintainState: page.maintainState,
        transitionDuration:
            AppMotion.enabled(context) ? AppDurations.pageSwap : Duration.zero,
        reverseTransitionDuration:
            AppMotion.enabled(context) ? AppDurations.pageSwap : Duration.zero,
        pageBuilder: (_, __, ___) => child,
        transitionsBuilder: catalogRouteTransition);

/// Une fiche : elle monte, la page d'avant s'efface d'abord. Les images et
/// titres partagés (jaquette, carrousel) volent par-dessus ([MediaArtwork]).
Widget mediaRouteTransition(BuildContext context, Animation<double> animation,
    Animation<double> secondaryAnimation, Widget child) {
  if (!AppMotion.enabled(context)) {
    return HeroMode(enabled: false, child: child);
  }
  return pageSwapTransition(animation, secondaryAnimation, child,
      axis: Axis.vertical);
}

/// Une page du catalogue (bibliothèque, réglages, statistiques…) : elle
/// arrive de côté, la page d'avant s'efface d'abord vers l'autre côté.
Widget catalogRouteTransition(BuildContext context, Animation<double> animation,
    Animation<double> secondaryAnimation, Widget child) {
  if (!AppMotion.enabled(context)) return child;
  return pageSwapTransition(animation, secondaryAnimation, child,
      axis: Axis.horizontal);
}

/// La part d'un changement de page où l'ancienne sort seule.
const _exitShare = 140 / 380;

/// Le changement de page de Kinos : jamais deux pages superposées.
/// L'ancienne s'efface vite en glissant (sa [secondaryAnimation]), puis la
/// nouvelle entre en décélérant ([animation]) ; au retour, l'inverse, dans
/// les mêmes temps.
Widget pageSwapTransition(Animation<double> animation,
    Animation<double> secondaryAnimation, Widget child,
    {required Axis axis}) {
  // Entrée : après la sortie de l'autre page. Au retour, cette page sort
  // à son tour la première, aussi vite.
  final enter = CurvedAnimation(
      parent: animation,
      curve: const Interval(_exitShare, 1, curve: AppMotion.enterCurve),
      reverseCurve:
          const Interval(1 - _exitShare, 1, curve: AppMotion.exitCurve));
  // Recouverte : elle sort d'abord ; découverte, elle revient après la
  // sortie de celle qui part.
  final cover = CurvedAnimation(
      parent: secondaryAnimation,
      curve: const Interval(0, _exitShare, curve: AppMotion.exitCurve),
      reverseCurve:
          const Interval(0, 1 - _exitShare, curve: AppMotion.enterCurve));
  Offset along(double pixels) =>
      axis == Axis.horizontal ? Offset(pixels, 0) : Offset(0, pixels);
  return AnimatedBuilder(
    animation: Listenable.merge([enter, cover]),
    child: child,
    builder: (context, child) {
      final coverValue = secondaryAnimation.status == AnimationStatus.dismissed
          ? 0.0
          : cover.value;
      final opacity = (enter.value * (1 - coverValue)).clamp(0.0, 1.0);
      final offset = along(AppMotion.pageSlide * (1 - enter.value)) +
          along(-AppMotion.pageSlide * coverValue);
      return IgnorePointer(
        ignoring: coverValue > 0 && coverValue < 1,
        // Un fondu (et non un `Opacity`) : rien d'autre dans l'arbre de la
        // page une fois arrivée.
        child: FadeTransition(
          opacity: AlwaysStoppedAnimation(opacity),
          child: Transform.translate(offset: offset, child: child),
        ),
      );
    },
  );
}

/// Le même changement de page pour les pages sans transition propre (celles
/// que Flutter faisait zoomer en fondu, l'ancienne visible sous la
/// nouvelle).
class KinosPageTransitionsBuilder extends PageTransitionsBuilder {
  const KinosPageTransitionsBuilder();

  @override
  Duration get transitionDuration => AppDurations.pageSwap;

  @override
  Duration get reverseTransitionDuration => AppDurations.pageSwap;

  @override
  Widget buildTransitions<T>(
      PageRoute<T> route,
      BuildContext context,
      Animation<double> animation,
      Animation<double> secondaryAnimation,
      Widget child) {
    if (!AppMotion.enabled(context)) return child;
    return pageSwapTransition(animation, secondaryAnimation, child,
        axis: Axis.horizontal);
  }
}

class CatalogPageMotion extends StatefulWidget {
  const CatalogPageMotion(
      {required this.index, required this.child, super.key});
  final int index;
  final Widget child;
  @override
  State<CatalogPageMotion> createState() => _CatalogPageMotionState();
}

class _CatalogPageMotionState extends State<CatalogPageMotion>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
      vsync: this, duration: AppDurations.pageTransition, value: 1);
  double _direction = 1;
  @override
  void didUpdateWidget(CatalogPageMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _direction = widget.index > oldWidget.index ? 1 : -1;
      if (AppMotion.enabled(context)) {
        _controller.forward(
            from: _controller.isAnimating ? _controller.value : 0);
      } else {
        _controller.value = 1;
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!AppMotion.enabled(context)) _controller.value = 1;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final progress = AppMotion.easeOut.transform(_controller.value);
        return Opacity(
            key: const ValueKey('catalog-page-opacity'),
            opacity: progress,
            child: Transform.translate(
                offset: Offset((1 - progress) * AppSpacing.lg * _direction, 0),
                child: child));
      });
}

/// Un bloc qui entre en cascade avec sa page : il monte et apparaît un peu
/// après l'arrivée de la page, d'autant plus tard que [step] est grand.
/// Hors d'une transition (page déjà là), il est simplement affiché.
class RouteEntrance extends StatelessWidget {
  const RouteEntrance({required this.step, required this.child, super.key});
  final int step;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context)?.animation;
    if (route == null || !AppMotion.enabled(context)) return child;
    final start = (_exitShare + step * AppMotion.cascadeStep).clamp(0.0, .9);
    final progress = CurvedAnimation(
        parent: route,
        curve: Interval(start, (start + .45).clamp(0.0, 1.0),
            curve: AppMotion.enterCurve));
    return AnimatedBuilder(
      animation: progress,
      child: child,
      builder: (context, child) => FadeTransition(
        opacity: AlwaysStoppedAnimation(progress.value),
        child: Transform.translate(
            offset: Offset(0, AppMotion.cascadeRise * (1 - progress.value)),
            child: child),
      ),
    );
  }
}
