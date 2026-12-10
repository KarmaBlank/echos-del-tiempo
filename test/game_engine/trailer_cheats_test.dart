import 'package:echos_del_tiempo/app/feature_flags.dart';
import 'package:echos_del_tiempo/game_engine/models/sky.dart';
import 'package:echos_del_tiempo/game_engine/rules/sky_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/trailer_cheats.dart';
import 'package:echos_del_tiempo/game_engine/rules/weather_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Modo tráiler (docs/specs/trailer_mode.md).
void main() {
  tearDown(TrailerCheats.reset);

  test('el build normal no trae el modo tráiler', () {
    expect(const FeatureFlags().trailerMode, isFalse);
    expect(TrailerCheats.noclip, isFalse);
    expect(TrailerCheats.weather, isNull);
  });

  test('el clima forzado manda en el pueblo y en los biomas', () {
    const sky = SkyState(day: 3, clock: 10, seed: 7);
    TrailerCheats.weather = Weather.tormenta;
    expect(WeatherRules.current(sky), Weather.tormenta);
    expect(WeatherRules.current(sky, biome: 'bosque'), Weather.tormenta);
    expect(SkyRules.now(sky), Weather.tormenta);
    TrailerCheats.reset();
    expect(SkyRules.now(sky), Weather.despejado);
  });

  test('sin reloj (mundo nuevo) no fuerza clima', () {
    TrailerCheats.weather = Weather.lluvia;
    expect(WeatherRules.current(const SkyState()), Weather.despejado);
  });
}
