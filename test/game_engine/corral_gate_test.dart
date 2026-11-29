import 'dart:convert';

import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/animal_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/cozy_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/map_generator.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_access.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

/// The corral gate looks for a free side (docs/specs/animals.md § 3.1).
void main() {
  const wide = TownState(sides: {TownSide.este: 2, TownSide.sur: 2});

  /// The town with a [kind], with every possible gate free.
  (TownState, TownBuild) ranch(String kind) {
    for (var y = 2; y < 80; y++) {
      for (var x = 2; x < 90; x++) {
        final r = TownRules.place(wide, kind, x, y);
        if (r.town == null) continue;
        final s = r.town!, b = s.build(r.id!)!;
        final walk = TownAccess.reach(s);
        if (TownAccess.gateOf(s, b) == AnimalRules.usualGate(b) &&
            AnimalRules.gateSpots(b).every((g) =>
                walk.contains(g.$2) &&
                CozyRules.decorError(s, g.$2.$1, g.$2.$2) == null)) {
          return (s, b);
        }
      }
    }
    throw StateError('no open spot for $kind');
  }

  TownState cover(TownState s, Iterable<(int, int)> at,
          [String id = 'fence']) =>
      s.copyWith(decor: [...s.decor, for (final (x, y) in at) (id, x, y)]);

  for (final kind in ['gallinero', 'establo']) {
    test('$kind: the gate goes to the next free side and back', () {
      final (s, b) = ranch(kind);
      final spots = AnimalRules.gateSpots(b);
      final bb = b.bounds;
      expect(spots.first.$1, AnimalRules.usualGate(b));
      expect(spots.map((g) => g.$1).toSet(), hasLength(spots.length));
      for (final what in ['fence', 'tree_bosque', 'pot', 'scarecrow']) {
        for (var n = 0; n < spots.length; n++) {
          final t = cover(s, spots.take(n).map((g) => g.$2), what);
          final gate = TownAccess.gateOf(t, b);
          expect(gate, spots[n].$1, reason: '$what $n');
          // One can stand in the gate, right outside it and right inside.
          final map = MapGenerator.townOf(t);
          final (ox, oy) = t.origin;
          final (_, out) = spots[n];
          final inside = (2 * gate.$1 - out.$1, 2 * gate.$2 - out.$2);
          for (final (x, y) in [out, gate, inside]) {
            expect(WorldRules.isSolid(map, x + ox, y + oy), isFalse,
                reason: '$what $n ($x, $y)');
          }
          expect(AnimalRules.pastureTiles(b), contains(inside));
          // Every other piece of the yard's border is solid.
          final fence = TownAccess.fenceTiles(t, b);
          expect(fence, isNot(contains(gate)));
          expect(MapGenerator.fenceSolids(t), containsAll(fence));
          // Guests read the same town and get the same gate.
          final guest = TownState.fromJson(jsonDecode(jsonEncode(t.toJson())));
          expect(TownAccess.gateOf(guest, guest.build(b.id)!), gate);
        }
      }
      expect(TownAccess.gateOf(s, b), AnimalRules.usualGate(b));
      // Never a corner.
      for (final (g, _) in spots) {
        expect(
            (g.$1 == bb.x || g.$1 == bb.right - 1) &&
                (g.$2 == bb.y || g.$2 == bb.bottom - 1),
            isFalse);
      }
    });
  }

  test('a ring of fences far away counts; a gate in it opens it', () {
    final (s, b) = ranch('gallinero');
    final r = b.bounds.inflate(1);
    final ring = {
      for (var x = r.x; x < r.right; x++) ...[(x, r.y), (x, r.bottom - 1)],
      for (var y = r.y; y < r.bottom; y++) ...[(r.x, y), (r.right - 1, y)],
    };
    final shut = cover(s, ring);
    expect(TownAccess.gates(shut)[b.id], isNull);
    // Closed in by an old save: nothing breaks and edits still work.
    expect(TownAccess.gateOf(shut, b), AnimalRules.usualGate(b));
    expect(TownAccess.closesGate(shut, shut), isNull);
    // A light or a pot right outside is still better than no way in.
    expect(TownAccess.gates(cover(s, ring, 'pot'))[b.id], isNotNull);
    final (_, out) = AnimalRules.gateSpots(b).last;
    final open = shut.copyWith(decor: [
      for (final d in shut.decor)
        if ((d.$2, d.$3) != out) d,
      ('fence_gate', out.$1, out.$2),
    ]);
    expect(TownAccess.gates(open)[b.id], AnimalRules.gateSpots(b).last.$1);
  });

  test('closing the last way in is refused, with the reason', () {
    final (s, b) = ranch('gallinero');
    final outs = [for (final g in AnimalRules.gateSpots(b)) g.$2];
    final last = outs.removeLast();
    final t = cover(s, outs);
    for (final id in ['fence', 'tree_bosque']) {
      expect(CozyRules.decorError(t, last.$1, last.$2, id: id),
          'Deja un corral sin entrada');
    }
    expect(CozyRules.decorError(t, last.$1, last.$2, id: 'fence_gate'), isNull);
    // Moving a piece that already closed another side is fine or not
    // depending on what it opens.
    expect(
        CozyRules.decorError(t, last.$1, last.$2,
            id: 'fence', ignore: outs.first),
        isNull);
    // Nor a corral nobody could enter.
    final without = t.copyWith(
        builds: [...t.builds.where((o) => o.id != b.id)],
        decor: [...t.decor, ('fence', last.$1, last.$2)]);
    final (ox, oy) = t.origin;
    expect(
        TownRules.place(without, 'gallinero', b.bounds.x + ox, b.bounds.y + oy)
            .error,
        'Ahí no se puede entrar al corral');
  });

  test('whoever stands where the gate closes is moved off the fence', () {
    final (town, b) = ranch('gallinero');
    final e = sessionEngine();
    final s = e
        .addPlayer(e.create(), 'p0',
            newProfile('Ana', 'guerrero').copyWith(credits: 1000))!
        .state;
    s.town = town;
    final (ox, oy) = town.origin;
    final (gate, out) = AnimalRules.gateSpots(b).first;
    s.players['p0']!
      ..x = (gate.$1 + ox + 0.5) * 16
      ..y = (gate.$2 + oy + 0.5) * 16;
    final after = act(
        e,
        act(e, s, 'p0', const TownAction(TownOp.lock)),
        'p0',
        TownAction(TownOp.place,
            id: 'fence', x: out.$1 + ox, y: out.$2 + oy));
    expect(TownAccess.gateOf(after.town, b), AnimalRules.gateSpots(b)[1].$1);
    final p = after.players['p0']!;
    expect(WorldRules.collides(e.mapFor(after), p.x, p.y), isFalse);
  });
}
