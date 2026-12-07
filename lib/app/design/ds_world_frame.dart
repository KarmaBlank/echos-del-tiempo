import 'package:material_ui/material_ui.dart';

import '../../core/settings/crt_filter.dart';
import '../theme/retro_type.dart';

/// Which bands the frame shows and how wide the side band is (the
/// `band_*` and `side_width` knobs of the layout, ui_reform.md § 6.2).
@immutable
class WorldFrameBands {
  const WorldFrameBands(
      {this.top = true,
      this.side = true,
      this.bottom = true,
      this.sideWidth = WorldFrameGeometry.baseSide});

  /// No band: the map takes the whole window.
  static const none = WorldFrameBands(top: false, side: false, bottom: false);

  final bool top, side, bottom;

  /// Base width of the side band (text at 100 %, 720p).
  final double sideWidth;

  @override
  bool operator ==(Object other) =>
      other is WorldFrameBands &&
      other.top == top &&
      other.side == side &&
      other.bottom == bottom &&
      other.sideWidth == sideWidth;

  @override
  int get hashCode => Object.hash(top, side, bottom, sideWidth);
}

/// Where the map and each band go in a window (ui_reform.md § 4.2,
/// template `WorldFrameLayout`). Pure: the screen that draws the map and
/// the HUD that draws the bands get the same rects from the same inputs.
///
/// The bands grow with the UI scale but never past their caps (R10 of
/// ui_visual_rules.md: top ≤ 4 % of the height, bottom ≤ 8 %, side
/// ≤ 12 % of the width), so the map keeps ≥ 75 % of a 16:9 window (R8).
@immutable
class WorldFrameGeometry {
  const WorldFrameGeometry._(this.window, this.map, this.top, this.side,
      this.bottom);

  /// Band sizes at text 100 %, 720p.
  static const baseTop = 24.0, baseSide = 150.0, baseBottom = 52.0;

  /// R10 caps, as fractions of the window.
  static const maxTop = 0.04, maxBottom = 0.08, maxSide = 0.12;

  /// [bands] in a [window] with the UI [scale] (`RetroType.factorOf`,
  /// never below 1).
  factory WorldFrameGeometry.of(Size window,
      {WorldFrameBands bands = const WorldFrameBands(), double scale = 1}) {
    final f = scale < 1 ? 1.0 : scale;
    double band(bool on, double base, double cap) =>
        on ? (base * f).clamp(0.0, cap).floorToDouble() : 0.0;
    final t = band(bands.top, baseTop, window.height * maxTop);
    final b = band(bands.bottom, baseBottom, window.height * maxBottom);
    final s = band(bands.side, bands.sideWidth, window.width * maxSide);
    final midH = (window.height - t - b).clamp(0.0, window.height);
    return WorldFrameGeometry._(
      window,
      Rect.fromLTWH(s, t, (window.width - s).clamp(0.0, window.width), midH),
      Rect.fromLTWH(0, 0, window.width, t),
      Rect.fromLTWH(0, t, s, midH),
      Rect.fromLTWH(0, window.height - b, window.width, b),
    );
  }

  /// The whole window is map (battle, editors, no bands).
  factory WorldFrameGeometry.full(Size window) =>
      WorldFrameGeometry.of(window, bands: WorldFrameBands.none);

  final Size window;
  final Rect map, top, side, bottom;

  /// Share of the window the map takes (R8).
  double get mapShare => window.isEmpty
      ? 1
      : map.width * map.height / (window.width * window.height);

  @override
  bool operator ==(Object other) =>
      other is WorldFrameGeometry &&
      other.window == window &&
      other.map == map &&
      other.top == top &&
      other.side == side &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(window, map, top, side, bottom);
}

/// Template (ui_reform.md § 4.2): the map in its rect and the three bands
/// around it; [overlay] goes over the map rect only (R9: short notices and
/// tooltips). Knows nothing of the game: every piece comes built.
class WorldFrameLayout extends StatelessWidget {
  const WorldFrameLayout({
    super.key,
    this.bands = const WorldFrameBands(),
    this.map,
    this.top,
    this.side,
    this.bottom,
    this.overlay,
  });

  final WorldFrameBands bands;
  final Widget? map, top, side, bottom, overlay;

  /// The geometry for [context]'s text scale in a [window].
  static WorldFrameGeometry geometryOf(
          BuildContext context, Size window, WorldFrameBands bands) =>
      WorldFrameGeometry.of(window,
          bands: bands, scale: RetroType.factorOf(context));

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final g = geometryOf(context, box.biggest, bands);
        Widget at(Rect r, Widget? w, String key) => Positioned.fromRect(
            key: ValueKey('world-frame-$key'),
            rect: r,
            child: w ?? const SizedBox.shrink());
        return Stack(children: [
          if (map != null)
            at(g.map, CrtViewportReporter(child: map), 'map'),
          if (!g.top.isEmpty) at(g.top, top, 'top'),
          if (!g.side.isEmpty) at(g.side, side, 'side'),
          if (!g.bottom.isEmpty) at(g.bottom, bottom, 'bottom'),
          if (overlay != null) at(g.map, overlay, 'overlay'),
        ]);
      });
}
