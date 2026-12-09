import 'package:echos_del_tiempo/app/input/gamepad_bridge.dart';
import 'package:echos_del_tiempo/app/widgets/menu_focus.dart';
import 'package:echos_del_tiempo/features/world/presentation/map/map_game.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('PadState', () {
    test('deadzone zeroes drift and rescales the rest', () {
      expect(PadState.applyDeadzone(0.2), 0);
      expect(PadState.applyDeadzone(-0.24), 0);
      expect(PadState.applyDeadzone(1), 1);
      expect(PadState.applyDeadzone(-1), -1);
      expect(PadState.applyDeadzone(0.625), closeTo(0.5, 1e-9));
    });

    test('move: D-pad wins, stick y is flipped to screen space', () {
      final s = PadState();
      s.setAxis(PadAxis.leftX, 1);
      s.setAxis(PadAxis.leftY, 1); // up
      expect(s.move, (1.0, -1.0));
      s.setButton(PadButton.dpadDown, true);
      expect(s.move, (0.0, 1.0));
    });

    test('dir: dominant stick axis past the threshold', () {
      final s = PadState();
      s.setAxis(PadAxis.leftX, 0.4);
      expect(s.dir, isNull);
      s.setAxis(PadAxis.leftY, -0.8);
      expect(s.dir, PadDir.down);
      s.setAxis(PadAxis.leftX, -0.9);
      expect(s.dir, PadDir.left);
    });

    test('analog triggers press their button once', () {
      final s = PadState();
      expect(s.setAxis(PadAxis.rightTrigger, 0.7),
          (PadButton.rightTrigger, true));
      expect(s.setAxis(PadAxis.rightTrigger, 0.9), isNull);
      expect(s.setAxis(PadAxis.rightTrigger, 0.1),
          (PadButton.rightTrigger, false));
    });
  });

  test('PadRepeat: one step, then repeats after the delay', () {
    final r = PadRepeat(delay: 0.3, interval: 0.1);
    expect(r.update(PadDir.up, 0), [(PadDir.up, false)]);
    expect(r.update(PadDir.up, 0.2), isEmpty);
    expect(r.update(PadDir.up, 0.15), [(PadDir.up, true)]);
    expect(r.update(PadDir.up, 0.21), [(PadDir.up, true), (PadDir.up, true)]);
    expect(r.update(null, 0.1), isEmpty);
    expect(r.update(PadDir.left, 0), [(PadDir.left, false)]);
  });

  group('GamepadBridge mapping', () {
    late List<KeyEvent> sent;
    late GamepadBridge b;
    setUp(() {
      sent = [];
      b = GamepadBridge(
          sink: (e) {
            sent.add(e);
            return true;
          },
          autoTick: false);
    });

    String keys() => sent
        .map((e) =>
            '${e is KeyDownEvent ? 'v' : e is KeyUpEvent ? '^' : 'r'}'
            '${e.logicalKey.keyLabel}')
        .join(' ');

    testWidgets('buttons send their keys', (tester) async {
      for (final p in [
        PadButton.a,
        PadButton.b,
        PadButton.y,
        PadButton.leftBumper,
        PadButton.rightBumper,
        PadButton.start,
        PadButton.back,
      ]) {
        b.button(p, true);
        b.button(p, false);
      }
      expect(
          keys(),
          'v  ^  vEscape ^Escape vI ^I vQ ^Q vE ^E '
          'vEscape ^Escape vC ^C');
    });

    testWidgets('X sends R (used: no right-click)', (tester) async {
      b.button(PadButton.x, true);
      b.button(PadButton.x, false);
      expect(keys(), 'vR ^R');
    });

    testWidgets('held D-pad repeats arrows and releases', (tester) async {
      b.button(PadButton.dpadDown, true);
      b.tick(0.2);
      b.tick(0.2);
      b.button(PadButton.dpadDown, false);
      expect(keys(), 'vArrow Down rArrow Down ^Arrow Down');
    });

    testWidgets('A held is the interact hold', (tester) async {
      b.button(PadButton.a, true);
      expect(b.confirmHeld, isTrue);
      b.button(PadButton.a, false);
      expect(b.confirmHeld, isFalse);
    });

    testWidgets('right stick shows the cursor; B hides it', (tester) async {
      b.axis(PadAxis.rightX, 1);
      expect(b.cursor.value, isNotNull);
      final x0 = b.cursor.value!.dx;
      b.tick(0.1);
      expect(b.cursor.value!.dx, greaterThan(x0));
      b.axis(PadAxis.rightX, 0);
      b.button(PadButton.b, true);
      expect(b.cursor.value, isNull);
      expect(sent, isEmpty);
    });
  });

  testWidgets('pad navigates a menu through the focus system',
      (tester) async {
    final bridge = GamepadBridge(autoTick: false);
    final tapped = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FocusGrid(
          count: 4,
          columns: 2,
          keyPrefix: 'cell-',
          onActivate: tapped.add,
          cell: (_, i, f) => SizedBox(width: 40, height: 40, child: Text('$i')),
        ),
      ),
    ));
    Focus.of(tester.element(find.text('0'))).requestFocus();
    await tester.pump();
    bridge.button(PadButton.dpadRight, true);
    bridge.button(PadButton.dpadRight, false);
    await tester.pump();
    bridge.axis(PadAxis.leftY, -1); // stick down
    bridge.axis(PadAxis.leftY, 0);
    await tester.pump();
    bridge.button(PadButton.a, true);
    bridge.button(PadButton.a, false);
    expect(tapped, [3]);
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.traditional);
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic;
  });

  testWidgets('pad moves the overworld player (map input)', (tester) async {
    final old = GamepadBridge.instance;
    final bridge = GamepadBridge.instance = GamepadBridge(
        sink: (_) => false, autoTick: false);
    addTearDown(() => GamepadBridge.instance = old);
    expect(MapGame.keyboardInput(), (0.0, 0.0));
    bridge.axis(PadAxis.leftX, -1);
    expect(MapGame.keyboardInput(), (-1.0, 0.0));
    bridge.axis(PadAxis.leftX, 0);
    bridge.button(PadButton.dpadUp, true);
    expect(MapGame.keyboardInput(), (0.0, -1.0));
    bridge.button(PadButton.a, true);
    expect(MapGame.pickupHeld(), isTrue);
  });
}
