import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/cozy_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/farm_skills.dart';
import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/cozy_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/goods_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/map_generator.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/tree_rules.dart';
import 'package:echos_del_tiempo/game_engine/serialization/action_json.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

/// Axe, tree seeds and town trees (docs/specs/cozy_life.md § 3.1).
void main() {
  const w = BiomeLayout.width, h = BiomeLayout.height;

  test('talar todo lo suelto no abre el borde ni huecos cerrados', () {
    for (final seed in [0, 7, 4242]) {
      BiomeRegions.bind(seed);
      for (final lay in kBiomeLayouts.values) {
        expect(lay.looseTrees, isNotEmpty, reason: lay.id);
        final rows = lay.rows(const {}, lay.looseTrees);
        final seen = List.filled(w * h, false);
        final q = [lay.mainPath.first.$2 * w + lay.mainPath.first.$1];
        seen[q.first] = true;
        for (var i = 0; i < q.length; i++) {
          final x = q[i] % w, y = q[i] ~/ w;
          for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
            final nx = x + dx, ny = y + dy;
            if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
            final k = ny * w + nx;
            if (seen[k] || !Tile.isWalkable(rows[ny][nx])) continue;
            seen[k] = true;
            q.add(k);
          }
        }
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            final edge = x < 2 || x >= w - 2 || y < 2 || y >= h - 1;
            if (edge) {
              expect(rows[y][x], lay.rows(const {})[y][x],
                  reason: 'edge of ${lay.id}');
            } else if (Tile.isWalkable(rows[y][x]) &&
                !lay.looseTrees.contains(y * w + x)) {
              expect(seen[y * w + x], isTrue,
                  reason: '${lay.id} seed $seed: $x,$y');
            }
          }
        }
      }
    }
    BiomeRegions.bind(0);
  });

  // The old bug: some interior trees gave neither the cursor nor the
  // prompt.
  test('todo árbol o mata se tala o dice por qué no', () {
    for (final seed in [0, 7, 4242]) {
      BiomeRegions.bind(seed);
      for (final l in kBiomeLayouts.values) {
        final m = GameMap(
            width: w,
            height: h,
            rows: l.rows(const {}),
            theme: 'bosque_ext',
            spawn: const WorldPoint(0, 0),
            lobby: true);
        const none = TownState();
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            final tile = m.tileAt(x, y);
            if (tile != Tile.tree && tile != Tile.forage) continue;
            final cut = TreeRules.choppable(none, l, x, y) != null;
            final at = '${l.id} seed $seed: $x,$y';
            if (tile == Tile.tree) {
              expect(cut, !BiomeLayout.isFrame(x, y), reason: at);
            }
            expect(TreeRules.chopBlock(none, l, m, x, y) == null, cut,
                reason: at);
          }
        }
      }
    }
    BiomeRegions.bind(0);
  });

  test('lo talado se guarda, se empaqueta y se limpia con otro plano', () {
    final packed = TreeRules.pack({0, 9, w * h - 1});
    expect(TreeRules.unpack(packed), {0, 9, w * h - 1});
    expect(TreeRules.unpack('???'), isEmpty);
    expect(TreeRules.unpack('AAAA'), isEmpty);
    final town = TownState(felled: {kBosque: packed, kRuinas: packed});
    expect(TownState.fromJson(town.toJson()).felled, town.felled);
    expect(town.farmJson(place: kBosque, allMaps: false)['fl'],
        {kBosque: packed});
    expect(BiomeRegions.migrate(town).felled, isEmpty);
    final f = FarmSkills(axe: true, treeSeeds: const {kBosque: 2, 'x': 1});
    expect(f.treeSeeds, {kBosque: 2});
    expect(FarmSkills.fromJson(f.toJson()), f);
    expect(FarmSkills.fromJson(FarmSkills.initial.toJson()).axe, isFalse);
    for (final op in [CozyOp.chop, CozyOp.buyAxe]) {
      final a = ActionJson.fromJson(ActionJson.toJson(CozyAction(op, x: 1, y: 2)))
          as CozyAction;
      expect((a.op, a.x, a.y), (op, 1, 2));
    }
  });

  test('anfitrión: comprar, talar una sola vez y solo lo suelto', () {
    final e = sessionEngine(zones: true);
    var s = e
        .addPlayer(e.create(), 'p0',
            newProfile('Ana', 'guerrero').copyWith(credits: 1000))!
        .state;
    s = act(e, s, 'p0', const CozyAction(CozyOp.buyAxe));
    expect(s.players['p0']!.profile.credits, 1000 - TreeRules.axeCost);
    expect(e.apply(s, 'p0', const CozyAction(CozyOp.buyAxe)), isNull);
    final noAxe = FarmSkills.initial;
    s = act(e, s, 'p0', const TravelAction(kBosque));
    final lay = biomeLayout(s.place)!;
    final map = e.mapFor(s);
    (int, int)? at(bool Function(int x, int y) ok) {
      for (var y = 2; y < h - 2; y++) {
        for (var x = 2; x < w - 2; x++) {
          if (ok(x, y) && Tile.isWalkable(map.tileAt(x, y + 1))) return (x, y);
        }
      }
      return null;
    }

    final (x, y) = at((x, y) => lay.looseTrees.contains(y * w + x))!;
    final chop = CozyAction(CozyOp.chop, x: x, y: y);
    expect(e.apply(s, 'p0', chop), isNull, reason: 'far');
    s = moveTo(e, s, 'p0', (x + 0.5) * 16, (y + 1.5) * 16);
    final bare = s.copy();
    final p = bare.players['p0']!;
    p.profile = p.profile
        .copyWith(life: p.profile.life.copyWith(farm: noAxe));
    expect(e.apply(bare, 'p0', chop), isNull, reason: 'no axe');
    s = act(e, s, 'p0', chop);
    expect(e.mapFor(s).tileAt(x, y), Tile.grass);
    expect(e.apply(s, 'p0', chop), isNull, reason: 'already gone');

    final bound = at((x, y) =>
        map.tileAt(x, y) == Tile.tree && !lay.looseTrees.contains(y * w + x));
    if (bound case (final bx, final by)) {
      final s2 = moveTo(e, s, 'p0', (bx + 0.5) * 16, (by + 1.5) * 16);
      expect(e.apply(s2, 'p0', CozyAction(CozyOp.chop, x: bx, y: by)), isNull,
          reason: 'boundary');
    }

    // A cut bush keeps its index, but can't be gathered.
    final i = lay.forage.indexWhere((f) =>
        kForageKinds[f.kind].cls != ForageClass.echoBloom &&
        Tile.isWalkable(map.tileAt(f.x, f.y + 1)));
    final f = lay.forage[i];
    var s3 = moveTo(e, s, 'p0', (f.x + 0.5) * 16, (f.y + 1.5) * 16);
    s3 = act(e, s3, 'p0', CozyAction(CozyOp.chop, x: f.x, y: f.y));
    expect(Tile.isWalkable(e.mapFor(s3).tileAt(f.x, f.y)), isTrue);
    expect(e.apply(s3, 'p0', ForageAction(i)), isNull);
    final bloom = lay.forage.indexWhere(
        (f) => kForageKinds[f.kind].cls == ForageClass.echoBloom);
    if (bloom >= 0) {
      final b = lay.forage[bloom];
      expect(TreeRules.choppable(s.town, lay, b.x, b.y), isNull);
    }
  });

  test('árbol del pueblo: cuesta una semilla, es sólido y no tapa puertas',
      () {
    expect({for (final d in kFarmDecos.values) if (d.treeBiome case final b?) b},
        kTreeBiomes.toSet());
    const town = TownState();
    const id = 'tree_bosque';
    final p0 = newProfile('Ana', 'guerrero');
    final map = MapGenerator.town(town);
    (int, int)? spot, path;
    for (var y = 3; y < map.height - 3; y++) {
      for (var x = 3; x < map.width - 3; x++) {
        final e = CozyRules.decorError(town, x, y, id: id);
        if (e == null) spot ??= (x, y);
        if (e != null && CozyRules.decorError(town, x, y) == null) {
          path ??= (x, y);
        }
      }
    }
    final (x, y) = spot!;
    expect(path, isNotNull, reason: 'never on a path or at a door');
    expect(CozyRules.placeDecor(p0, town, id, x, y), isNull,
        reason: 'no seed');
    final p1 = GoodsRules.give(p0, GoodsRules.tseed(kBosque, 1))!;
    expect(GoodsRules.give(p0, GoodsRules.tseed('nope', 1)), isNull);
    expect(CozyRules.placeDecor(p1, town, id, path!.$1, path.$2), isNull);
    final (p2, t2) = CozyRules.placeDecor(p1, town, id, x, y)!;
    expect(p2.life.farm.treeSeedCount(kBosque), 0);
    expect(p2.credits, p1.credits);
    expect(MapGenerator.town(t2).blocked, contains((x, y)));
    expect(MapGenerator.town(town).blocked, isNot(contains((x, y))));
    expect(
        CozyRules.moveDecor(
            t2, TownState.decorId(x, y), path.$1, path.$2),
        isNull);
    expect(CozyRules.removeDecor(t2, TownState.decorId(x, y))!.decor, isEmpty);
  });

  test('no se construye encima de un árbol del pueblo', () {
    const town = TownState();
    final map = MapGenerator.town(town);
    final (ox, oy) = town.origin;
    for (var my = 3; my < map.height - 3; my++) {
      for (var mx = 3; mx < map.width - 3; mx++) {
        if (TownRules.place(town, 'huerta', mx, my).error != null) continue;
        final x = mx - ox, y = my - oy;
        if (CozyRules.decorError(town, x, y, id: 'tree_bosque') != null) {
          continue;
        }
        final planted = town.copyWith(decor: [('tree_bosque', x, y)]);
        expect(TownRules.place(planted, 'huerta', mx, my).error,
            contains('árbol'));
        return;
      }
    }
    fail('no free spot');
  });
}
