import 'package:material_ui/material_ui.dart';

import '../theme/min_hit_target.dart';
import '../theme/retro_theme.dart' show DashedRectBorder;
import '../theme/retro_type.dart';
import 'ds_components.dart';
import 'ds_tokens.dart';

/// Molecule (ui_reform.md § 4.2): one cell of the quick bar. The tool or
/// item sprite, its key number in a corner and a count; the chosen one
/// with the golden focus border; disabled grey with a dashed border and
/// the reason in its tooltip. Knows nothing of the game.
class QuickSlot extends StatelessWidget {
  const QuickSlot({
    super.key,
    required this.keyLabel,
    this.icon,
    this.count,
    this.selected = false,
    this.onPressed,
    this.tip,
    this.span = 1,
  });

  /// Cells it is wide (a seed carousel takes 2).
  final int span;

  /// Base side of the cell (text 100 %, 720p).
  static const size = 30.0;

  /// The cell side for [context]'s text scale.
  static double sizeOf(BuildContext context) => RetroType.width(context, size);

  /// `1`…`8` (or a letter).
  final String keyLabel;

  /// The sprite (`DsSpriteIcon`, `LifeIcon`); `null`: empty cell.
  final Widget? icon;

  /// `×3`, `12s`…
  final String? count;
  final bool selected;

  /// `null`: disabled (grey, dashed border).
  final VoidCallback? onPressed;

  /// What it does, or why it is off.
  final String? tip;

  @override
  Widget build(BuildContext context) {
    final s = sizeOf(context);
    final off = onPressed == null;
    final border = selected
        ? DsColors.focus
        : off
            ? DsColors.textDisabled
            : DsColors.border;
    Widget cell = SizedBox(
      width: s * span,
      height: s,
      child: Container(
          decoration: off && !selected
              ? ShapeDecoration(
                  color: DsColors.surfaceSunken,
                  shape: DashedRectBorder(side: BorderSide(color: border)))
              : BoxDecoration(
                  color: DsColors.surface,
                  border: Border.all(color: border, width: selected ? 2 : 1),
                ),
          child: Stack(children: [
            if (icon case final i?)
              Positioned.fill(
                  child: Padding(
                      padding: EdgeInsets.all(s * 0.12),
                      child: Opacity(opacity: off ? 0.4 : 1, child: i))),
            Positioned(
              left: 1,
              top: 0,
              child: Text(keyLabel,
                  style: DsText.detail(
                          off ? DsColors.textDisabled : DsColors.textSecondary)
                      .copyWith(height: 1, fontSize: s * 0.4)),
            ),
            if (count case final c?)
              Positioned(
                right: 1,
                bottom: 0,
                child: Text(c,
                    style: DsText.detail(
                            off ? DsColors.textDisabled : DsColors.textPrimary)
                        .copyWith(height: 1, fontSize: s * 0.4)),
              ),
          ]),
      ),
    );
    cell = MinHitTarget(
      child: MouseRegion(
        cursor: off ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
            behavior: HitTestBehavior.opaque, onTap: onPressed, child: cell),
      ),
    );
    final t = tip;
    return t == null || t.isEmpty ? cell : cell.tip(t);
  }
}
