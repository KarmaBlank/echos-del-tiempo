import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/retro_text.dart';
import '../theme/retro_type.dart';
import 'ds_components.dart';
import 'ds_tokens.dart';

/// How a [DsBracketSlot] looks. Never only by color: [current] also has a
/// thick border and its tag, and [out] is crossed out.
enum DsBracketMark { normal, current, out, champion }

/// A place of a bracket. Data only: it knows nothing about the game.
class DsBracketSlot {
  const DsBracketSlot({
    this.title = '',
    this.subtitle = '',
    this.portrait,
    this.tag,
    this.mark = DsBracketMark.normal,
    this.key,
    this.onTap,
  });

  /// Clicking the slot (watch the live fight); `null` = not clickable.
  final VoidCallback? onTap;

  /// Empty while nobody is known.
  final String title, subtitle;
  final Widget? portrait;

  /// Short label on the right (YOU).
  final String? tag;
  final DsBracketMark mark;
  final Key? key;
}

/// Organism: a bracket as one column per round joined by lines. Each
/// column of [rounds] has half the slots of the one before. It scrolls
/// when it doesn't fit, so names are never cut.
class DsBracket extends StatelessWidget {
  const DsBracket({super.key, required this.rounds, required this.titles});

  final List<List<DsBracketSlot>> rounds;
  final List<String> titles;

  static const minSlotWidth = 190.0, slotHeight = 40.0, gap = 6.0, join = 22.0;

  @override
  Widget build(BuildContext context) {
    final head = RetroType.width(context, 22);
    return LayoutBuilder(builder: (context, box) {
      final n = rounds.length;
      final w = math.max(RetroType.width(context, minSlotWidth),
          ((box.maxWidth - join * (n - 1)) / n).floorToDouble());
      final h = RetroType.width(context, slotHeight);
      final step = h + gap;
      final size = Size(w * n + join * (n - 1), head + step * rounds.first.length);
      double x(int r) => r * (w + join);
      double mid(int r, int i) {
        final span = step * (rounds.first.length / rounds[r].length);
        return head + span * i + span / 2;
      }

      final lines = <(Offset, Offset)>[];
      for (var r = 0; r + 1 < n; r++) {
        for (var i = 0; i < rounds[r].length; i++) {
          final from = Offset(x(r) + w, mid(r, i));
          final mx = x(r) + w + join / 2;
          final to = mid(r + 1, i ~/ 2);
          lines
            ..add((from, Offset(mx, from.dy)))
            ..add((Offset(mx, from.dy), Offset(mx, to)))
            ..add((Offset(mx, to), Offset(x(r + 1), to)));
        }
      }
      return SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox.fromSize(
            size: size,
            child: Stack(children: [
              Positioned.fill(child: CustomPaint(painter: _Lines(lines))),
              for (var r = 0; r < n; r++) ...[
                Positioned(
                  left: x(r),
                  top: 0,
                  width: w,
                  height: head,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(retroText(titles[r]),
                        style: DsText.detail(DsColors.textSubtitle)),
                  ),
                ),
                for (var i = 0; i < rounds[r].length; i++)
                  Positioned(
                    left: x(r),
                    top: mid(r, i) - h / 2,
                    width: w,
                    height: h,
                    child: _Slot(rounds[r][i]),
                  ),
              ],
            ]),
          ),
        ),
      );
    });
  }
}

class _Slot extends StatelessWidget {
  const _Slot(this.s);
  final DsBracketSlot s;

  @override
  Widget build(BuildContext context) {
    final strong =
        s.mark == DsBracketMark.current || s.mark == DsBracketMark.champion;
    final out = s.mark == DsBracketMark.out;
    final name = DsText.subtitle(out
        ? DsColors.textSecondary
        : s.mark == DsBracketMark.champion
            ? DsColors.reward
            : DsColors.textPrimary);
    Widget line(String t, TextStyle style) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(retroText(t), maxLines: 1, style: style));
    final box = Container(
      key: s.onTap == null ? s.key : null,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: s.title.isEmpty ? DsColors.background : DsColors.surfaceSunken,
        border: Border.all(
            color: strong ? DsColors.selected : DsColors.border,
            width: strong ? 3 : 1),
      ),
      child: s.title.isEmpty
          ? const SizedBox.shrink()
          : Row(children: [
              if (s.portrait != null) ...[
                Opacity(opacity: out ? 0.4 : 1, child: s.portrait!),
                SizedBox(width: DsSpace.xs),
              ],
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(
                        child: line(
                            s.title,
                            out
                                ? name.copyWith(
                                    decoration: TextDecoration.lineThrough,
                                    decorationThickness: 2)
                                : name)),
                    if (s.subtitle.isNotEmpty)
                      Flexible(child: line(s.subtitle, DsText.detail())),
                  ],
                ),
              ),
              if (s.tag != null) DsBadge(s.tag!),
            ]),
    );
    final tap = s.onTap;
    if (tap == null) return box;
    return MouseRegion(
      key: s.key,
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: tap, child: box),
    );
  }
}

class _Lines extends CustomPainter {
  const _Lines(this.lines);
  final List<(Offset, Offset)> lines;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = DsColors.border
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.square;
    for (final (a, b) in lines) {
      canvas.drawLine(a, b, p);
    }
  }

  @override
  bool shouldRepaint(_Lines old) => true;
}
