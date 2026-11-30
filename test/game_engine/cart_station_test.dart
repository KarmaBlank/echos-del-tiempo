import 'dart:convert';

import 'package:echos_del_tiempo/game_engine/data/mine_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/town_layout.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/cart_station_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/path_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_access.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_plan.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:flutter_test/flutter_test.dart';

// The place of the 4 × 3 cart station (mining_smithing.md § 1.8): it
// always fits, and nothing of a saved town is lost or moved for it.

TownLandmark _station(TownState s) =>
    TownPlan.landmarkOf(s, TownSpot.carts);

TownRect _rect(TownLandmark l) => TownRect(l.x, l.y, l.w, l.h);

/// The station of [s] covers nothing and can be walked to.
void _fits(TownState s) {
  final l = _station(s);
  expect((l.w, l.h), (4, 3));
  final r = _rect(l);
  for (final o in TownPlan.landmarksOf(s)) {
    if (o.spot == TownSpot.carts) continue;
    expect(_rect(o).inflate(1).overlaps(r), isFalse, reason: o.id);
  }
  for (final p in TownPlan.plaza(s)) {
    expect(p.overlaps(r), isFalse);
  }
  for (final b in s.builds) {
    expect(b.parts.any((p) => p.inflate(1).overlaps(r)), isFalse,
        reason: b.id);
  }
  expect(CartStationRules.covers(s), isNull);
  expect(s.paths.keys.any((p) => r.contains(p.$1, p.$2)), isFalse);
  expect(TownLayout.trees.any((p) => r.contains(p.$1, p.$2)), isFalse);
  expect(TownAccess.reach(s), contains(TownPlan.doorOf(r)));
  final (ox, oy) = s.origin;
  for (var y = r.y; y < r.bottom; y++) {
    for (var x = r.x; x < r.right; x++) {
      expect(TownPlan.of(s).at(x + ox, y + oy), Tile.cartYard);
    }
  }
}

/// Saved and loaded, as when opening the world.
TownState _open(TownState s) => CartStationRules.settle(
    TownState.fromJson(jsonDecode(jsonEncode(s.toJson()))));

/// [s] with paths on all its open grass.
TownState _paved(TownState s, bool Function(int x, int y) skip) {
  final (ox, oy) = s.origin;
  final plan = TownPlan.of(s);
  final old = _rect(TownLayout.oldCarts);
  final mine = _rect(_station(s));
  return s.copyWith(paths: {
    for (var y = 0; y < plan.height; y++)
      for (var x = 0; x < plan.width; x++)
        // Where a path can really be, plus under today's new station.
        if ((PathRules.tileError(s, x - ox, y - oy) == null ||
                mine.contains(x - ox, y - oy)) &&
            !old.contains(x - ox, y - oy) &&
            !skip(x - ox, y - oy))
          (x - ox, y - oy): 'stone_path',
  });
}

