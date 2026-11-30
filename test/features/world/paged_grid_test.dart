import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Paged item grid (design_system.md § 6.2): DIARIO → OFICIOS.
void main() {
  Future<void> show(WidgetTester tester, int count, {double width = 760}) =>
      tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              key: const ValueKey('box'),
              width: width,
              height: 360,
              child: DsGridDetailLayout(
                paged: true,
                keyPrefix: 'pg',
                count: count,
                cell: (_, i, __) => SizedBox(key: ValueKey('cell-$i')),
                detail: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ));

  Finder key(String k) => find.byKey(ValueKey(k));

  testWidgets('mitad y mitad, y la grilla mide siempre lo mismo',
      (tester) async {
    await show(tester, 1);
    expect(key('pg-page'), findsNothing);
    final one = tester.getSize(key('pg-grid'));
    expect(tester.getSize(key('pg-half')).width,
        moreOrLessEquals(tester.getSize(key('pg-pane')).width));
    expect(tester.getTopLeft(key('pg-pane')).dx,
        greaterThan(tester.getTopRight(key('pg-grid')).dx));
    await show(tester, DsSizes.gridPage);
    expect(key('pg-page'), findsNothing);
    expect(tester.getSize(key('pg-grid')), one);
    await show(tester, 200);
    expect(tester.getSize(key('pg-grid')), one);
    // The page buttons fit without scrolling.
    expect(tester.getBottomLeft(key('pg-next')).dy,
        lessThanOrEqualTo(tester.getBottomLeft(key('box')).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('páginas: avanza, vuelve y se ajusta si quedan menos',
      (tester) async {
    const per = DsSizes.gridPage;
    await show(tester, per + 2);
    expect(find.text('1/2'), findsOneWidget);
    expect(key('cell-$per'), findsNothing);
    await tester.tap(key('pg-prev'), warnIfMissed: false);
    await tester.pump();
    expect(find.text('1/2'), findsOneWidget);
    await tester.tap(key('pg-next'));
    await tester.pump();
    expect(find.text('2/2'), findsOneWidget);
    expect(key('cell-0'), findsNothing);
    expect(key('cell-${per + 1}'), findsOneWidget);
    await show(tester, 3);
    expect(key('cell-0'), findsOneWidget);
    expect(key('pg-page'), findsNothing);
  });
}
