// Screenshots of EVERY screen and panel for the UI reform
// (docs/specs/ui_reform.md, "Capturas de referencia" in
// docs/specs/ui_visual_rules.md § 5). 1280×720, the player's default
// theme (ALTO CONTRASTE) and 8 players where it applies. Only runs with
// PREVIEW_SHOTS=1; SHOTS_TAG picks the folder (before | after):
//   $env:PREVIEW_SHOTS = "1"; $env:SHOTS_TAG = "before"
//   flutter test test/design/ui_reform_shots_test.dart
// Writes docs/preview/ui_reform/<tag>/<screen>.png.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/app/app.dart';
import 'package:echos_del_tiempo/app/theme/panel_frame.dart';
import 'package:echos_del_tiempo/core/persistence/exit_guard.dart';
import 'package:echos_del_tiempo/core/settings/game_settings.dart';
import 'package:echos_del_tiempo/core/settings/settings_providers.dart';
import 'package:echos_del_tiempo/features/characters/data/account_repository.dart';
import 'package:echos_del_tiempo/features/characters/data/account_store.dart';
import 'package:echos_del_tiempo/features/characters/domain/account.dart';
import 'package:echos_del_tiempo/features/characters/presentation/characters_providers.dart';
import 'package:echos_del_tiempo/features/combat/presentation/battle_command_window.dart';
import 'package:echos_del_tiempo/features/combat/presentation/battle_screen.dart';
import 'package:echos_del_tiempo/features/combat/presentation/game_sprites.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/features/lobby/presentation/title_screen.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_view.dart';
import 'package:echos_del_tiempo/features/world/presentation/world_screen.dart';
import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/profile_store.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/netcode/contracts/net_session_factory.dart';
import 'package:echos_del_tiempo/netcode/loopback/loopback_net_session.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../features/combat/big_party_ui_test.dart' show bigBattle;
import '../features/lobby/title_flow.dart';
import '../features/world/big_room_fixture.dart';
import '../game_engine/session_test_helpers.dart';
import '../real_fonts.dart';

final _on = Platform.environment['PREVIEW_SHOTS'] != null;
final _tag = Platform.environment['SHOTS_TAG'] ?? 'before';
String get _dir => 'docs/preview/ui_reform/$_tag';
const _root = ValueKey('ui-reform-shot-root');

/// Every saved shot (the count goes to the log at the end).
final _saved = <String>[];

