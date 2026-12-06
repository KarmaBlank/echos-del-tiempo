import 'package:echos_del_tiempo/game_engine/rules/fishing_minigame.dart';
import 'package:echos_del_tiempo/game_engine/rules/fishing_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// Gets [g] to the hooking phase (cast, wait, bite, press).
void _hooked(FishingMinigame g) {
  g.press();
  g.tick(0.5);
  g.release();
  for (var i = 0; i < 400 && g.phase != FishPhase.bite; i++) {
    g.tick(0.05);
  }
  expect(g.phase, FishPhase.bite);
  g.press();
  expect(g.phase, FishPhase.hooking);
}

void main() {
  test('the legendary is a harder variant of the same minigame', () {
    final normal = FishingMinigame(() => 0.5);
    _hooked(normal);
    normal.hook(const FishCatch('', 0));
    final zone = normal.zoneSize;

    final g = FishingMinigame(() => 0.5);
    _hooked(g);
    g.hookLegend();
    expect(g.legend, isTrue);
    expect(g.phase, FishPhase.reel);
    expect(g.zoneSize, lessThan(zone));
  });

  test('legend rounds go to the host and the fight goes on until it ends',
      () {
    final g = FishingMinigame(() => 0.5);
    _hooked(g);
    g.hookLegend();
    g.release();
    // Never holding: the zone sits at the bottom, rounds are lost.
    var lunged = false;
    for (var i = 0; i < 300; i++) {
      g.tick(0.02);
      lunged |= g.lunging;
    }
    expect(lunged, isTrue, reason: 'the fish fights back');
    expect(g.legendResults, isNotEmpty);
    expect(g.legendResults.every((r) => !r), isTrue);
    expect(g.phase, FishPhase.reel, reason: 'rounds, not the fight');
    g.endLegend(false);
    expect(g.phase, FishPhase.lost);
  });

  test('a caught legendary ends the minigame as won', () {
    final g = FishingMinigame(() => 0.5);
    _hooked(g);
    g.hookLegend();
    g.endLegend(true);
    expect(g.phase, FishPhase.won);
  });
}
