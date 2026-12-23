import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// Le défilement de toute l'app : chaque cran de molette glisse au lieu de
/// sauter d'un coup, ce que Flutter ne fait pas de lui-même.
class SmoothScrollBehavior extends MaterialScrollBehavior {
  const SmoothScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
          BuildContext context, Widget child, ScrollableDetails details) =>
      _smooth(context, super.buildOverscrollIndicator(context, child, details));

  // Un champ de texte se passe de l'indicateur ci-dessus : il passe par ici.
  @override
  Widget buildScrollbar(
          BuildContext context, Widget child, ScrollableDetails details) =>
      _smooth(context, super.buildScrollbar(context, child, details));

  /// [context] est celui du [Scrollable] lui-même.
  Widget _smooth(BuildContext context, Widget child) {
    if (context is! StatefulElement) return child;
    final state = context.state;
    return state is ScrollableState
        ? SmoothWheel(scrollable: state, child: child)
        : child;
  }
}

/// Position d'un glissement vers sa cible, sans à-coup : un ressort amorti qui
/// garde sa vitesse quand un nouveau cran repousse la cible.
class WheelGlide {
  WheelGlide(this.position);

  /// Plus elle est haute, plus la page suit la molette de près : 95 % du
  /// chemin en 0,17 s.
  static const stiffness = 28.0;

  double position;
  double velocity = 0;
  late double target = position;

  bool get settled => (target - position).abs() < 0.5 && velocity.abs() < 20;

  /// Exact quelle que soit la durée [dt], en secondes : la même course à 60
  /// comme à 240 images par seconde.
  void advance(double dt) {
    final offset = position - target;
    final drive = velocity + stiffness * offset;
    final decay = exp(-stiffness * dt);
    position = target + (offset + drive * dt) * decay;
    velocity = (velocity - stiffness * drive * dt) * decay;
  }
}

class SmoothWheel extends StatefulWidget {
  const SmoothWheel({required this.scrollable, required this.child, super.key});

  final ScrollableState scrollable;
  final Widget child;

  @override
  State<SmoothWheel> createState() => _SmoothWheelState();
}

