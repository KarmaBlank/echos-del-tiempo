import 'dart:convert';

import 'package:echos_del_tiempo/game_engine/data/eco_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/atlas.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/rules/rift_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/session_engine.dart';
import 'package:echos_del_tiempo/game_engine/serialization/json_read.dart';
import 'package:echos_del_tiempo/game_engine/serialization/session_json.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ecos_session_test.dart' show endgamer, lobby, openEco, testEco;
import 'session_test_helpers.dart';

// Grietas del Tiempo del Atlas (docs/specs/ecos_atlas.md § 5.4).

const _path = ['gratis', 'potencia', 'templado', 'grieta'];

MissionItem? _rift(GameSession s) => s.mission!.items
    .where((i) => i.kind == MissionItemKind.rift)
    .firstOrNull;

/// Opens an Echo with the rift nodes [nodes] and an Echo roll of [roll].
GameSession _eco(SessionEngine e, List<String> nodes) {
  var s = lobby(e, [
    endgamer('Ana', ecos: [testEco])
  ]);
  s = e.setAtlas(s, nodes).state;
  return openEco(e, s);
}

/// Touches the rift and keeps killing its waves until it closes.
GameSession _clear(SessionEngine e, GameSession s,
    {(double, double)? home, int maxTicks = 4000}) {
  final it = _rift(s)!;
  final p0 = s.players['p0']!;
  final (hx, hy) = home ?? (p0.x, p0.y);
  if (s.mission!.rift == null) {
    s = moveTo(e, s, 'p0', it.x, it.y);
    s = e.tick(s, 0.05).state;
  }
  expect(s.mission!.rift, isNotNull, reason: 'touching starts it');
  // Away from the rift, so the waves never reach the party.
  s = moveTo(e, s, 'p0', hx, hy);
  for (var i = 0; i < maxTicks && !_rift(s)!.done; i++) {
    for (final id in s.mission!.rift?.enemyIds ?? const <int>[]) {
      s.mission!.enemy(id)!.alive = false;
    }
    s = e.tick(s, 0.05).state;
    expect(s.mode, SessionMode.field, reason: 'the waves were killed');
  }
  return s;
}

void main() {
  group('RiftRules', () {
    test('appears only with the node, by chance', () {
      expect(RiftRules.appears(AtlasEffects.none, 0), isFalse);
      const fx = AtlasEffects(rift: 0.5);
      expect(RiftRules.appears(fx, 0.49), isTrue);
      expect(RiftRules.appears(fx, 0.5), isFalse);
    });

    test('waves by time, capped', () {
      expect(RiftRules.wavesDue(kRiftNormal, 0), 1);
      expect(RiftRules.wavesDue(kRiftNormal, 11.9), 1);
      expect(RiftRules.wavesDue(kRiftNormal, 12), 2);
      expect(RiftRules.wavesDue(kRiftNormal, 999), 3);
      expect(RiftRules.wavesDue(kRiftMajor, 999), 5);
    });

    test('the Greater Rift ends with an elite and drops more gold', () {
      expect(RiftRules.waveOf(kRiftNormal, 2).elite, isFalse);
      expect(RiftRules.waveOf(kRiftMajor, 3).elite, isFalse);
      expect(RiftRules.waveOf(kRiftMajor, 4), (normal: 2, elite: true));
      expect(kRiftMajor.chests.where((c) => c == ChestTier.oro).length,
          greaterThan(kRiftNormal.chests.where((c) => c == ChestTier.oro)
              .length));
    });

    test('clears with every wave out and dead', () {
      final r = RiftEvent(itemId: 0, wave: 2, enemyIds: [1, 2]);
      expect(RiftRules.cleared(r, kRiftNormal, (_) => false), isFalse);
      r.wave = 3;
      expect(RiftRules.cleared(r, kRiftNormal, (id) => id == 2), isFalse);
      expect(RiftRules.cleared(r, kRiftNormal, (_) => false), isTrue);
    });
  });

  group('in the Echo', () {
    test('without the node there is never a rift', () {
      final s = _eco(sessionEngine(zones: true, ecoRandom: () => 0), []);
      expect(_rift(s), isNull);
    });

    test('with the node and a lucky roll: one rift on a walkable spot', () {
      final e = sessionEngine(zones: true, ecoRandom: () => 0);
      final s = _eco(e, _path);
      final it = _rift(s)!;
      expect(it.done, isFalse);
      expect(
          s.mission!.enemies.any((en) => en.homeX == it.x && en.homeY == it.y),
          isTrue,
          reason: 'at the home of a normal group');
    });

    test('touch → timed waves → closes and drops plata + oro', () {
      final e = sessionEngine(zones: true, ecoRandom: () => 0);
      var s = _eco(e, _path);
      final before = s.mission!.items.length;
      final foes = s.mission!.enemies.length;
      s = _clear(e, s);
      final m = s.mission!;
      expect(_rift(s)!.done, isTrue);
      expect(m.rift, isNull);
      final chests = m.items.skip(before);
      expect([for (final c in chests) c.tier], kRiftNormal.chests);
      expect(chests.every((c) => c.kind == MissionItemKind.chest), isTrue);
      expect(m.enemies.length - foes, kRiftNormal.waves * kRiftNormal.groups);
    });

    test('Greater Rift: 5 waves, an elite at the end, 3 gold chests', () {
      final e = sessionEngine(zones: true, ecoRandom: () => 0);
      var s = _eco(e, [..._path, 'grietamayor']);
      expect(_rift(s)!.tier, ChestTier.oro, reason: 'marks a Greater Rift');
      final before = s.mission!.items.length;
      final it = _rift(s)!;
      final p0 = s.players['p0']!;
      final home = (p0.x, p0.y);
      s = moveTo(e, s, 'p0', it.x, it.y);
      s = e.tick(s, 0.05).state;
      final r = s.mission!.rift!;
      expect(r.major, isTrue);
      expect(r.wave, 1);
      expect(r.enemyIds, hasLength(2));
      s = _clear(e, s, home: home);
      expect(
          s.mission!.enemies.where((en) => en.elite && !en.alive).length,
          greaterThanOrEqualTo(1),
          reason: 'the last wave brings an elite');
      expect([for (final c in s.mission!.items.skip(before)) c.tier],
          kRiftMajor.chests);
    });

    test('the clock only runs on the rift floor in the field', () {
      expect(
          RiftRules.clockRuns(field: true, partyFloor: 0, riftFloor: 1),
          isFalse);
      expect(
          RiftRules.clockRuns(field: true, partyFloor: 1, riftFloor: 1),
          isTrue);
    });

    test('snapshot with an active rift: round trip', () {
      final e = sessionEngine(zones: true, ecoRandom: () => 0);
      var s = _eco(e, [..._path, 'grietamayor']);
      final it = _rift(s)!;
      s = moveTo(e, s, 'p0', it.x, it.y);
      s = e.tick(s, 0.05).state;
      expect(s.mission!.rift, isNotNull);
      final j = const SessionJson().toJson(s);
      final back =
          const SessionJson().fromJson(asJson(jsonDecode(jsonEncode(j))));
      expect(jsonEncode(const SessionJson().toJson(back)), jsonEncode(j));
      expect(back.mission!.rift!.major, isTrue);
      expect(back.mission!.rift!.enemyIds, s.mission!.rift!.enemyIds);
    });
  });
}
