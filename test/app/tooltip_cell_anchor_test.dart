// Inventory tooltips stay next to the hovered cell (v0.49.88): for cells
// at the corners, the edges and the middle of a grid, the tooltip touches
// the cell's side, overlaps its rows and stays on screen.
import 'package:echos_del_tiempo/app/theme/retro_hover_card.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _cols = 10, _rows = 6, _cell = 64.0;

void main() {
  const window = Size(1280, 720);
  final picks = [
    (0, 0),
    (_cols - 1, 0),
    (0, _rows - 1),
    (_cols - 1, _rows - 1),
    (_cols ~/ 2, 0),
    (_cols ~/ 2, _rows - 1),
    (0, _rows ~/ 2),
    (_cols - 1, _rows ~/ 2),
    (_cols ~/ 2, _rows ~/ 2),
  ];
  for (final tipH in [120.0, 300.0]) {
    for (final (cx, cy) in picks) {
      testWidgets('casilla ($cx, $cy), tip de ${tipH.toInt()} px: queda pegado',
          (t) async {
        t.view.physicalSize = window;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              // The grid spans the whole window, so edges are screen edges.
              child: SizedBox(
                width: window.width,
                height: window.height,
                child: GridView.count(
                  crossAxisCount: _cols,
                  childAspectRatio:
                      (window.width / _cols) / (window.height / _rows),
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (var i = 0; i < _cols * _rows; i++)
                      RetroHoverCard(
                        beside: true,
                        frameless: true,
                        builder: (_) => SizedBox(
                            key: ValueKey('tip-$i'), width: 260, height: tipH),
                        child: SizedBox(
                            key: ValueKey('cell-$i'),
                            width: _cell,
                            height: _cell),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ));
        final i = cy * _cols + cx;
        final cell = t.getRect(find.byKey(ValueKey('cell-$i')));
        final g = await t.createGesture(kind: PointerDeviceKind.mouse);
        await g.addPointer(location: Offset.zero);
        addTearDown(g.removePointer);
        await g.moveTo(cell.center);
        await t.pump();
        await t.pump();
        final tip = t.getRect(find.byKey(ValueKey('tip-$i')));
        // On screen.
        expect(tip.left >= 0 && tip.top >= 0, isTrue, reason: '$tip');
        expect(tip.right <= window.width && tip.bottom <= window.height, isTrue,
            reason: '$tip');
        // Touching a side of the cell (gap + frame padding at most)…
        final dx = tip.left >= cell.right
            ? tip.left - cell.right
            : cell.left - tip.right;
        expect(dx, inInclusiveRange(0, 24), reason: 'lado: $tip vs $cell');
        // …never covering it, and level with its rows.
        expect(tip.overlaps(cell), isFalse);
        expect(tip.top < cell.bottom && tip.bottom > cell.top, isTrue,
            reason: 'alto: $tip vs $cell');
      });
    }
  }
}