String _slug(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[áà]'), 'a')
    .replaceAll(RegExp('[éè]'), 'e')
    .replaceAll(RegExp('[íì]'), 'i')
    .replaceAll(RegExp('[óò]'), 'o')
    .replaceAll(RegExp('[úùü]'), 'u')
    .replaceAll('ñ', 'n')
    .replaceAll(RegExp('[^a-z0-9]+'), '_')
    .replaceAll(RegExp(r'^_+|_+$'), '');

Future<void> _shot(WidgetTester tester, String name) async {
  // An overflow or a panel without data is still drawn: log it, go on.
  final e = tester.takeException();
  if (e != null) debugPrint('[shots] $name: $e');
  await tester.runAsync(() async {
    final b = tester.renderObject(find.byKey(_root)) as RenderRepaintBoundary;
    final img = await b.toImage();
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    final f = File('$_dir/${_slug(name)}.png');
    f.parent.createSync(recursive: true);
    f.writeAsBytesSync(png!.buffer.asUint8List());
    img.dispose();
  });
  _saved.add(name);
}

GameSettingsController _settings() => GameSettingsController(
    store: InMemoryGameSettingsStore(), initial: const GameSettings());

/// Tabs of the open panel: `DsTabBar` (Material `Tab`) and `PanelTabs`
/// (`tab-N` buttons), in tree order.
final _tabs = find.byWidgetPredicate((w) =>
    w is Tab ||
    (w is PanelButton &&
        w.key is ValueKey<String> &&
        RegExp(r'^tab-\d+$').hasMatch((w.key! as ValueKey<String>).value)));

String _labelOf(Finder f, int i) {
  final t = find.descendant(of: f, matching: find.byType(RichText));
  if (t.evaluate().isEmpty) return 'tab$i';
  final s = (_rich(t.first)).text.toPlainText().trim();
  return s.isEmpty ? 'tab$i' : s;
}

RichText _rich(Finder f) => f.evaluate().first.widget as RichText;

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.tap(f, warnIfMissed: false);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

/// Shoots [name], then each of its tabs and, one level down, the subtabs
/// that a tab shows.
Future<void> _walkTabs(WidgetTester tester, String name) async {
  await _shot(tester, name);
  final n = _tabs.evaluate().length;
  for (var i = 0; i < n && i < 14; i++) {
    if (_tabs.evaluate().length <= i) break;
    final f = _tabs.at(i);
    final label = _labelOf(f, i);
    await _tap(tester, f);
    await _shot(tester, '${name}__$label');
    final m = _tabs.evaluate().length;
    for (var k = n; k < m && k < n + 8; k++) {
      if (_tabs.evaluate().length <= k) break;
      final g = _tabs.at(k);
      final sub = _labelOf(g, k);
      await _tap(tester, g);
      await _shot(tester, '${name}__${label}__$sub');
    }
  }
}

/// The host's `WorldScreen` of a loopback room of [n] players.
Future<SessionController> _world(WidgetTester tester, int n,
    {required bool town}) async {
  await loadRealFonts(tester);
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late List<SessionController> all;
  late GameSprites sprites;
  await tester.runAsync(() async {
    final cat = await SpriteCatalog.load();
    await cat.loadProcedural();
    sprites = await GameSprites.load(cat);
    (all, _) = await bigRoom(n, town: town);
  });
  addTearDown(() {
    for (final c in all.reversed) {
      if (c.mounted) c.dispose();
    }
  });
  final host = all.first;
  await tester.pumpWidget(RepaintBoundary(
    key: _root,
    child: EcosApp(
      overrides: [
        sessionEngineProvider.overrideWithValue(host.engine),
        profileStoreProvider.overrideWithValue(InMemoryProfileStore()),
        sessionClockProvider
            .overrideWithValue(const SessionClock(autoStart: false)),
        sessionControllerProvider.overrideWith((ref) => host),
        gameSpritesProvider.overrideWith((ref) => sprites),
        gameSettingsProvider.overrideWith((ref) => _settings()),
      ],
      home: const WorldScreen(),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return host;
}

Future<void> _openPanel(
    WidgetTester tester, SessionController c, String name, void Function() open) async {
  try {
    open();
  } catch (e) {
    debugPrint('[shots] $name: no abre ($e)');
    return;
  }
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  // The biome NPC dialogue: past the greeting.
  final talk = find.byKey(const ValueKey('ds-dialogue-text'));
  if (talk.evaluate().isNotEmpty) await _tap(tester, talk.first);
  await _walkTabs(tester, name);
  c.closePanel();
  // Panels that need their pending choice before closing.
  c.openPanel(WorldPanel.map);
  c.closePanel();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  tester.takeException();
}

Account _account({bool empty = false}) {
  if (empty) return Account();
  final rules = CharacterRules(progression);
  var a = Account();
  for (final (i, n) in ['Ana', 'Leo', 'Mia', 'Cid'].indexed) {
    final t = DateTime(2026, 11, 19 + i);
    a = rules.create(a, n, 'maga', now: t)!;
    a = a.touch(a.characters.last.id, t);
  }
  return a;
}

Future<void> _title(WidgetTester tester, {bool empty = false}) async {
  await loadRealFonts(tester);
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = AccountRepository(InMemoryAccountStore(_account(empty: empty)));
  await tester.pumpWidget(RepaintBoundary(
    key: _root,
    child: EcosApp(
      overrides: [
        sessionEngineProvider.overrideWithValue(sessionEngine()),
        profileStoreProvider
            .overrideWithValue(SelectedCharacterProfileStore(repo)),
        accountRepositoryProvider.overrideWithValue(repo),
        gameSpritesProvider
            .overrideWith((ref) => Completer<GameSprites>().future),
        gameSettingsProvider.overrideWith((ref) => _settings()),
        appExitProvider.overrideWithValue(() async {}),
        netSessionFactoryProvider.overrideWithValue(NetSessionFactory(
            label: 'LAN',
            codeHint: 'IP:PUERTO',
            create: () => LoopbackNetSession(LoopbackHub()))),
      ],
      home: TitleScreen(onStart: () {}),
    ),
  ));
  await tester.pump();
  await tester.pump();
}

void main() {
  setUp(() => ExitGuard.register(#uiReformShots, () async {}));
  tearDownAll(() {
    if (_on) debugPrint('[shots] ${_saved.length} capturas en $_dir');
  });

  group('título', () {
    testWidgets('menú, modo, coop y personajes', (tester) async {
      await _title(tester);
      await _shot(tester, 'title');
      await tapTitleKey(tester, 'title-start');
      await _shot(tester, 'title_mode');
      await tapTitleKey(tester, 'title-coop');
      await _shot(tester, 'title_coop');
      await tapTitleKey(tester, 'title-back');
      await tapTitleKey(tester, 'title-solo');
      await _shot(tester, 'title_worlds');
      final next = find.byKey(const ValueKey('title-worlds-next'));
      if (next.evaluate().isNotEmpty) {
        await tapTitleKey(tester, 'title-worlds-next');
      }
      await _shot(tester, 'title_characters');
    }, skip: !_on);

    testWidgets('creación de personaje', (tester) async {
      await _title(tester, empty: true);
      await goToSoloCharacters(tester);
      await _shot(tester, 'title_character_creation');
    }, skip: !_on);

    testWidgets('opciones del título', (tester) async {
      await _title(tester);
      await tapTitleKey(tester, 'title-settings');
      await _walkTabs(tester, 'title_settings');
    }, skip: !_on);

    testWidgets('notas del parche', (tester) async {
      await _title(tester);
      await tapTitleKey(tester, 'title-patch-notes');
      await _shot(tester, 'title_patch_notes');
    }, skip: !_on);
  });

  testWidgets('pueblo: HUD, MENÚ y paneles (8 jugadores)', (tester) async {
    final c = await _world(tester, 8, town: true);
    await _shot(tester, 'world_hud_town');
    // Pause / settings (Esc).
    final pause = find.byKey(const ValueKey('pause-open'));
    if (pause.evaluate().isNotEmpty) {
      await _tap(tester, pause);
      await _walkTabs(tester, 'pause_settings');
      final back = find.byKey(const ValueKey('settings-close'));
      if (back.evaluate().isNotEmpty) await _tap(tester, back.first);
    }
    for (final p in WorldPanel.values) {
      if (p == WorldPanel.prep || p == WorldPanel.biomeNpc) continue;
      await _openPanel(tester, c, 'panel_${p.name}', () => c.openPanel(p));
    }
    // Biome NPCs: the first caravan, the smith (invited) and the
    // Coliseum.
    await _openPanel(tester, c, 'npc_${kBiomeNpcs.first.id}',
        () => c.openResident(kBiomeNpcs.first));
    await _openPanel(tester, c, 'npc_brann_smithy', () {
      c.session!.town = c.session!.town
          .withResident(const ResidentState('brann', invited: true, house: 1));
      c.openResident(kBiomeNpcs.firstWhere((n) => n.id == 'brann'));
    });
    for (final n in kBiomeNpcs.skip(1).take(6)) {
      if (n.id == 'brann') continue;
      await _openPanel(tester, c, 'npc_${n.id}', () => c.openResident(n));
    }
    await _openPanel(tester, c, 'coliseum', c.openTourney);
  }, skip: !_on, timeout: const Timeout(Duration(minutes: 10)));

  testWidgets('mazmorra: HUD y mapa (8 jugadores)', (tester) async {
    final c = await _world(tester, 8, town: false);
    await _shot(tester, 'dungeon_hud');
    await _openPanel(
        tester, c, 'dungeon_map', () => c.openPanel(WorldPanel.map));
    await _openPanel(tester, c, 'dungeon_character',
        () => c.openPanel(WorldPanel.character));
  }, skip: !_on);

  testWidgets('combate (8 jugadores) y cada categoría', (tester) async {
    await loadRealFonts(tester);
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final b = bigBattle(8);
    await tester.pumpWidget(RepaintBoundary(
      key: _root,
      child: EcosApp(
        overrides: [
          gameSettingsProvider.overrideWith((ref) => _settings()),
        ],
        home: Scaffold(
          body: BattleView(
              battle: b,
              canAct: true,
              localId: b.currentId,
              turnTimeLeft: 20,
              onCommand: (_) => true),
        ),
      ),
    ));
    await tester.pump();
    await _shot(tester, 'combat');
    final bv = tester.state<BattleViewState>(find.byType(BattleView));
    for (final cat in BattleCategory.values) {
      bv.selectCategory(cat);
      await tester.pump();
      await _shot(tester, 'combat__${cat.name}');
    }
  }, skip: !_on);
}
