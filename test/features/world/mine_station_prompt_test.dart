import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/features/world/presentation/hud/tool_hud.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/profile_store.dart';
import 'package:echos_del_tiempo/game_engine/rules/mine_work_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/mining_rules.dart';
import 'package:echos_del_tiempo/netcode/contracts/net_session.dart';
import 'package:echos_del_tiempo/netcode/loopback/loopback_net_session.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../game_engine/session_test_helpers.dart';
import '../panel_test_harness.dart';

/// The cart-station spot in a mine (mining_smithing.md § 1.7): E near it
/// builds the station even with the pick in hand, and the tool prompt
/// wraps instead of truncating.
PlayerProfile _profile({int credits = 100000}) {
  final p = newProfile('Ana', 'guerrero');
  return p.copyWith(
      level: 40,
      credits: credits,
      life: p.life.copyWith(ores: {MiningRules.stationIngot: 20}));
}

Future<SessionController> _atStation(WidgetTester tester,
    {int credits = 100000}) async {
  final c = await pumpPanel(tester,
      profile: _profile(credits: credits),
      engine: sessionEngine(zones: true),
      build: (v, c) => Align(
          alignment: Alignment.bottomCenter,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ToolPrompt(controller: c),
            ToolHud(controller: c, profile: v.me!.profile),
          ])));
  expect(c.travelPlace(kBosque), isTrue);
  expect(c.travelMine(0), isTrue);
  final (sx, sy) = c.mineLevel!.station;
  // Diagonal, one tile off and not facing it: still in reach.
  c.teleport((sx + 1.5) * 16, (sy + 1.5) * 16);
  await tester.pumpAndSettle();
  return c;
}

void main() {
  testWidgets('E at the station spot builds it with the pick in hand',
      (tester) async {
    final c = await _atStation(tester);
    expect(c.mineHand, MineHand.pick);
    expect(c.mineStationSpot, isNotNull);
    expect(c.toolPrompt, contains('₵${MiningRules.t.i('stationGold')}'));
    final swing = c.lastSwingMs;
    expect(c.mineUse(), isTrue);
    // A held E right after never turns into swings.
    c.holdStart();
    c.holdRepeat();
    c.holdRelease();
    expect(c.mineState.station, isTrue);
    expect(c.lastSwingMs, swing);
    expect(c.session!.players[c.localId]!.profile.credits,
        100000 - MiningRules.t.i('stationGold'));
  });

  testWidgets('G on level 2: the price has the pick, and says what is missing',
      (tester) async {
    final cost = MineWorkRules.hireCost(1);
    final c = await _atStation(tester, credits: cost.gold - 50);
    final below = MiningRules.placeOf(kBosque, 0, 1);
    c.debugTown((t) =>
        t.copyWith(mines: {below: const MineLevelState(station: true)}));
    expect(c.travelMine(null, down: true), isTrue);
    await tester.pumpAndSettle();
    expect(c.session!.place, below);
    final (sx, sy) = c.mineLevel!.station;
    c.teleport((sx + 0.5) * 16, (sy + 1.5) * 16);
    await tester.pumpAndSettle();
    expect(c.toolPrompt, contains('₵${cost.gold} + '));
    expect(c.hireMiner(), isFalse);
    expect(c.actionNotice!.$2, contains('nivel 2'));
    expect(c.actionNotice!.$2, contains('₵50'));
    expect(c.mineState.miners, isEmpty);
  });

  testWidgets('without the gold E says what is missing and does not swing',
      (tester) async {
    final c = await _atStation(tester, credits: 0);
    final swing = c.lastSwingMs;
    expect(c.mineUse(), isFalse);
    expect(c.mineState.station, isFalse);
    expect(c.lastSwingMs, swing);
    expect(c.actionNotice!.$2,
        'Para la estación te falta: ₵${MiningRules.t.i('stationGold')}');
  });

  testWidgets('the tool prompt wraps with the gold coin, never truncated',
      (tester) async {
    await _atStation(tester);
    final prompt = find.byKey(const ValueKey('hud-tool-prompt'));
    expect(prompt, findsOneWidget);
    expect(find.descendant(of: prompt, matching: find.byKey(DsGold.coinKey)),
        findsOneWidget);
    for (final p in tester.renderObjectList<RenderParagraph>(
        find.descendant(of: prompt, matching: find.byType(RichText)))) {
      expect(p.didExceedMaxLines, isFalse);
      expect(p.text.toPlainText(), isNot(contains('…')));
    }
    final w = tester.widget<DsGoldText>(prompt);
    expect(w.maxLines, isNull);
  });

  // Another mine, on a deeper level, with the host's three miners above.
  test('a guest gets the prompt, the notice and the station', () async {
    final hub = LoopbackHub();
    final all = <SessionController>[];
    String? code;
    for (final (name, gold) in [
      ('Ana', 100000),
      ('Beto', 100000),
      ('Caro', 0),
    ]) {
      final p = _profile(credits: gold).copyWith(name: name);
      final net = LoopbackNetSession(hub);
      await net.connect(SessionConfig(profile: p, roomCode: code));
      code ??= net.roomCode;
      final c = SessionController(
          engine: sessionEngine(zones: true),
          store: InMemoryProfileStore(p),
          clock: const SessionClock(autoStart: false),
          net: net);
      all.add(c);
      await c.start();
    }
    final [host, guest, poor] = all;
    Future<void> tick() async {
      for (var i = 0; i < 4; i++) {
        for (final c in all.skip(1)) {
          c.advance(0.05);
        }
        await pumpEventQueue();
        host.advance(0.05);
        await pumpEventQueue();
      }
    }

    await tick();
    expect(host.travelPlace(kBosque), isTrue);
    await tick();
    expect(host.travelMine(1), isTrue);
    await tick();
    final top = host.session!.place!;
    host.debugTown((t) =>
        t.copyWith(mines: {top: const MineLevelState(station: true)}));
    await tick();
    for (var i = 0; i < 3; i++) {
      expect(host.hireMiner(), isTrue);
      await tick();
    }
    final below = MiningRules.placeOf(kBosque, 1, 1);
    expect(host.travelMine(null, down: true), isTrue);
    await tick();
    for (final c in [guest, poor]) {
      expect(c.session!.place, below);
      final (sx, sy) = c.mineLevel!.station;
      c.teleport((sx + 0.5) * 16, (sy + 1.5) * 16);
    }
    await tick();
    expect(guest.town.mine(top).miners, hasLength(3));
    expect(poor.toolPrompt, contains('₵'));
    expect(poor.mineUse(), isFalse);
    expect(poor.actionNotice!.$2, contains('₵'));
    expect(guest.toolPrompt, contains('₵'));
    guest.mineUse();
    await tick();
    expect(host.town.mine(below).station, isTrue);
    expect(guest.mineState.station, isTrue);
    for (final c in all.reversed) {
      c.dispose();
    }
  });
}
