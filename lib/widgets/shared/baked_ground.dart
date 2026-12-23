import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Un fond flou et opaque, peint une fois en petit puis étiré : sa couche et
/// ses grandes taches ne se recalculent plus à chaque image du défilement.
/// Réservé aux dégradés larges, où rien de net ne se perd.
class BakedGround extends LeafRenderObjectWidget {
  const BakedGround({required this.painter, super.key});
  final CustomPainter painter;

  /// Un pixel gardé pour autant de pixels affichés, dans chaque sens.
  static const reduction = 8.0;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBakedGround(painter);

  @override
  void updateRenderObject(
          BuildContext context, covariant RenderObject renderObject) =>
      (renderObject as _RenderBakedGround).painter = painter;
}

class _RenderBakedGround extends RenderBox {
  _RenderBakedGround(this._painter);

  CustomPainter _painter;
  set painter(CustomPainter value) {
    final old = _painter;
    _painter = value;
    if (value.runtimeType == old.runtimeType && !value.shouldRepaint(old)) {
      return;
    }
    _forget();
    markNeedsPaint();
  }

  ui.Image? _image;
  Size? _baked;

  void _forget() {
    _image?.dispose();
    _image = null;
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  ui.Image _bake() {
    final width = math.max(1, (size.width / BakedGround.reduction).ceil());
    final height = math.max(1, (size.height / BakedGround.reduction).ceil());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(width / size.width, height / size.height);
    _painter.paint(canvas, size);
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(width, height);
    } finally {
      picture.dispose();
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (size.isEmpty) return;
    if (_baked != size) _forget();
    final image = _image ??= _bake();
    _baked = size;
    context.canvas.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        offset & size,
        Paint()..filterQuality = FilterQuality.low);
  }

  @override
  void dispose() {
    _forget();
    super.dispose();
  }
}
