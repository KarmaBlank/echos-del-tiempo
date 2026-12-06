import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('announce banner: opaque plate, role border, body and actions',
      (tester) async {
    var tapped = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: DsAnnounceBanner(
            title: 'Veta madre',
            color: DsColors.textKey,
            body: 'Todos a picar',
            actions: [
              DsButton('MARCAR',
                  key: const ValueKey('mark'), onPressed: () => tapped++),
            ],
          ),
        ),
      ),
    ));
    expect(find.text('Veta madre'), findsOneWidget);
    expect(find.text('Todos a picar'), findsOneWidget);
    final box = tester.widget<Container>(find
        .descendant(
            of: find.byType(DsAnnounceBanner), matching: find.byType(Container))
        .first);
    final deco = box.decoration! as BoxDecoration;
    expect(deco.color, DsColors.background);
    expect((deco.border! as Border).top.color, DsColors.textKey);
    await tester.tap(find.byKey(const ValueKey('mark')));
    expect(tapped, 1);
  });
}
