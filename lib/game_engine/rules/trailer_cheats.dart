import '../models/sky.dart';

/// Trucos del modo tráiler (docs/specs/trailer_mode.md § 3). Solo los
/// prende el panel F9 de `main_trailer.dart` (FeatureFlags.trailerMode);
/// en el build publicado quedan siempre en `false`.
abstract final class TrailerCheats {
  /// Atravesar árboles, paredes y cercos (§ 3.2).
  static bool noclip = false;

  /// La boya pica enseguida, sin señuelos ni tormenta que la arruine (§ 3.4).
  static bool instantBite = false;

  /// Clava la picada y sigue al pez solo hasta sacarlo (§ 3.4).
  static bool autoLand = false;

  /// Mina iluminada entera, sin oscuridad (§ 3.4).
  static bool mineLit = false;

  /// Cada golpe de pico rompe la roca o la veta de una (§ 3.4).
  static bool instantDig = false;

  /// Clima forzado en todo lugar con cielo (`null` = el normal; § 3.1).
  static Weather? weather;

  /// Hora fija como fracción del día completo 0–1 (`null` = corre; § 3.1).
  static double? holdClock;

  /// A recording scene is loaded (scene_director.md § 1): nothing is
  /// saved, so a staged town never reaches the real world.
  static bool scene = false;

  /// Vuelve todo a la normalidad.
  static void reset() {
    noclip = false;
    instantBite = false;
    autoLand = false;
    mineLit = false;
    instantDig = false;
    weather = null;
    holdClock = null;
  }
}
