import 'dart:io';

import 'package:echos_del_tiempo/game_engine/models/sky.dart';
import 'package:echos_del_tiempo/game_engine/trailer/scene_spec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads every field of a scene', () {
    final s = SceneSpec.parse('''{
      "id": "x", "season": "autumn", "hour": 0.4, "weather": "rain",
      "town": "big", "place": "mine", "zoom": 1, "start": [2, -3],
      "noclip": true,
      "mine": {"lit": false, "instantDig": true, "helpers": 2, "bombs": 5},
      "boss": "golemReloj",
      "script": [
        {"walk": [[1, 2], [3, 4]]}, {"wait": 1.5}, {"face": "up"},
        {"farm": 3, "hand": "can"}, {"harvest": [[0, 0]]}, {"pet": true},
        {"dig": 4}, {"bomb": true}, {"slash": true}, {"loop": true}
      ]}''');
    expect(s.season, Season.autumn);
    expect(s.weather, Weather.lluvia);
    expect(s.town, SceneTown.big);
    expect(s.place, ScenePlace.mine);
    expect(s.start, (2, -3));
    expect(s.mineLit, isFalse);
    expect(s.instantDig, isTrue);
    expect((s.helpers, s.bombs), (2, 5));
    expect(s.script.map((e) => e.kind), StepKind.values);
    expect(s.script[0].tiles, [(1, 2), (3, 4)]);
    expect(s.script[3].arg, 'can');
    expect(s.script[3].n, 3);
  });

  test('missing fields keep the world as it is', () {
    final s = SceneSpec.parse('{"id": "y"}');
    expect(s.season, isNull);
    expect(s.town, SceneTown.keep);
    expect(s.place, ScenePlace.town);
    expect(s.script, isEmpty);
  });

  test('clear errors', () {
    expect(() => SceneSpec.parse('{}'), throwsFormatException);
    expect(() => SceneSpec.parse('{"id": "z", "season": "monsoon"}'),
        throwsA(isA<FormatException>().having(
            (e) => e.message, 'message', contains('spring'))));
    expect(() => SceneSpec.parse('{"id": "z", "script": [{"fly": 1}]}'),
        throwsFormatException);
  });

  test('every scene in tool/trailer/scenes parses', () {
    final dir = Directory('tool/trailer/scenes');
    final files = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.json'));
    expect(files, isNotEmpty);
    for (final f in files) {
      expect(() => SceneSpec.parse(f.readAsStringSync()), returnsNormally,
          reason: f.path);
    }
  });
}
