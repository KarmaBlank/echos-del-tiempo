import 'dart:io';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/app/feature_flags.dart';
import 'package:echos_del_tiempo/game_engine/rules/sky_rules.dart';
import 'package:flutter/rendering.dart' show OffsetLayer;
import 'package:flutter_test/flutter_test.dart';

import '../../perf/overworld_perf_test.dart' show pumpField;
import '../../real_fonts.dart';

/// Debug screenshots of a rainy night in an open-air dungeon (Pradera)
/// and of a dark cave floor (lighting.md § 3.3.1, § 5.1.1, § 5.5). Only
/// writes PNGs when run with `--dart-define=NIGHT_SHOTS=<dir>`; otherwise
/// it just checks the scene renders without errors.
void main() {
  setUpAll(() => FeatureFlags.instance = const FeatureFlags(soloParty: true));
  tearDownAll(() => FeatureFlags.instance = const FeatureFlags());
  setUpAll(loadRealFonts);
  const out = String.fromEnvironment('NIGHT_SHOTS');

  for (final (zone, name) in [(1, 'pradera_night_rain'), (4, 'cave')]) {
    testWidgets('night shot: $name', (tester) async {
      final c = await pumpField(tester, zone: zone);
      final s = c.session!;
      s.town = s.town.copyWith(
          sky: SkyState(
              day: 3,
              clock: SkyRules.daySec + (SkyRules.length - SkyRules.daySec) / 2,
              seed: 7,
              weather: Weather.lluvia,
              from: 0,
              to: 1));
      for (var i = 0; i < 20; i++) {
        c.advance(0.05);
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.takeException(), isNull);
      if (out.isEmpty) return;
      final layer =
          tester.binding.renderViews.first.debugLayer! as OffsetLayer;
      final size = tester.view.physicalSize / tester.view.devicePixelRatio;
      await tester.runAsync(() async {
        final img = await layer.toImage(Offset.zero & size);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        Directory(out).createSync(recursive: true);
        File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
        img.dispose();
      });
      await tester.pump(const Duration(seconds: 30));
    });
  }
}
