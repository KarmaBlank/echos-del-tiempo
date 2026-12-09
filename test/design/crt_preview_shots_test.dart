// Captures of the CRT filter (settings.md § 3.2). Only runs with
// PREVIEW_SHOTS=1; CRT_TAG names the set (before / after):
//   PREVIEW_SHOTS=1 CRT_TAG=after flutter test test/design/crt_preview_shots_test.dart
// Writes docs/preview/crt/<level>_<tag>.png and prints the mean luminance.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/app/app.dart';
import 'package:echos_del_tiempo/app/theme/retro_theme.dart';
import 'package:echos_del_tiempo/app/theme/ui_theme.dart';
import 'package:echos_del_tiempo/core/settings/crt_filter.dart';
import 'package:echos_del_tiempo/core/settings/game_settings.dart';
import 'package:echos_del_tiempo/core/settings/settings_providers.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../real_fonts.dart';

final _on = Platform.environment['PREVIEW_SHOTS'] != null;
final _tag = Platform.environment['CRT_TAG'] ?? 'after';

void main() {
  for (final level in [CrtLevel.off, CrtLevel.normal, CrtLevel.strong]) {
    testWidgets('CRT ${level.name}', (tester) async {
      await loadRealFonts(tester);
      await tester.runAsync(CrtShaders.load);
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      addTearDown(UiTheme.reset);
      addTearDown(RetroType.reset);
      final g = GameSettingsController(
          store: InMemoryGameSettingsStore(),
          initial: GameSettings(crt: level));
      await tester.pumpWidget(RepaintBoundary(
          child: EcosApp(
              overrides: [gameSettingsProvider.overrideWith((ref) => g)],
              home: const _Scene())));
      await tester.pump();
      await tester.pump();
      await tester.runAsync(() async {
        final b = tester.renderObjectList(find.byType(RepaintBoundary)).first
            as RenderRepaintBoundary;
        final img = await b.toImage();
        final raw = await img.toByteData();
        var sum = 0.0;
        final px = raw!.buffer.asUint8List();
        for (var i = 0; i < px.length; i += 4) {
          sum += 0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2];
        }
        // ignore: avoid_print
        print('CRT ${level.name} $_tag: mean luminance '
            '${(sum / (px.length / 4)).toStringAsFixed(2)}');
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        final f = File('docs/preview/crt/${level.name}_$_tag.png');
        f.parent.createSync(recursive: true);
        f.writeAsBytesSync(png!.buffer.asUint8List());
        img.dispose();
      });
    }, skip: !_on);
  }
}

/// A map-like scene: mid-tone ground, a lit area and pixel text, so the
/// curved rim and the brightness are easy to judge.
class _Scene extends StatelessWidget {
  const _Scene();

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            radius: 1.2,
            colors: [Color(0xFF7FA05A), Color(0xFF4E6B3A), Color(0xFF2B3A2A)],
          ),
        ),
        child: Stack(children: [
          for (var i = 0; i < 12; i++)
            Positioned(
              left: 60.0 + i * 100,
              top: 120.0 + (i % 3) * 140,
              child: Container(
                  width: 64,
                  height: 64,
                  color: Color(0xFF000000 | (0x6B4A2F + i * 0x050403))),
            ),
          const Positioned(
            left: 24,
            top: 24,
            child: Text('ECHOES OF THE UNWRITTEN',
                style: TextStyle(
                    fontFamily: RetroType.pixelFamily,
                    fontSize: 24,
                    color: Color(0xFFF2E6C8))),
          ),
          const Positioned(
            right: 24,
            bottom: 24,
            child: Text('Oro 1250  ·  Nv 12',
                style: TextStyle(
                    fontFamily: RetroType.pixelFamily,
                    fontSize: 14,
                    color: Color(0xFFF2E6C8))),
          ),
        ]),
      );
}
