import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:gamepads/gamepads.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/proto_colors.dart';
import 'gamepad_bridge.dart';

/// Feeds [GamepadBridge.instance] from the `gamepads` plugin and draws
/// the virtual cursor over the whole app (docs/specs/controls.md §
/// "Mando"). Goes once around the app, above every route.
class GamepadScope extends StatefulWidget {
  const GamepadScope({super.key, required this.child, this.platform = true});

  final Widget child;

  /// Listen to the real controllers (off in tests: feed the bridge).
  final bool platform;

  @override
  State<GamepadScope> createState() => _GamepadScopeState();
}

class _GamepadScopeState extends State<GamepadScope> {
  StreamSubscription<NormalizedGamepadEvent>? _sub;
  StreamSubscription<GamepadConnectionEvent>? _conn;

  GamepadBridge get _bridge => GamepadBridge.instance;

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_bridge.onRealPointer);
    if (widget.platform) {
      try {
        _sub = Gamepads.normalizedEvents.listen(_onEvent, onError: (_) {});
        // A controller unplugged mid-press must not leave keys held.
        _conn = Gamepads.onDisconnected.listen((_) => _bridge.reset());
      } catch (_) {
        // No plugin on this platform: keyboard and mouse only.
      }
    }
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter
        .removeGlobalRoute(_bridge.onRealPointer);
    _sub?.cancel();
    _conn?.cancel();
    super.dispose();
  }

  void _onEvent(NormalizedGamepadEvent e) {
    if (e.button case final b?) {
      final pb = padButtonOf(b);
      if (pb != null) _bridge.button(pb, e.value >= 0.5);
    } else if (e.axis case final a?) {
      _bridge.axis(padAxisOf(a), e.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    _bridge.screen = MediaQuery.sizeOf(context);
    return Stack(children: [
      widget.child,
      Positioned.fill(
        child: IgnorePointer(
          child: ValueListenableBuilder<Offset?>(
            valueListenable: _bridge.cursor,
            builder: (_, at, __) => at == null
                ? const SizedBox.shrink()
                : CustomPaint(
                    key: const ValueKey('pad-cursor'),
                    painter: _CursorPainter(at)),
          ),
        ),
      ),
    ]);
  }
}

/// Plugin button → bridge button (`null`: unused, e.g. touchpad).
PadButton? padButtonOf(GamepadButton b) => switch (b) {
      GamepadButton.a => PadButton.a,
      GamepadButton.b => PadButton.b,
      GamepadButton.x => PadButton.x,
      GamepadButton.y => PadButton.y,
      GamepadButton.leftBumper => PadButton.leftBumper,
      GamepadButton.rightBumper => PadButton.rightBumper,
      GamepadButton.leftTrigger => PadButton.leftTrigger,
      GamepadButton.rightTrigger => PadButton.rightTrigger,
      GamepadButton.back => PadButton.back,
      GamepadButton.start => PadButton.start,
      GamepadButton.leftStick => PadButton.leftStick,
      GamepadButton.rightStick => PadButton.rightStick,
      GamepadButton.dpadUp => PadButton.dpadUp,
      GamepadButton.dpadDown => PadButton.dpadDown,
      GamepadButton.dpadLeft => PadButton.dpadLeft,
      GamepadButton.dpadRight => PadButton.dpadRight,
      _ => null,
    };

PadAxis padAxisOf(GamepadAxis a) => switch (a) {
      GamepadAxis.leftStickX => PadAxis.leftX,
      GamepadAxis.leftStickY => PadAxis.leftY,
      GamepadAxis.rightStickX => PadAxis.rightX,
      GamepadAxis.rightStickY => PadAxis.rightY,
      GamepadAxis.leftTrigger => PadAxis.leftTrigger,
      GamepadAxis.rightTrigger => PadAxis.rightTrigger,
    };

/// Pixel-art arrow (2 px cells, ink with a dark outline) at [at].
class _CursorPainter extends CustomPainter {
  _CursorPainter(this.at);

  final Offset at;

  // 1 = outline, 2 = fill.
  static const _shape = [
    '1',
    '11',
    '121',
    '1221',
    '12221',
    '122221',
    '1222221',
    '12222221',
    '12221111',
    '1211',
    '11',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    const px = 2.0;
    final outline = Paint()..color = ProtoColors.bg;
    final fill = Paint()..color = ProtoColors.gold;
    for (var y = 0; y < _shape.length; y++) {
      final row = _shape[y];
      for (var x = 0; x < row.length; x++) {
        final c = row[x];
        if (c == '0') continue;
        canvas.drawRect(
            Rect.fromLTWH(at.dx + x * px, at.dy + y * px, px, px),
            c == '1' ? outline : fill);
      }
    }
  }

  @override
  bool shouldRepaint(_CursorPainter old) => old.at != at;
}
