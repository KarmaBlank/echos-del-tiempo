import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/features/world/presentation/map/region_light_layer.dart';
import 'package:echos_del_tiempo/game_engine/rules/shop_interior_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/sky_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/weather_rules.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yaml/yaml.dart';

/// Clouds never shade the shop floor (day_night_weather.md § 1.4,
/// player_shop.md § 6.5). The map applies the cloud layer behind the
/// same gate tested here. `PREVIEW=1` writes the before / after shots to
/// docs/preview/indoor_sky/.
final _on = Platform.environment['PREVIEW'] != null;
const _ts = 16.0;

Future<ui.Image?> _room() async {
  final items = (loadYaml(File('assets/sprites/sprite_manifest.yaml')
      .readAsStringSync()) as YamlMap)['items'] as YamlMap;
  final e = items['vida_shop_room'] as YamlMap?;
  if (e == null) return null;
  final f = File('assets/sprites/${e['idle']}');
  if (!f.existsSync()) return null;
  final codec =
      await ui.instantiateImageCodec(Uint8List.fromList(f.readAsBytesSync()));
  return (await codec.getNextFrame()).image;
}

/// The old gate (before v0.49.44): outdoor theme + a sky in the place.
bool _oldGate(String theme, String? place, bool lobby) =>
    SkyRules.outdoor(theme, town: lobby) && WeatherRules.hasSky(place);

/// The map's gate now.
bool _newGate(String theme, String? place, bool lobby) =>
    SkyRules.skyOpen(theme, place, town: lobby) && WeatherRules.hasSky(place);

Future<(ui.Image, ByteData)> _render(ui.Image? room, bool clouds) async {
  const w = ShopInteriorRules.width * _ts, h = ShopInteriorRules.height * _ts;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  if (room != null) {
    c.drawImage(room, Offset.zero, Paint());
  } else {
    c.drawRect(const Rect.fromLTWH(0, 0, w, h),
        Paint()..color = const Color(0xFF8A5A33));
  }
  if (clouds) {
    const view = Rect.fromLTWH(0, 0, w, h);
    // Full storm cover, one frame.
    final layer = RegionLightLayer();
    for (final t in [30.0]) {
      layer.drawClouds(c, view, t, 1.0, w, h);
    }
  }
  final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
  return (img, (await img.toByteData())!);
}

void main() {
  testWidgets('inside the shop no cloud shadow modulates the floor',
      (tester) async {
    final m = ShopInteriorRules.map();
    expect(_oldGate(m.theme, m.place, m.lobby), isTrue,
        reason: 'the leak: the shop used to pass the outdoor gate');
    await tester.runAsync(() async {
      final room = await _room();
      final (_, plain) = await _render(room, false);
      final (beforeImg, before) =
          await _render(room, _oldGate(m.theme, m.place, m.lobby));
      final (afterImg, after) =
          await _render(room, _newGate(m.theme, m.place, m.lobby));
      final a = plain.buffer.asUint8List(), b = before.buffer.asUint8List();
      final n = after.buffer.asUint8List();
      expect(listEquals(a, n), isTrue,
          reason: 'after the fix the floor is untouched by clouds');
      expect(listEquals(a, b), isFalse,
          reason: 'before the fix clouds darkened the floor');
      if (_on) {
        final dir = Directory('docs/preview/indoor_sky')
          ..createSync(recursive: true);
        for (final (name, img) in [('before', beforeImg), ('after', afterImg)]) {
          // 3x nearest-neighbour for readability.
          final rec = ui.PictureRecorder();
          Canvas(rec)
            ..scale(3)
            ..drawImage(img, Offset.zero,
                Paint()..filterQuality = FilterQuality.none);
          final big = await rec
              .endRecording()
              .toImage(img.width * 3, img.height * 3);
          final png = await big.toByteData(format: ui.ImageByteFormat.png);
          File('${dir.path}/shop_interior_$name.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
        }
      }
    });
  });
}
