import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'package:kinos/theme/app_theme.dart';
import 'package:kinos/widgets/shared/halo_image.dart';
import 'package:kinos/theme/light_mode.dart';

/// Peint la lumière des affiches ([PosterHalo]) derrière toute une rangée,
/// titre compris. À poser autour de la rangée, jamais dans son défilement :
/// un défilement découpe ce qui le dépasse, et la couleur serait tranchée net
/// au bord. Aucune couleur diffuse ne doit être coupée dans Kinos.
class HaloLayer extends StatefulWidget {
  const HaloLayer({required Widget this.child, super.key}) : sliver = null;

  /// La même couche pour une rangée ou une grille en sliver.
  const HaloLayer.sliver({required Widget this.sliver, super.key})
      : child = null;

  final Widget? child;
  final Widget? sliver;

  @override
  State<HaloLayer> createState() => _HaloLayerState();
}

class _HaloLayerState extends State<HaloLayer> {
  final _lights = _Lights();

  @override
  void dispose() {
    _lights.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _HaloScope(
        lights: _lights,
        // La rangée défile : la lumière suit sa tuile.
        child: NotificationListener<ScrollNotification>(
          onNotification: (_) {
            _lights.moved();
            return false;
          },
          child: widget.sliver == null
              ? _BoxLayer(lights: _lights, child: widget.child)
              : _SliverLayer(lights: _lights, child: widget.sliver),
        ),
      );
}

class _HaloScope extends InheritedWidget {
  const _HaloScope({required this.lights, required super.child});
  final _Lights lights;

  @override
  bool updateShouldNotify(_HaloScope oldWidget) => lights != oldWidget.lights;
}

/// Les affiches allumées d'une couche : une, plus celles qui s'éteignent.
class _Lights extends ChangeNotifier {
  final _lit = <_PosterHaloState>{};

  void add(_PosterHaloState light) {
    if (_lit.add(light)) notifyListeners();
  }

  void remove(_PosterHaloState light) {
    if (_lit.remove(light)) notifyListeners();
  }

  void moved() {
    if (_lit.isNotEmpty) notifyListeners();
  }

  void paint(RenderObject layer, Canvas canvas, Offset offset) {
    for (final light in _lit) {
      final image = light._image;
      final box = light.context.findRenderObject();
      if (image == null || box is! RenderBox || !box.attached || !box.hasSize) {
        continue;
      }
      final whole = MatrixUtils.transformRect(
          box.getTransformTo(layer), Offset.zero & box.size);
      final rect = _visible(layer, box, whole);
      if (rect.width <= 0) continue;
      canvas.drawImageRect(
          image,
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
          // Elle sort de derrière l'affiche en s'allumant.
          rect
              .inflate(AppHalo.reach *
                  light.widget.spread *
                  ui.lerpDouble(AppHalo.startReach, 1, light.level)!)
              .shift(offset),
          Paint()
            ..filterQuality = FilterQuality.medium
            ..color = Color.fromRGBO(
                0,
                0,
                0,
                AppHalo.opacity *
                    light.level *
                    (rect.width / whole.width).clamp(0.0, 1.0)));
    }
  }

  /// Une tuile à moitié sortie de sa rangée n'éclaire que depuis sa partie
  /// visible.
  static Rect _visible(RenderObject layer, RenderBox box, Rect rect) {
    RenderObject? node = box.parent;
    while (node != null && node != layer) {
      if (node is RenderBox &&
          node is RenderAbstractViewport &&
          _scrollsSideways(node)) {
        final row = MatrixUtils.transformRect(
                node.getTransformTo(layer), Offset.zero & node.size)
            .deflate(AppMotion.posterLiftRoom);
        return Rect.fromLTRB(rect.left.clamp(row.left, row.right), rect.top,
            rect.right.clamp(row.left, row.right), rect.bottom);
      }
      node = node.parent;
    }
    return rect;
  }

