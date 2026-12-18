import 'package:flutter/foundation.dart';

/// Clean recording frame (docs/specs/scene_director.md § 5): no HUD, no
/// FPS readout, the map over the whole window. Only the trailer build
/// turns it on (F9 OCULTAR HUD or a loaded scene).
abstract final class CleanFrame {
  static final on = ValueNotifier<bool>(false);

  /// With [on]: the battle command menu (and the target bar) still show,
  /// for scenes where the player picks actions on camera.
  static final menu = ValueNotifier<bool>(false);
}
