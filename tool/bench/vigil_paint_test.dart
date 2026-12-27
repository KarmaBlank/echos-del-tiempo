import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/core/i18n/locale_id.dart';
import 'package:echos_del_tiempo/core/i18n/string_tables.dart';
import 'package:echos_del_tiempo/core/i18n/strings.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/data/survivor_save.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_catalog.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_engine.dart';
import 'package:echos_del_tiempo/games/survivor/engine/survivor_view.dart';
import 'package:echos_del_tiempo/games/survivor/net/survivor_session.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_painter.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_screens.dart';
import 'package:echos_del_tiempo/games/survivor/presentation/survivor_sprites.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Element;

// The worst case on screen: four heroes together with evolved weapons in
// a thick horde. Times each frame's simulation + view (update) against
// the whole frame (build + layout + paint). Measures only.
// Run: flutter test tool/bench/vigil_paint_test.dart

/// A 4-player run on this machine, as the host sees it.
class _Bench implements SurvivorSession {
  _Bench(this.e);
  final SurvivorEngine e;
  int _mark = 0;
  bool near = false;
  final updates = <int>[];
  @override
  SurvivorView? view;
  @override
  bool get isHost => true;
  @override
  String get localId => 'h';
  @override
  SessionPhase get phase => SessionPhase.playing;
  @override
  List<LobbySeat> get seats => const [];
  @override
  int get mapIndex => 0;
  @override
  int get tier => 0;
  @override
  String? get roomCode => null;
  @override
  String? get error => null;
  @override
  void update(double dt) {
    final sw = Stopwatch()..start();
    e.step(dt);
    final h = e.players['h']!;
    final s = near
        ? e.toSnapshot(sinceMark: _mark, viewX: h.x, viewY: h.y)
        : e.toSnapshot(sinceMark: _mark);
    _mark = e.markCount;
    view = SurvivorView.fromJson(s);
    updates.add(sw.elapsedMicroseconds);
  }

  @override
  Future<void> leave() async {}
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

Future<void> font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(rootBundle.load(f));
  }
  await l.load();
}

