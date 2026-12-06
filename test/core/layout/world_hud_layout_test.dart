// The world HUD as data (docs/specs/ui_reform.md § 6): the default and
// the repo file validate, what is fixed stays fixed, the knobs, the
// migration of v1 overrides and the frame geometry (R8, R10).
import 'dart:io';

import 'package:echos_del_tiempo/app/design/ds_world_frame.dart';
import 'package:echos_del_tiempo/core/layout/layout_catalog.dart';
import 'package:echos_del_tiempo/core/layout/layout_doc.dart';
import 'package:echos_del_tiempo/core/layout/layout_validator.dart';
import 'package:echos_del_tiempo/features/world/presentation/hud/world_hud_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Over implements LayoutOverrideSource {
  _Over(this.files);
  final Map<String, String> files;
  @override
  Future<String?> read(String screen) async => files[screen];
}

List<LayoutIssue> _errors(LayoutDoc d) =>
    LayoutValidator.validateStatic(d, WorldHudLayout.spec)
        .where((i) => i.error)
        .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final spec = WorldHudLayout.spec;
  final def = spec.defaults;

  test('el defecto y el YAML del repo validan y son iguales (v2)', () {
    expect(_errors(def), isEmpty);
    final repo = LayoutDoc.parse(
        File('assets/layouts/world_hud.layout.yaml').readAsStringSync());
    expect(repo.version, 2);
    expect(_errors(repo), isEmpty);
    expect(repo.sameAs(def), isTrue);
  });

  test('MENÚ fijo; barra rápida y barras propias no se ocultan', () {
    expect(_errors(def.move(WorldHudLayout.menu, 'side', 0)), isNotEmpty);
    expect(_errors(def.move(WorldHudLayout.quickbar, 'top', 0)), isNotEmpty);
    // The quick bar only reorders inside the bottom band.
    expect(_errors(def.move(WorldHudLayout.quickbar, 'bottom', 0)), isEmpty);
    for (final id in [WorldHudLayout.quickbar, WorldHudLayout.selfBars]) {
      expect(_errors(def.withRule(null, id, (r) => r.copyWith(hide: true))),
          isNotEmpty,
          reason: id);
    }
    for (final id in [
      WorldHudLayout.clock,
      WorldHudLayout.statusChips,
      WorldHudLayout.party,
      WorldHudLayout.minimap,
      WorldHudLayout.objectives,
      WorldHudLayout.chat,
    ]) {
      expect(_errors(def.withRule(null, id, (r) => r.copyWith(hide: true))),
          isEmpty,
          reason: id);
    }
    // Movable where the spec lets them go.
    expect(_errors(def.move(WorldHudLayout.minimap, 'top', 0)), isEmpty);
    expect(_errors(def.move(WorldHudLayout.chat, 'side', 0)), isEmpty);
    expect(_errors(def.move(WorldHudLayout.party, 'top', 0)), isNotEmpty);
    expect(_errors(def.move(WorldHudLayout.selfBars, 'side', 0)), isEmpty);
  });

  test('perillas: rangos de tamaño y bandas apagables', () {
    (double, double) range(String k) =>
        (spec.paramSpec(k)!.min, spec.paramSpec(k)!.max);
    expect(range(WorldHudLayout.partyRows), (4, 8));
    expect(range(WorldHudLayout.minimapSize), (90, 150));
    expect(range(WorldHudLayout.objectiveLines), (1, 4));
    expect(range(WorldHudLayout.chatLines), (2, 3));
    expect(range(WorldHudLayout.sideWidth), (120, 200));
    for (final k in [
      WorldHudLayout.bandTop,
      WorldHudLayout.bandSide,
      WorldHudLayout.bandBottom
    ]) {
      expect(range(k), (0, 1));
    }
    final off = def.withParam(WorldHudLayout.bandSide, 0);
    expect(WorldHudLayout.bandsOf(off).side, isFalse);
    expect(WorldHudLayout.param(off.withParam(WorldHudLayout.partyRows, 20),
            WorldHudLayout.partyRows),
        8);
  });

  test('geometría del marco: R8 y R10, la banda apagada agranda el mapa', () {
    for (final w in const [Size(1280, 720), Size(1920, 1080), Size(1280, 800)]) {
      for (final scale in [1.0, 1.5, 2.0, 3.0]) {
        final g = WorldFrameGeometry.of(w, scale: scale);
        expect(g.mapShare, greaterThanOrEqualTo(0.75), reason: '$w × $scale');
        expect(g.top.height, lessThanOrEqualTo(w.height * 0.04));
        expect(g.bottom.height, lessThanOrEqualTo(w.height * 0.08));
        expect(g.side.width, lessThanOrEqualTo(w.width * 0.12));
        expect(g.map.overlaps(g.top) || g.map.overlaps(g.side) ||
                g.map.overlaps(g.bottom),
            isFalse);
      }
    }
    const w = Size(1280, 720);
    final on = WorldFrameGeometry.of(w);
    expect(on.map, const Rect.fromLTWH(150, 24, 1130, 644));
    final noSide = WorldFrameGeometry.of(w,
        bands: const WorldFrameBands(side: false));
    expect(noSide.map.width, greaterThan(on.map.width));
    expect(WorldFrameGeometry.full(w).map, Offset.zero & w);
  });

  test('override v1: se migra (renombres, descarta lo que no existe)',
      () async {
    const v1 = '''
screen: world_hud
version: 1
slots:
  - {id: world.menu, region: top, order: 0}
  - {id: world_hud.minimap, region: top, order: 1}
  - {id: world_hud.old_toggle, region: top, order: 2}
''';
    final dropped = <String>[];
    final m = spec.migrate(LayoutDoc.parse(v1), dropped: dropped);
    expect(m.version, 2);
    expect(dropped, ['world_hud.old_toggle']);
    expect(m.placementOf(WorldHudLayout.minimap)?.region, 'top');
    expect(_errors(m), isEmpty);

    final cat = LayoutCatalog(overrides: _Over({'world_hud': v1}));
    await cat.reload('world_hud');
    expect(cat.docFor(spec).placementOf(WorldHudLayout.minimap)?.region, 'top');
    expect(cat.sourceOf('world_hud'), 'override');
    expect(cat.log.join(), contains('migrado'));

    // Still invalid after the migration (the menu moved): ignored with
    // the usual warning, the code's layout is used.
    const bad = '''
screen: world_hud
version: 1
slots:
  - {id: world_hud.menu, region: side, order: 0}
''';
    final cat2 = LayoutCatalog(overrides: _Over({'world_hud': bad}));
    await cat2.reload('world_hud');
    expect(identical(cat2.docFor(spec), def), isTrue);
    expect(cat2.sourceOf('world_hud'), 'código');
    expect(cat2.log.join(), contains('inválido'));
  });
}
