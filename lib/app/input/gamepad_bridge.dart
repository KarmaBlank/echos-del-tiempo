import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/retro_hover_card.dart';
import '../widgets/menu_focus.dart';
import 'gamepad_input.dart';

export 'gamepad_input.dart';

/// Sends a synthetic key event; returns whether someone used it.
typedef PadKeySink = bool Function(KeyEvent e);

/// Turns controller input into the keyboard and mouse actions the game
/// already has (docs/specs/controls.md § "Mando"). Input is local: no
/// protocol change.
///
/// - Buttons → synthetic key events sent down the focus chain (the same
///   path a real key takes: panels, grids, the world screen, battle).
/// - D-pad / left stick → held movement read each frame by the map
///   ([move]) and repeated arrows for menus.
/// - Right stick → an on-screen cursor ([cursor]); A clicks / drags and
///   X right-clicks there (passive tree, town editor).
class GamepadBridge {
  GamepadBridge({PadKeySink? sink, this.autoTick = true})
      : _sink = sink ?? dispatchToFocus;

  /// The app-wide bridge (fed by [GamepadScope]).
  static GamepadBridge instance = GamepadBridge();

  final PadKeySink _sink;

  /// Runs its own timer while something is held (off in tests: call
  /// [tick]).
  final bool autoTick;

  final state = PadState();
  final _repeat = PadRepeat();

  /// Virtual cursor in global logical pixels (`null`: hidden).
  final cursor = ValueNotifier<Offset?>(null);

  /// Cursor speed at full tilt (logical px per second).
  static const cursorSpeed = 900.0;

  /// Synthetic mouse device of the cursor.
  static const cursorDevice = 0x9AD;

  /// Screen bounds for the cursor (set by [GamepadScope]).
  Size screen = const Size(1280, 720);

  Timer? _timer;
  bool _cursorDown = false;
  bool _cursorAdded = false;
  int _pointer = 0x9AD0;
  Duration _stamp = Duration.zero;

  // ---------------- read by the game ----------------

  /// Movement (screen space, -1..1) for the overworld.
  (double, double) get move => state.move;

  /// A held (interact / pick up / hold-to-work), not as a cursor click.
  bool get confirmHeld =>
      cursor.value == null && state.held.contains(PadButton.a);

  // ---------------- input ----------------

  void button(PadButton b, bool down) {
    if (!state.setButton(b, down)) return;
    _onButton(b, down);
  }

  void axis(PadAxis a, double v) {
    final trig = state.setAxis(a, v);
    if (trig != null) _onButton(trig.$1, trig.$2);
    if (a == PadAxis.rightX || a == PadAxis.rightY) {
      final (x, y) = state.aim;
      if ((x != 0 || y != 0) && cursor.value == null) _showCursor();
    }
    if (a == PadAxis.leftX || a == PadAxis.leftY) _stepDirs(0);
    _ensureTimer();
  }

  /// Advances held directions (menu repeat) and the cursor by [dt] s.
  void tick(double dt) {
    _stamp += Duration(microseconds: (dt * 1e6).round());
    _stepDirs(dt);
    final (ax, ay) = state.aim;
    final c = cursor.value;
    if (c != null && (ax != 0 || ay != 0)) {
      final n = Offset(
        (c.dx + ax * cursorSpeed * dt).clamp(0, screen.width - 1),
        (c.dy + ay * cursorSpeed * dt).clamp(0, screen.height - 1),
      );
      cursor.value = n;
      _pointerMove(n);
    }
  }

  void reset() {
    _timer?.cancel();
    _timer = null;
    state.clear();
    _repeat.update(null, 0);
    cursor.value = null;
    _cursorDown = false;
  }

  void dispose() {
    _timer?.cancel();
    cursor.dispose();
  }

  // ---------------- internals ----------------

  void _ensureTimer() {
    if (!autoTick) return;
    final busy = state.dir != null || state.aim != (0.0, 0.0);
    if (busy && _timer == null) {
      _timer = Timer.periodic(const Duration(milliseconds: 16), (_) {
        tick(0.016);
        if (state.dir == null && state.aim == (0.0, 0.0)) {
          _timer?.cancel();
          _timer = null;
        }
      });
    }
  }

