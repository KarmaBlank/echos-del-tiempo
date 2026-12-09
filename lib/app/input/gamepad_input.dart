/// Pure gamepad state and mapping (docs/specs/controls.md § "Mando").
///
/// No Flutter and no plugin here: [GamepadBridge] feeds it from the
/// platform and turns its [PadAction]s into the keyboard actions the
/// game already understands. Tests drive it with fake events.
library;

/// Physical controller buttons (Xbox layout names).
enum PadButton {
  a,
  b,
  x,
  y,
  leftBumper,
  rightBumper,
  leftTrigger,
  rightTrigger,
  back,
  start,
  leftStick,
  rightStick,
  dpadUp,
  dpadDown,
  dpadLeft,
  dpadRight,
}

/// Controller axes. Sticks go -1..1 with **up positive** (platform
/// convention); triggers 0..1.
enum PadAxis { leftX, leftY, rightX, rightY, leftTrigger, rightTrigger }

/// What a button means in the game: each one maps to an existing key.
enum PadAction {
  /// A: Space (confirm in menus, interact / hold in the world).
  confirm,

  /// B: Esc (back one step; with nothing open, pause).
  back,

  /// X: R in the world; in menus, the context menu of the focused cell.
  context,

  /// Y: I (inventory).
  inventory,

  /// LB / RB: Q / E (previous / next tab).
  tabPrev,
  tabNext,

  /// LT / RT: Shift+Tab / Tab (previous / next section).
  sectionPrev,
  sectionNext,

  /// Start: Esc (pause).
  pause,

  /// Back / View: C (character).
  character,
}

/// Menu directions (D-pad or left stick).
enum PadDir { up, down, left, right }

/// The fixed mapping (read-only in CONTROLES › Mando).
const kPadActions = <PadButton, PadAction>{
  PadButton.a: PadAction.confirm,
  PadButton.b: PadAction.back,
  PadButton.x: PadAction.context,
  PadButton.y: PadAction.inventory,
  PadButton.leftBumper: PadAction.tabPrev,
  PadButton.rightBumper: PadAction.tabNext,
  PadButton.leftTrigger: PadAction.sectionPrev,
  PadButton.rightTrigger: PadAction.sectionNext,
  PadButton.start: PadAction.pause,
  PadButton.back: PadAction.character,
};

/// Held buttons and axis values of one controller, plus the derived
/// movement vector and menu direction.
class PadState {
  /// Stick values under this are 0 (worn sticks drift).
  static const deadzone = 0.25;

  /// A stick past this counts as a menu direction.
  static const dirThreshold = 0.5;

  /// An analog trigger past this counts as pressed.
  static const triggerThreshold = 0.5;

  final Set<PadButton> held = {};
  final Map<PadAxis, double> axes = {for (final a in PadAxis.values) a: 0};

  /// Rescales [v] so the deadzone edge is 0 and full tilt stays 1.
  static double applyDeadzone(double v) {
    final m = v.abs();
    if (m < deadzone) return 0;
    final s = ((m - deadzone) / (1 - deadzone)).clamp(0.0, 1.0);
    return v < 0 ? -s : s;
  }

  /// Sets a button; returns whether it changed.
  bool setButton(PadButton b, bool down) =>
      down ? held.add(b) : held.remove(b);

  /// Sets an axis. Analog triggers also press / release their button;
  /// returns that button change, if any.
  (PadButton, bool)? setAxis(PadAxis a, double v) {
    axes[a] = v;
    final trig = switch (a) {
      PadAxis.leftTrigger => PadButton.leftTrigger,
      PadAxis.rightTrigger => PadButton.rightTrigger,
      _ => null,
    };
    if (trig == null) return null;
    final down = v >= triggerThreshold;
    return setButton(trig, down) ? (trig, down) : null;
  }

  /// Movement in screen space (x right, y down), each in -1..1: the
  /// D-pad if pressed, else the left stick past the deadzone.
  (double, double) get move {
    var dx = 0.0, dy = 0.0;
    if (held.contains(PadButton.dpadLeft)) dx--;
    if (held.contains(PadButton.dpadRight)) dx++;
    if (held.contains(PadButton.dpadUp)) dy--;
    if (held.contains(PadButton.dpadDown)) dy++;
    if (dx != 0 || dy != 0) return (dx, dy);
    return (
      applyDeadzone(axes[PadAxis.leftX]!),
      -applyDeadzone(axes[PadAxis.leftY]!),
    );
  }

  /// Right stick in screen space (virtual cursor).
  (double, double) get aim => (
        applyDeadzone(axes[PadAxis.rightX]!),
        -applyDeadzone(axes[PadAxis.rightY]!),
      );

  /// The menu direction held (D-pad first, then the dominant stick axis).
  PadDir? get dir {
    if (held.contains(PadButton.dpadUp)) return PadDir.up;
    if (held.contains(PadButton.dpadDown)) return PadDir.down;
    if (held.contains(PadButton.dpadLeft)) return PadDir.left;
    if (held.contains(PadButton.dpadRight)) return PadDir.right;
    final x = axes[PadAxis.leftX]!, y = axes[PadAxis.leftY]!;
    if (x.abs() < dirThreshold && y.abs() < dirThreshold) return null;
    if (x.abs() >= y.abs()) return x < 0 ? PadDir.left : PadDir.right;
    return y > 0 ? PadDir.up : PadDir.down;
  }

  void clear() {
    held.clear();
    for (final a in PadAxis.values) {
      axes[a] = 0;
    }
  }
}

/// Key-repeat for a held menu direction: one step at once, then after
/// [delay] one every [interval] (like a held arrow key).
class PadRepeat {
  PadRepeat({this.delay = 0.35, this.interval = 0.11});

  final double delay;
  final double interval;

  PadDir? _dir;
  double _t = 0;
  bool _repeating = false;

  /// Advances [dt] seconds with [dir] held. Returns the steps to emit:
  /// `(dir, isRepeat)`; a released direction emits nothing.
  List<(PadDir, bool)> update(PadDir? dir, double dt) {
    if (dir == null) {
      _dir = null;
      return const [];
    }
    if (dir != _dir) {
      _dir = dir;
      _t = 0;
      _repeating = false;
      return [(dir, false)];
    }
    _t += dt;
    final out = <(PadDir, bool)>[];
    final wait = _repeating ? interval : delay;
    if (_t >= wait) {
      _t -= wait;
      _repeating = true;
      out.add((dir, true));
      while (_t >= interval) {
        _t -= interval;
        out.add((dir, true));
      }
    }
    return out;
  }

  /// The direction whose arrow is down (for its key-up).
  PadDir? get current => _dir;
}
