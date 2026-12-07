import 'package:echos_del_tiempo/app/design/ds_world_frame.dart';
import 'package:echos_del_tiempo/core/settings/crt_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('el CRT va solo al área de juego del marco (v0.49.88)',
      (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 720));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(const Directionality(
        textDirection: TextDirection.ltr,
        child: WorldFrameLayout(map: SizedBox.expand())));
    await t.pump();
    final g = WorldFrameGeometry.of(const Size(1280, 720));
    expect(crtViewport.value, g.map);
    expect(crtViewport.value!.top, greaterThan(0));
    await t.pumpWidget(const SizedBox());
    expect(crtViewport.value, isNull);
  });
}