  void _stepDirs(double dt) {
    final before = _repeat.current;
    final steps = _repeat.update(state.dir, dt);
    if (before != null && before != _repeat.current) {
      _send(KeyUpEvent(
          physicalKey: _phys(before),
          logicalKey: _arrow(before),
          timeStamp: _stamp));
    }
    for (final (d, rep) in steps) {
      if (cursor.value != null) _hideCursor();
      _markPad();
      _send(rep
          ? KeyRepeatEvent(
              physicalKey: _phys(d), logicalKey: _arrow(d), timeStamp: _stamp)
          : KeyDownEvent(
              physicalKey: _phys(d), logicalKey: _arrow(d), timeStamp: _stamp));
    }
  }

  void _onButton(PadButton b, bool down) {
    if (b case PadButton.dpadUp ||
        PadButton.dpadDown ||
        PadButton.dpadLeft ||
        PadButton.dpadRight) {
      _stepDirs(0);
      _ensureTimer();
      return;
    }
    final action = kPadActions[b];
    if (action == null) return;
    // Cursor mode: A is the left button, X the right one, B hides it.
    if (cursor.value != null) {
      switch (action) {
        case PadAction.confirm:
          down ? _pointerDown(kPrimaryMouseButton) : _pointerUp();
          return;
        case PadAction.context:
          if (down) {
            _pointerDown(kSecondaryMouseButton);
            _pointerUp();
          }
          return;
        case PadAction.back:
          if (down) _hideCursor();
          return;
        default:
          break;
      }
    }
    _markPad();
    switch (action) {
      case PadAction.confirm:
        _key(LogicalKeyboardKey.space, PhysicalKeyboardKey.space, down);
      case PadAction.back:
      case PadAction.pause:
        if (down && RetroHoverCard.pinned) {
          RetroHoverCard.dismissAll();
          return;
        }
        _key(LogicalKeyboardKey.escape, PhysicalKeyboardKey.escape, down);
      case PadAction.inventory:
        _key(LogicalKeyboardKey.keyI, PhysicalKeyboardKey.keyI, down);
      case PadAction.character:
        _key(LogicalKeyboardKey.keyC, PhysicalKeyboardKey.keyC, down);
      case PadAction.tabPrev:
        _key(LogicalKeyboardKey.keyQ, PhysicalKeyboardKey.keyQ, down);
      case PadAction.tabNext:
        _key(LogicalKeyboardKey.keyE, PhysicalKeyboardKey.keyE, down);
      case PadAction.sectionPrev:
      case PadAction.sectionNext:
        if (down) _section(back: action == PadAction.sectionPrev);
      case PadAction.context:
        if (!down) {
          _key(LogicalKeyboardKey.keyR, PhysicalKeyboardKey.keyR, false);
          return;
        }
        // R first (world: tools, fishing, farm); if nobody takes it, the
        // focused element's right-click menu (inventory, shops).
        final used = _key(LogicalKeyboardKey.keyR, PhysicalKeyboardKey.keyR,
            true);
        if (!used) contextClickFocused();
    }
  }

  bool _key(LogicalKeyboardKey k, PhysicalKeyboardKey p, bool down) =>
      _send(down
          ? KeyDownEvent(physicalKey: p, logicalKey: k, timeStamp: _stamp)
          : KeyUpEvent(physicalKey: p, logicalKey: k, timeStamp: _stamp));

  bool _send(KeyEvent e) {
    if (e is KeyDownEvent) RetroHoverCard.keyboardNav = true;
    return _sink(e);
  }

  void _section({required bool back}) {
    if (NavSection.jump(back: back)) return;
    final f = FocusManager.instance.primaryFocus;
    back ? f?.previousFocus() : f?.nextFocus();
  }

  /// Shows focus rings (Flutter hides them after mouse input).
  void _markPad() {
    if (FocusManager.instance.highlightStrategy !=
        FocusHighlightStrategy.alwaysTraditional) {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
    }
  }

  /// A real mouse moved: back to Flutter's automatic focus highlight.
  void onRealPointer(PointerEvent e) {
    if (e.device == cursorDevice) return;
    if (FocusManager.instance.highlightStrategy ==
        FocusHighlightStrategy.alwaysTraditional) {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic;
    }
  }

