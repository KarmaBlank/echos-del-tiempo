import 'dart:math' as math;
import 'dart:ui';

/// Camera culling shared by the map layers (exploration.md
/// § "Rendimiento"): what lies outside the visible world rect is neither
/// drawn nor animated. Only the drawing is skipped; positions still come
/// from the same game rules, so game state never depends on the camera.
///
/// [view] is the visible world rect in world px; a null view means "no
/// culling" (everything is visible), so callers without a camera keep
/// drawing everything.
class ViewCull {
  ViewCull._();

  /// Tile size in world px.
  static const double tile = 16.0;

  /// Inclusive tile range covered by [view] on a [width] x [height] map,
  /// grown by [margin] tiles and clamped to the map.
  static ({int x0, int y0, int x1, int y1}) tileRange(
      Rect view, int width, int height,
      {int margin = 1, double ts = tile}) {
    return (
      x0: math.max(0, (view.left / ts).floor() - margin),
      y0: math.max(0, (view.top / ts).floor() - margin),
      x1: math.min(width - 1, (view.right / ts).floor() + margin),
      y1: math.min(height - 1, (view.bottom / ts).floor() + margin),
    );
  }

  /// Whether the world px rect [r] touches [view] grown by [margin] px.
  static bool rect(Rect? view, Rect r, {double margin = 0}) =>
      view == null || view.inflate(margin).overlaps(r);

  /// Whether the world px point ([x], [y]) lies in [view] grown by
  /// [margin] px (sprites and labels hang around their anchor).
  static bool point(Rect? view, double x, double y, {double margin = 48}) =>
      view == null ||
      (x >= view.left - margin &&
          x <= view.right + margin &&
          y >= view.top - margin &&
          y <= view.bottom + margin);

  /// Whether the [w] x [h] tile block at tile ([x], [y]) touches [view]
  /// grown by [margin] tiles.
  static bool tiles(Rect? view, num x, num y, num w, num h,
          {int margin = 2, double ts = tile}) =>
      view == null ||
      rect(view, Rect.fromLTWH(x * ts, y * ts, w * ts, h * ts),
          margin: margin * ts);
}