void main() {
  test('a new town: the layout says where, and it fits', () {
    const s = TownState();
    final l = _station(s), d = TownLayout.landmark(TownSpot.carts);
    expect((l.x, l.y), (d.x, d.y));
    _fits(s);
    _fits(_open(s));
    expect(_station(_open(s)).x, l.x);
  });

  test('a solid tile that is not used by anything else', () {
    expect(Tile.solidTiles, contains(Tile.cartYard));
    expect(MineTile.solid, isNot(contains(Tile.cartYard)));
  });

  test('only the station moves: places, signs, chests and trees stay', () {
    for (final marks in [
      <String, (int, int)>{},
      {'@carts': (28, 14)},
      {'@shop': (20, 18)},
    ]) {
      final s = const TownState().copyWith(
          marks: marks,
          sides: {for (final v in TownSide.values) v: 1});
      final t = _open(s);
      for (final o in TownLayout.landmarks) {
        if (o.spot == TownSpot.carts) continue;
        final was = marks[o.id] ?? (o.x, o.y);
        final l = TownPlan.landmarkOf(t, o.spot);
        expect((l.x, l.y), was, reason: o.id);
      }
      expect(TownPlan.rearranged(t), marks.isNotEmpty);
      _fits(t);
    }
  });

  test('it stays next to where the old one had been moved', () {
    final t = _open(const TownState().copyWith(
        marks: {'@carts': (40, 8)}, sides: {TownSide.este: 3}));
    final l = _station(t);
    expect((l.x - 40).abs() + (l.y - 8).abs(), lessThan(6));
    _fits(t);
  });

  test('paths, lights, fences, gates and trees all stay', () {
    final d = TownLayout.landmark(TownSpot.carts);
    final s = const TownState().copyWith(
      sides: {for (final v in TownSide.values) v: 1},
      paths: {(d.x, d.y): 'stone_path', (d.x + 9, d.y + 5): 'stone_path'},
      lights: [(d.x + 3, d.y + 2)],
      decor: [
        ('fence', d.x + 1, d.y + 1),
        ('fence_gate', d.x + 2, d.y + 1),
      ],
    );
    final t = _open(s);
    expect(t.paths, s.paths);
    expect(t.lights, s.lights);
    expect(t.decor, s.decor);
    expect(t.builds.length, s.builds.length);
    _fits(t);
  });

  test('once settled it never moves by itself', () {
    final d = TownLayout.landmark(TownSpot.carts);
    final s = _open(
        const TownState().copyWith(paths: {(d.x, d.y): 'stone_path'}));
    final at = _rect(_station(s));
    // Room again at the usual spot.
    final t = _open(s.copyWith(paths: const {}));
    expect((_station(t).x, _station(t).y), (at.x, at.y));
  });

  test('a full town keeps the small one, and grows it when there is room',
      () {
    final s = _paved(const TownState(), (x, y) => false);
    final t = _open(s);
    final l = _station(t);
    expect((l.w, l.h), (2, 1));
    expect((l.x, l.y), (TownLayout.oldCarts.x, TownLayout.oldCarts.y));
    expect(t.paths.length, s.paths.length);
    expect(_open(t).marks, t.marks);
    final free = _open(t.copyWith(paths: const {}));
    _fits(free);
  });

  test('a fence line with one gap is never blocked by it', () {
    // The gap is the only way to the west of the town.
    final fence = [
      for (var y = 1; y < 21; y++)
        if (y != 11 &&
            TownPlan.of(const TownState()).at(11, y) == Tile.grass)
          ('fence', 11, y),
    ];
    final s = const TownState().copyWith(decor: fence);
    final before = TownAccess.reach(TownPlan.withPlaces(s, [
      for (final l in TownPlan.landmarksOf(s))
        if (l.spot != TownSpot.carts) l,
    ]));
    final t = _open(s);
    final r = _rect(_station(t));
    expect(
        before.difference(TownAccess.reach(t)).every(
            (p) => r.contains(p.$1, p.$2)),
        isTrue);
    expect(t.decor, fence);
  });

  test('towns full of buildings, on every side', () {
    for (final side in TownSide.values) {
      var s = const TownState().copyWith(sides: {side: 2});
      for (final id in ['huerta_chica', 'lago_chico', 'huerta']) {
        for (var y = -20; y < 40; y += 3) {
          for (var x = -20; x < 50; x += 3) {
            final r = TownRules.place(s, id, x, y);
            if (r.error == null) s = r.town!;
          }
        }
      }
      final builds = s.builds.length;
      final t = _open(s);
      expect(t.builds.length, builds);
      if (_station(t).h > 1) _fits(t);
    }
  });

  test('MOVER needs the whole 4 × 3, also clear of lights and fences', () {
    final s = _open(const TownState().copyWith(sides: {TownSide.este: 2}));
    final (ox, oy) = s.origin;
    final ok = TownRules.move(s, '@carts', 38 + ox, 10 + oy);
    expect(ok.error, isNull);
    expect((_station(ok.town!).x, _station(ok.town!).y), (38, 10));
    expect(TownPlan.rearranged(ok.town!), TownPlan.rearranged(s));
    _fits(ok.town!);
    for (final t in [
      s.copyWith(lights: [(41, 12)]),
      s.copyWith(decor: [('fence', 41, 12)]),
    ]) {
      expect(TownRules.move(t, '@carts', 38 + ox, 10 + oy).error, isNotNull);
    }
    // The map edge.
    expect(
        TownRules.move(s, '@carts', TownPlan.widthOf(s) - 3, 10 + oy).error,
        isNotNull);
  });
}