  /// Right-click on the center of the focused element (its context menu).
  /// Returns whether there was one to click.
  bool contextClickFocused() {
    final f = FocusManager.instance.primaryFocus;
    if (f == null || f.context == null) return false;
    final r = f.rect;
    if (r.isEmpty || r.width > screen.width * 0.6) return false;
    _click(r.center, kSecondaryMouseButton);
    return true;
  }

  void _click(Offset at, int buttons) {
    _addDevice(at);
    final p = ++_pointer;
    final b = GestureBinding.instance;
    b.handlePointerEvent(PointerDownEvent(
        pointer: p,
        device: cursorDevice,
        kind: PointerDeviceKind.mouse,
        position: at,
        buttons: buttons));
    b.handlePointerEvent(PointerUpEvent(
        pointer: p,
        device: cursorDevice,
        kind: PointerDeviceKind.mouse,
        position: at));
  }

  // ---------------- virtual cursor ----------------

  void _showCursor() {
    final f = FocusManager.instance.primaryFocus;
    final r = f?.rect;
    cursor.value = r != null && !r.isEmpty && r.width < screen.width
        ? r.center
        : Offset(screen.width / 2, screen.height / 2);
    _addDevice(cursor.value!);
    _pointerMove(cursor.value!);
  }

  void _hideCursor() {
    if (_cursorDown) _pointerUp();
    cursor.value = null;
  }

  void _addDevice(Offset at) {
    if (_cursorAdded) return;
    _cursorAdded = true;
    GestureBinding.instance.handlePointerEvent(PointerAddedEvent(
        device: cursorDevice, kind: PointerDeviceKind.mouse, position: at));
  }

  void _pointerMove(Offset at) {
    final b = GestureBinding.instance;
    b.handlePointerEvent(_cursorDown
        ? PointerMoveEvent(
            pointer: _pointer,
            device: cursorDevice,
            kind: PointerDeviceKind.mouse,
            position: at,
            buttons: kPrimaryMouseButton)
        : PointerHoverEvent(
            device: cursorDevice,
            kind: PointerDeviceKind.mouse,
            position: at));
  }

  void _pointerDown(int buttons) {
    final at = cursor.value;
    if (at == null || _cursorDown) return;
    _cursorDown = true;
    GestureBinding.instance.handlePointerEvent(PointerDownEvent(
        pointer: ++_pointer,
        device: cursorDevice,
        kind: PointerDeviceKind.mouse,
        position: at,
        buttons: buttons));
  }

  void _pointerUp() {
    final at = cursor.value;
    if (at == null || !_cursorDown) return;
    _cursorDown = false;
    GestureBinding.instance.handlePointerEvent(PointerUpEvent(
        pointer: _pointer,
        device: cursorDevice,
        kind: PointerDeviceKind.mouse,
        position: at));
  }

  static LogicalKeyboardKey _arrow(PadDir d) => switch (d) {
        PadDir.up => LogicalKeyboardKey.arrowUp,
        PadDir.down => LogicalKeyboardKey.arrowDown,
        PadDir.left => LogicalKeyboardKey.arrowLeft,
        PadDir.right => LogicalKeyboardKey.arrowRight,
      };

  static PhysicalKeyboardKey _phys(PadDir d) => switch (d) {
        PadDir.up => PhysicalKeyboardKey.arrowUp,
        PadDir.down => PhysicalKeyboardKey.arrowDown,
        PadDir.left => PhysicalKeyboardKey.arrowLeft,
        PadDir.right => PhysicalKeyboardKey.arrowRight,
      };

  /// Sends [e] down the focus chain like a real key: from the focused
  /// node up through its ancestors until one handles it.
  static bool dispatchToFocus(KeyEvent e) {
    var node = FocusManager.instance.primaryFocus;
    while (node != null) {
      final h = node.onKeyEvent;
      if (h != null) {
        final r = h(node, e);
        if (r == KeyEventResult.handled) return true;
        if (r == KeyEventResult.skipRemainingHandlers) return false;
      }
      node = node.parent;
    }
    return false;
  }
}
