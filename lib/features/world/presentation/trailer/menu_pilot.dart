import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../../../combat/presentation/battle_command_window.dart';
import '../../../combat/presentation/battle_screen.dart';

/// Plays the player's battle turns through the command menu, with the
/// pauses of a person reading it (scene_director.md § 4): a look at the
/// options, a target change now and then, a skill, and the ULT once it
/// is charged. Keys go to [BattleViewState.handleKey], as a keyboard's.
class MenuPilot {
  MenuPilot(this.log, {this.ult = false, this.strike = false});

  final void Function(String) log;

  /// Goes straight for the first skill (one strong blow).
  final bool strike;

  /// The player's own ULT is the scene's final blow.
  final bool ult;
  final _rng = math.Random(7);
  Timer? _timer;
  bool _busy = false;
  int _turn = 0;

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
  }

  void stop() => _timer?.cancel();

  Future<void> _tick() async {
    final v = BattleViewState.live;
    if (_busy || v == null || !v.awaitingCommand) return;
    _busy = true;
    try {
      await _play(v);
    } finally {
      _busy = false;
    }
  }

  Future<void> _wait(double s) => Future<void>.delayed(
      Duration(milliseconds: (s * 1000 * (0.85 + _rng.nextDouble() * 0.3)).round()));

  /// Sends [key] if the turn is still ours; false once it is gone.
  bool _key(BattleViewState v, LogicalKeyboardKey key) {
    if (!v.mounted || !v.awaitingCommand) return false;
    v.handleKey(key);
    return true;
  }

  Future<void> _toCategory(BattleViewState v, BattleCategory c) async {
    for (var i = 0; i < 6 && v.mounted && v.category != c; i++) {
      final right = c.index > v.category.index;
      if (!_key(v, right ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft)) {
        return;
      }
      await _wait(0.5);
    }
  }

  Future<void> _play(BattleViewState v) async {
    final t = _turn++;
    if (strike) {
      await _wait(0.35);
      log('menu: strike');
      await _toCategory(v, BattleCategory.skills);
      // Up twice, past the taunt: the light spear, the big one.
      _key(v, LogicalKeyboardKey.arrowUp);
      await _wait(0.25);
      _key(v, LogicalKeyboardKey.arrowUp);
      await _wait(0.3);
      _key(v, LogicalKeyboardKey.enter);
      await _wait(0.5);
      return;
    }
    // A breath on the new turn: the menu just came up.
    await _wait(0.9);
    if (ult && v.actingUlt >= 100) {
      log('menu: ult');
      await _toCategory(v, BattleCategory.ultimate);
      await _wait(0.7);
      _key(v, LogicalKeyboardKey.enter);
      await _wait(0.6);
      // A ULT list asks once more; a direct ULT already left the turn.
      _key(v, LogicalKeyboardKey.enter);
      return;
    }
    switch (t % 3) {
      case 0:
        // Attack, after switching to the other target.
        log('menu: attack');
        await _toCategory(v, BattleCategory.weapon);
        _key(v, LogicalKeyboardKey.tab);
        await _wait(0.7);
        _key(v, LogicalKeyboardKey.enter);
      case 1:
        // A look down the skills, back to the first (a strike).
        log('menu: skill');
        await _toCategory(v, BattleCategory.skills);
        await _wait(0.5);
        _key(v, LogicalKeyboardKey.arrowDown);
        await _wait(0.55);
        _key(v, LogicalKeyboardKey.arrowUp);
        await _wait(0.6);
        _key(v, LogicalKeyboardKey.enter);
      default:
        // Down to read the next row, back up, attack.
        log('menu: look, attack');
        await _toCategory(v, BattleCategory.weapon);
        _key(v, LogicalKeyboardKey.arrowDown);
        await _wait(0.55);
        _key(v, LogicalKeyboardKey.arrowUp);
        await _wait(0.6);
        _key(v, LogicalKeyboardKey.enter);
    }
  }
}
