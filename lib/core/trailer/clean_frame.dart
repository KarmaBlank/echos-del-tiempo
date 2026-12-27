import 'dart:io';

import 'package:flutter/widgets.dart';

/// Clean recording frame (docs/specs/scene_director.md § 5): no HUD, no
/// FPS readout, the map over the whole window. Only the trailer build
/// turns it on (F9 OCULTAR HUD or a loaded scene).
abstract final class CleanFrame {
  static final on = ValueNotifier<bool>(false);

  /// With [on]: the battle command menu (and the target bar) still show,
  /// for scenes where the player picks actions on camera.
  static final menu = ValueNotifier<bool>(false);

  /// Whole screen px per world px of the loaded scene (null = the game's
  /// own zoom): the player is centred in a window of any shape.
  static int? scale;

  /// `ECHOES_PORTRAIT=1` (recorder, § 5): the whole app is laid out as
  /// 1080 x 1920 and drawn on its side in a 1920 x 1080 window, since a
  /// window taller than the screen is not drawn past its edge.
  static bool portrait = false;

  /// `ECHOES_CRISP=1`: no CRT filter over the picture.
  static bool crisp = false;

  /// [child] on its side when [portrait]; else as is.
  static Widget turn(BuildContext context, Widget child) {
    if (!portrait) return child;
    final m = MediaQuery.of(context);
    return RotatedBox(
        quarterTurns: 1,
        child: MediaQuery(
            data: m.copyWith(size: m.size.flipped), child: child));
  }

  static void readEnvironment() {
    portrait = Platform.environment['ECHOES_PORTRAIT'] == '1';
    crisp = Platform.environment['ECHOES_CRISP'] == '1';
  }

  /// The next camera update jumps to the player (a scene just staged).
  static bool snapCamera = false;
}
