import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Atom (v0.49.89): like `FittedBox(fit: BoxFit.scaleDown)`, but the
/// scale snaps DOWN to a multiple of [step]. Every piece of a HUD that has
/// to shrink lands on the same few scales, so the screen keeps a handful
/// of text sizes (R3) instead of one per piece.
class DsStepFit extends SingleChildRenderObjectWidget {
  const DsStepFit({
    super.key,
    this.alignment = Alignment.center,
    this.step = 0.125,
    super.child,
  });

  final Alignment alignment;
  final double step;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderDsStepFit(alignment, step);

  @override
  void updateRenderObject(BuildContext context, RenderDsStepFit renderObject) =>
      renderObject
    ..alignment = alignment
    ..step = step;
}

/// Render object of [DsStepFit].
class RenderDsStepFit extends RenderProxyBox {
  RenderDsStepFit(this._alignment, this._step);

  Alignment _alignment;
  double _step;
  double _scale = 1;
  Offset _offset = Offset.zero;

  set alignment(Alignment v) {
    if (v == _alignment) return;
    _alignment = v;
    markNeedsLayout();
  }

  set step(double v) {
    if (v == _step) return;
    _step = v;
    markNeedsLayout();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final c = child;
    if (c == null) return constraints.smallest;
    final s = c.getDryLayout(const BoxConstraints());
    return constraints.constrain(s * _scaleFor(s, constraints));
  }

  double _scaleFor(Size s, BoxConstraints c) {
    var k = 1.0;
    if (s.width > 0 && c.maxWidth < s.width) k = c.maxWidth / s.width;
    if (s.height > 0 && c.maxHeight < s.height * k) k = c.maxHeight / s.height;
    if (k >= 1) return 1;
    final snapped = (k / _step).floor() * _step;
    return snapped > 0 ? snapped : k;
  }

  @override
  void performLayout() {
    final c = child;
    if (c == null) {
      size = constraints.smallest;
      return;
    }
    c.layout(const BoxConstraints(), parentUsesSize: true);
    _scale = _scaleFor(c.size, constraints);
    size = constraints.constrain(c.size * _scale);
    _offset = _alignment.alongOffset(size - c.size * _scale as Offset);
  }

  Matrix4 get _transform => Matrix4.identity()
    ..translateByDouble(_offset.dx, _offset.dy, 0, 1)
    ..scaleByDouble(_scale, _scale, 1, 1);

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = child;
    if (c == null) return;
    layer = context.pushTransform(needsCompositing, offset, _transform,
        (ctx, o) => ctx.paintChild(c, o),
        oldLayer: layer is TransformLayer ? layer as TransformLayer : null);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
          transform: _transform,
          position: position,
          hitTest: (r, p) => child?.hitTest(r, position: p) ?? false);

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(_transform);
}