  static bool _scrollsSideways(RenderBox viewport) => switch (viewport) {
        RenderViewportBase(:final axis) => axis == Axis.horizontal,
        // SingleChildScrollView : son rendu est privé, sa direction se lit à
        // ce qu'il laisse déborder.
        RenderObjectWithChildMixin<RenderBox>(child: final RenderBox child) =>
          child.size.width > viewport.size.width,
        _ => false,
      };
}

class _BoxLayer extends SingleChildRenderObjectWidget {
  const _BoxLayer({required this.lights, super.child});
  final _Lights lights;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBoxLayer(lights);
}

class _RenderBoxLayer extends RenderProxyBox with _PaintsLights {
  _RenderBoxLayer(this.lights);
  @override
  final _Lights lights;
}

class _SliverLayer extends SingleChildRenderObjectWidget {
  const _SliverLayer({required this.lights, super.child});
  final _Lights lights;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSliverLayer(lights);
}

class _RenderSliverLayer extends RenderProxySliver with _PaintsLights {
  _RenderSliverLayer(this.lights);
  @override
  final _Lights lights;
}

mixin _PaintsLights on RenderObject {
  _Lights get lights;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    lights.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    lights.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    lights.paint(this, context.canvas, offset);
    super.paint(context, offset);
  }
}

/// Dit à l'affiche d'une tuile si la tuile est survolée ou focalisée. Posé par
/// [FocusRing] et `FocusButton` avec `posterMotion`.
class PosterActive extends InheritedWidget {
  const PosterActive({required this.active, required super.child, super.key});
  final bool active;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PosterActive>()?.active ??
      false;

  @override
  bool updateShouldNotify(PosterActive oldWidget) => active != oldWidget.active;
}

/// L'affiche d'une tuile. Survolée ou focalisée ([PosterActive]), elle diffuse
/// ses couleurs autour d'elle, peintes par la couche la plus proche
/// ([HaloLayer]). La page, elle, ne change jamais de couleur. Sans couche ou
/// sans image lisible, rien ne se passe.
class PosterHalo extends StatefulWidget {
  const PosterHalo(
      {required this.poster, required this.child, this.spread = 1, super.key});
  final ImageProvider? poster;

  /// La part de la portée normale ([AppHalo.reach]) que garde la lumière.
  final double spread;
  final Widget child;

  @override
  State<PosterHalo> createState() => _PosterHaloState();
}

class _PosterHaloState extends State<PosterHalo>
    with SingleTickerProviderStateMixin {
  AnimationController? _fade;
  _Lights? _layer;
  ui.Image? _image;
  bool _active = false;

  double get level => AppHalo.curve.transform(_fade?.value ?? 0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final layer =
        context.dependOnInheritedWidgetOfExactType<_HaloScope>()?.lights;
    if (layer != _layer) {
      _layer?.remove(this);
      _layer = layer;
    }
    final active = PosterActive.of(context);
    if (active == _active) return;
    _active = active;
    active ? _light() : _off();
  }

  @override
  void didUpdateWidget(PosterHalo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.poster == oldWidget.poster) return;
    _image?.dispose();
    _image = null;
    _layer?.remove(this);
    _fade?.value = 0;
    if (_active) _light();
  }

  Future<void> _light() async {
    final poster = widget.poster;
    if (poster == null || _layer == null) return;
    // Mode léger : l'affiche ne diffuse rien.
    if (LightModeScope.of(context).calmImages) return;
    if (_image == null) {
      // La taille se lit une fois la tuile posée.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_active || widget.poster != poster) return;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      final image = await haloImageOf(poster, box.size, spread: widget.spread);
      // Arrivée trop tard : la souris est déjà ailleurs.
      if (!mounted || !_active || widget.poster != poster || _image != null) {
        image?.dispose();
        return;
      }
      if (image == null) return;
      _image = image;
    }
    final fade = _fade ??= AnimationController(
        vsync: this, duration: AppHalo.fadeIn, reverseDuration: AppHalo.fadeOut)
      ..addListener(() => _layer?.moved())
      ..addStatusListener((status) {
        if (status == AnimationStatus.dismissed) _layer?.remove(this);
      });
    _layer?.add(this);
    if (AppMotion.enabled(context)) {
      unawaited(fade.forward());
    } else {
      fade.value = 1;
    }
  }

  void _off() {
    final fade = _fade;
    if (fade == null) return;
    if (AppMotion.enabled(context)) {
      unawaited(fade.reverse());
    } else {
      fade.value = 0;
    }
  }

  @override
  void dispose() {
    // La couche peut être en train de se démonter avec la tuile : elle se
    // repeint à l'image suivante.
    final layer = _layer;
    if (layer != null && layer._lit.remove(this)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => layer.moved());
    }
    _fade?.dispose();
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
