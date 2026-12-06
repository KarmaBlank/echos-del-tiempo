import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../../app/design/ds_tokens.dart';
import '../../../../game_engine/models/trade_events.dart';

/// World objects of the trade events (docs/specs/trade_events.md § 17):
/// the mother vein, the rubble and the pests stand on their tile with an
/// HP bar above; the legendary fish is a shadow under the water. Pure
/// drawing: the sprites come from the manifest (`vida_tev_*`).
abstract final class TradeEventLayer {
  static const _ts = 16.0;

  /// Manifest id (without `vida_`) of [e]'s world sprite, or `null`.
  static String? spriteOf(TradeEvent e) => switch (e.kind) {
        TradeEventKind.vein => 'tev_vein_${e.phase.clamp(0, 2)}',
        TradeEventKind.collapse => 'tev_rubble',
        TradeEventKind.pest => 'tev_pest',
        TradeEventKind.legend => 'tev_legend_shadow',
        _ => null,
      };

  /// [img] standing on tile ([tx], [ty]) (feet on the tile's bottom),
  /// with the HP bar of [e] above it. [t] (ms) bobs the pests.
  static void drawObject(
      Canvas c, ui.Image? img, TradeEvent e, int tx, int ty, double t) {
    final cx = (tx + 0.5) * _ts, bottom = (ty + 1) * _ts;
    final w = img?.width.toDouble() ?? _ts, h = img?.height.toDouble() ?? _ts;
    final bob = e.kind == TradeEventKind.pest
        ? (((t / 160).floor() % 2) == 0 ? 0.0 : -1.0)
        : 0.0;
    final dst = Rect.fromLTWH(cx - w / 2, bottom - h + bob, w, h);
    if (img != null) {
      c.drawImageRect(img, Rect.fromLTWH(0, 0, w, h), dst,
          Paint()..filterQuality = FilterQuality.none);
    }
    if (e.maxHp > 0) hpBar(c, cx, dst.top - 4, e.hp / e.maxHp);
  }

  /// The fair stall (32 × 32) standing on tile ([tx], [ty]).
  static void drawStall(Canvas c, ui.Image? img, int tx, int ty) {
    if (img == null) return;
    final w = img.width.toDouble(), h = img.height.toDouble();
    c.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, w, h),
        Rect.fromLTWH((tx + 0.5) * _ts - w / 2, (ty + 1) * _ts - h, w, h),
        Paint()..filterQuality = FilterQuality.none);
  }

  /// A 24 × 3 HP bar centred at ([cx], [top]): opaque plate, 1 px border,
  /// fill in the key role colour.
  static void hpBar(Canvas c, double cx, double top, double frac) {
    const w = 24.0, h = 3.0;
    final r = Rect.fromLTWH(cx - w / 2, top, w, h);
    c.drawRect(r.inflate(1), Paint()..color = DsColors.background);
    c.drawRect(
        Rect.fromLTWH(r.left, r.top, w * frac.clamp(0.0, 1.0), h),
        Paint()..color = DsColors.textKey);
    c.drawRect(
        r.inflate(1),
        Paint()
          ..color = DsColors.border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
  }

  /// The legendary fish: a dark shadow gliding in a slow loop around
  /// tile ([tx], [ty]) under the water.
  static void drawShadow(Canvas c, ui.Image? img, int tx, int ty, double t) {
    final a = t / 2600;
    final cx = (tx + 0.5) * _ts + 20 * math.cos(a), cy = (ty + 0.5) * _ts + 10 * math.sin(a);
    if (img == null) {
      c.drawOval(Rect.fromCenter(center: Offset(cx, cy), width: 26, height: 10),
          Paint()..color = const Color(0x66000000));
      return;
    }
    final w = img.width.toDouble(), h = img.height.toDouble();
    c.save();
    c.translate(cx, cy);
    if (math.sin(a) < 0) c.scale(-1, 1);
    c.drawImageRect(img, Rect.fromLTWH(0, 0, w, h),
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        Paint()..color = const Color(0xB0FFFFFF));
    c.restore();
  }
}