class _SmoothWheelState extends State<SmoothWheel>
    with SingleTickerProviderStateMixin {
  /// La liste la plus profonde sous le pointeur qui peut encore défiler. Les
  /// listes reçoivent l'événement de la page vers la rangée : la dernière à se
  /// proposer l'emporte.
  static _SmoothWheelState? _candidate;
  static PointerSignalEvent? _candidateFor;

  late final Ticker _ticker = createTicker(_tick);
  WheelGlide? _glide;
  Duration _lastTick = Duration.zero;

  ScrollPosition get _position => widget.scrollable.position;

  double _clamp(double pixels) => pixels.clamp(
      _position.minScrollExtent,
      max(_position.minScrollExtent, _position.maxScrollExtent));

  /// Le même calcul que [Scrollable], Maj comprise.
  double _deltaOf(PointerScrollEvent event) {
    final direction = widget.scrollable.axisDirection;
    final flip = event.kind == PointerDeviceKind.mouse &&
        HardwareKeyboard.instance.logicalKeysPressed.any(
            ScrollConfiguration.of(context).pointerAxisModifiers.contains);
    final horizontal =
        (axisDirectionToAxis(direction) == Axis.horizontal) != flip;
    final delta = horizontal ? event.scrollDelta.dx : event.scrollDelta.dy;
    return axisDirectionIsReversed(direction) ? -delta : delta;
  }

  /// D'où part [delta] : de la cible en cours, sauf en sens inverse, où la page
  /// repart tout de suite de là où elle est.
  double _targetFor(double delta) {
    final glide = _glide;
    final from =
        glide != null && (glide.target - glide.position) * delta >= 0
            ? glide.target
            : _position.pixels;
    return _clamp(from + delta);
  }

  void _onSignal(PointerSignalEvent event) {
    if (event is PointerScrollInertiaCancelEvent) return _stop();
    if (event is! PointerScrollEvent) return;
    final position = _position;
    if (!position.hasPixels ||
        !position.hasContentDimensions ||
        !position.physics.shouldAcceptUserOffset(position)) {
      return;
    }
    final delta = _deltaOf(event);
    if (delta == 0 || _targetFor(delta) == position.pixels) return;
    final original = event.original ?? event;
    _candidate = this;
    if (identical(_candidateFor, original)) return;
    _candidateFor = original as PointerSignalEvent;
    GestureBinding.instance.pointerSignalResolver.register(event, _resolve);
  }

  static void _resolve(PointerSignalEvent event) {
    final candidate = _candidate;
    _candidate = null;
    _candidateFor = null;
    if (event is PointerScrollEvent) candidate?._scroll(event);
  }

  void _scroll(PointerScrollEvent event) {
    if (!mounted) return;
    final delta = _deltaOf(event);
    event.respond(allowPlatformDefault: false);
    // Un pavé tactile est déjà continu ; et sans animations, la page saute.
    if (event.kind != PointerDeviceKind.mouse ||
        _position is! ScrollPositionWithSingleContext ||
        MediaQuery.maybeDisableAnimationsOf(context) == true) {
      _stop();
      _position.pointerScroll(delta);
      return;
    }
    final target = _targetFor(delta);
    final glide = _glide ??= WheelGlide(_position.pixels);
    if ((target - glide.position) * glide.velocity < 0) glide.velocity = 0;
    glide.target = target;
    if (!_ticker.isActive) {
      // Arrête un défilement en cours (clavier, flèches de rangée).
      if (_position.isScrollingNotifier.value) _position.pointerScroll(0);
      _lastTick = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final glide = _glide;
    // Autre chose fait défiler la page : la molette lui laisse la main.
    if (glide == null || _position.isScrollingNotifier.value) return _stop();
    final dt = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    if (dt <= 0) return;

    // La mise en page a pu décaler la liste ou changer sa longueur.
    final shift = _position.pixels - glide.position;
    glide
      ..position += shift
      ..target = _clamp(glide.target + shift)
      ..advance(dt);
    if (glide.settled) glide.position = glide.target;
    final settled = glide.position == glide.target;
    glide.position = _clamp(glide.position);
    var delta = glide.position - _position.pixels;
    // Un bout s'atteint exactement, sans reste d'arrondi : au-delà, la page
    // s'arrête d'elle-même.
    if (glide.position - _position.minScrollExtent < 0.01 ||
        _position.maxScrollExtent - glide.position < 0.01) {
      delta += delta.sign;
    }
    if (delta != 0) _position.pointerScroll(delta);
    if (settled) _stop();
  }

  void _stop() {
    _ticker.stop();
    _glide = null;
  }

  @override
  void dispose() {
    if (_candidate == this) _candidate = null;
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _SignalCapture(onSignal: _onSignal, child: widget.child);
}

/// Reçoit la molette avant ce qu'il contient, contrairement à [Listener] : le
/// premier inscrit gagne, et [Scrollable] s'inscrit lui-même.
class _SignalCapture extends SingleChildRenderObjectWidget {
  const _SignalCapture({required this.onSignal, super.child});
  final ValueChanged<PointerSignalEvent> onSignal;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSignalCapture(onSignal);

  @override
  void updateRenderObject(
          BuildContext context, _RenderSignalCapture renderObject) =>
      renderObject.onSignal = onSignal;
}

class _RenderSignalCapture extends RenderProxyBox {
  _RenderSignalCapture(this.onSignal);
  ValueChanged<PointerSignalEvent> onSignal;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    result.add(BoxHitTestEntry(this, position));
    return hitTestChildren(result, position: position);
  }

  @override
  void handleEvent(PointerEvent event, BoxHitTestEntry entry) {
    if (event is PointerSignalEvent) onSignal(event);
  }
}
