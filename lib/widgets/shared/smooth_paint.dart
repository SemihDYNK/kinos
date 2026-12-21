import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'package:kinos/theme/app_theme.dart';

/// Lisse les tracés de [child] : il est dessiné plus grand que l'écran, puis
/// réduit. Impeller sur OpenGL (Linux) ne lisse pas les tracés libres ; un arc
/// y sort en escalier. Pour de petits dessins seulement, sans calque à eux
/// (ni `RepaintBoundary`, ni flou).
class SmoothPaint extends SingleChildRenderObjectWidget {
  const SmoothPaint({required Widget super.child, super.key});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSmoothPaint(_scale(context));

  @override
  void updateRenderObject(
          BuildContext context, covariant RenderObject renderObject) =>
      (renderObject as _RenderSmoothPaint).scale = _scale(context);

  static double _scale(BuildContext context) =>
      (MediaQuery.maybeDevicePixelRatioOf(context) ?? 1) *
      AppPlayerStyle.glyphSupersample;
}

class _RenderSmoothPaint extends RenderProxyBox {
  _RenderSmoothPaint(this._scale);

  double _scale;
  set scale(double value) {
    if (value == _scale) return;
    _scale = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null || size.isEmpty) return;
    // Un trait peut dépasser un peu du cadre.
    final area =
        (Offset.zero & size).inflate(size.width * AppPlayerStyle.glyphBleed);
    final layer = OffsetLayer();
    final large = _Recorder(layer, area);
    super.paint(large, Offset.zero);
    large.finish();
    final image = layer.toImageSync(area, pixelRatio: _scale);
    layer.dispose();
    context.canvas.drawImageRect(
      image,
      Offset.zero & area.size * _scale,
      area.shift(offset),
      Paint()..filterQuality = FilterQuality.low,
    );
    image.dispose();
  }
}

class _Recorder extends PaintingContext {
  _Recorder(super.containerLayer, super.estimatedBounds);

  void finish() => stopRecordingIfNeeded();
}