void main() {
  testWidgets('vigil frame cost', (tester) async {
    late SurvivorDeps deps;
    await tester.runAsync(() async {
      await font('PressStart2P', ['assets/fonts/PressStart2P-Regular.ttf']);
      await font('VT323', ['assets/fonts/VT323-Regular.ttf']);
      await font('AtkinsonHyperlegible', ['assets/fonts/AtkinsonHyperlegible-Regular.ttf']);
      final tables = await StringTables.load(rootBundle.loadString);
      final catalog = await SpriteCatalog.load();
      final sprites = await SurvivorSprites.load(catalog);
      deps = SurvivorDeps(
          strings: CatalogStrings(tables, LocaleId.source),
          sprites: sprites,
          store: SurvivorSaveStore(Directory('build/bench_save')),
          transport: null);
    });
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    final e = SurvivorEngine(heroes: {
      'h': const PlayerSetup('guerrero'),
      'a': const PlayerSetup('maga'),
      'b': const PlayerSetup('paladin'),
      'c': const PlayerSetup('tirador'),
    }, seed: 3);
    final kit = {
      'h': {WeaponKind.kunai: 'bounce', WeaponKind.sabre: 'spin', WeaponKind.grimoire: 'whirl'},
      'a': {WeaponKind.emberpick: 'cluster', WeaponKind.staff: 'split', WeaponKind.lamp: 'detonate'},
      'b': {WeaponKind.warhammer: 'implode', WeaponKind.hammer: 'push', WeaponKind.mace: 'combo'},
      'c': {WeaponKind.longbow: 'lance', WeaponKind.rime: 'bounce', WeaponKind.chili: 'crater'},
    };
    final cx = e.layout.startX, cy = e.layout.startY;
    var k = 0;
    for (final MapEntry(key: id, value: ws) in kit.entries) {
      final p = e.players[id]!;
      p.weapons.clear();
      for (final w in ws.entries) {
        p.weapons[w.key] = SurvivorCatalog.evoLevel;
        p.evoAxis[w.key] = w.value;
      }
      p.x = cx + (k % 2) * 60 - 30;
      p.y = cy + (k ~/ 2) * 50 - 25;
      k++;
    }
    final s = _Bench(e)..update(1 / 60);
    var uid = 90000;
    void tend() {
      for (final p in e.players.values) {
        p.hp = p.maxHp;
        p.pendingPicks = 0;
        p.offer = const [];
        final a = e.time * 0.5 + p.id.hashCode;
        e.setInput(p.id, math.cos(a) * 0.3, math.sin(a) * 0.3);
      }
      final h = e.players['h']!;
      var near = 0;
      for (final f in e.foes) {
        if ((f.x - h.x).abs() < 600 && (f.y - h.y).abs() < 340) near++;
      }
      for (var i = near; i < 160; i++) {
        final ang = (uid * 2.399) % (math.pi * 2);
        final d = 90 + (uid * 37 % 260);
        e.foes.add(SFoe(uid++, uid % 6, h.x + math.cos(ang) * d * 1.6,
            h.y + math.sin(ang) * d, 900));
      }
    }

    await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (c, child) {
          final sz = MediaQuery.sizeOf(c);
          final kk = survivorUiScale(sz);
          return FittedBox(
              fit: BoxFit.fill,
              child: SizedBox(width: sz.width / kk, height: sz.height / kk, child: child));
        },
        home: RepaintBoundary(child: SurvivorGameScreen(deps: deps, session: s))));
    String stat(List<int> v) {
      v.sort();
      final avg = v.reduce((a, b) => a + b) / v.length;
      return '${(avg / 1000).toStringAsFixed(2)} ms avg, '
          '${(v[(v.length * 0.95).floor()] / 1000).toStringAsFixed(2)} ms p95';
    }

    Future<void> measure(String label) async {
      s.updates.clear();
      final frames = <int>[], world = <int>[];
      final sw = Stopwatch();
      var particles = 0, shots = 0, foes = 0;
      for (var i = 0; i < 240; i++) {
        tend();
        sw..reset()..start();
        await tester.pump(const Duration(milliseconds: 16));
        frames.add(sw.elapsedMicroseconds);
        // The world painter alone, replayed into a recorder.
        final cp = find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is SurvivorPainter);
        if (cp.evaluate().isNotEmpty) {
          final w = tester.widget<CustomPaint>(cp.first);
          final size = tester.getSize(cp.first);
          final rec = ui.PictureRecorder();
          sw..reset()..start();
          w.painter!.paint(Canvas(rec), size);
          world.add(sw.elapsedMicroseconds);
          rec.endRecording().dispose();
        }
        if (i == 200) {
          shots = s.view!.shots.length;
          foes = s.view!.foes.length;
        }
      }
      particles = -1;
      final upd = [...s.updates];
      final rest = [
        for (var i = 0; i < frames.length && i < upd.length; i++) frames[i] - upd[i]
      ];
      // ignore: avoid_print
      print('$label: view has $foes foes, $shots shots · '
          'frame ${stat([...frames])} · sim+view ${stat(upd)} · '
          'build+paint ${stat(rest)} · world painter alone ${world.isEmpty ? '-' : stat(world)}'
          '${particles >= 0 ? ' · particles $particles' : ''}');
    }

    for (var i = 0; i < 180; i++) {
      tend();
      await tester.pump(const Duration(milliseconds: 16));
    }
    await measure('whole-map view (today)');
    s.near = true;
    await measure('near view (measured only)');
    // Raster of one frame, on the test's software renderer.
    final rb = tester.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
    final r = <int>[];
    for (var i = 0; i < 5; i++) {
      tend();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(() async {
        final sw = Stopwatch()..start();
        final img = await rb.toImage(pixelRatio: 1);
        await img.toByteData(format: ui.ImageByteFormat.rawRgba);
        r.add(sw.elapsedMicroseconds);
      });
    }
    // ignore: avoid_print
    print('raster (software, indicative): ${stat(r)}');
    addTearDown(tester.view.reset);
  }, timeout: const Timeout(Duration(minutes: 15)));
}
