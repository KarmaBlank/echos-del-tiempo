// The Coliseum screens (docs/specs/tournament.md § 9). With
// `COLISEUM_SHOTS=<folder>` it also saves what it draws.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:echos_del_tiempo/app/design/design.dart';
import 'package:echos_del_tiempo/features/combat/presentation/sprite_catalog.dart';
import 'package:echos_del_tiempo/core/i18n/i18n_providers.dart';
import 'package:echos_del_tiempo/features/ascension/domain/ascension_text.dart';
import 'package:echos_del_tiempo/features/combat/domain/duel_view.dart';
import 'package:echos_del_tiempo/features/combat/presentation/battle_screen.dart';
import 'package:echos_del_tiempo/features/combat/presentation/game_sprites.dart';
import 'package:echos_del_tiempo/features/world/presentation/hud/tourney_widgets.dart';
import 'package:echos_del_tiempo/features/world/presentation/panels/tourney_view.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_battle_screen.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_view.dart';
import 'package:echos_del_tiempo/game_engine/data/ascension_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/ascension.dart';
import 'package:echos_del_tiempo/game_engine/models/duel.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/tournament.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/session_engine.dart';
import 'package:echos_del_tiempo/game_engine/rules/tournament_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_engine.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../game_engine/session_test_helpers.dart';
import '../../helpers/build_templates_fixture.dart';
import '../panel_test_harness.dart';

final _dir = Platform.environment['COLISEUM_SHOTS'];
final _shot = GlobalKey();
final _id = 'd' * 32;

GameSprites? _sprites;

PlayerProfile _fighter(String name, String cls) =>
    newProfile(name, cls).copyWith(
        level: 30,
        ascension: AscensionProgress(
            trials: const {1},
            id: kAscensions.values.firstWhere((a) => a.classId == cls).id));

/// Ana (the local player, unless not [signed]) and a long name, in
/// [phase].
TournamentState _state(TourneyPhase phase, {bool signed = true}) {
  var s = TournamentState(id: _id, phase: TourneyPhase.ready, openDay: 7);
  if (signed) {
    s = TournamentRules.signUp(s,
        key: 'a' * 32, name: 'Ana', classId: 'guerrero')!;
  }
  s = TournamentRules.signUp(s,
      key: 'b' * 32, name: 'Bartolomea la Grande', classId: 'maga')!;
  if (phase.index >= TourneyPhase.running.index) {
    s = TournamentRules.start(s, 5)!;
  }
  if (phase == TourneyPhase.cooldown) {
    while (s.bracket!.current != null) {
      final f = s.bracket!.current!;
      s = TournamentRules.result(s, f, s.bracket!.pair(f)!.$2, {})!;
    }
  }
  return TournamentState(
    id: s.id,
    phase: phase,
    openDay: 7,
    entrants: [
      for (final e in s.entrants)
        e.name == 'Ana' ? e.copyWith(playerId: () => 'local') : e
    ],
    bracket: s.bracket,
  );
}

Future<SessionController> _pump(WidgetTester tester, LocaleId l, Size size,
    Widget Function(SessionView v, SessionController c) build,
    {PlayerProfile? profile}) async {
  _sprites ??= await tester.runAsync(() async {
    final cat = await SpriteCatalog.load();
    await cat.loadProcedural();
    return GameSprites.load(cat);
  });
  final c = await pumpPanel(tester,
      profile: profile ?? _fighter('Ana', 'guerrero'),
      sprites: _sprites,
      extraOverrides: [activeLocaleProvider.overrideWithValue(l)],
      build: (v, c) => RepaintBoundary(
          key: _shot,
          child: ColoredBox(
              color: DsColors.background,
              child: SizedBox.expand(child: build(v, c)))));
  tester.view.physicalSize = size;
  await tester.pump(const Duration(milliseconds: 100));
  return c;
}

Future<void> _save(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull, reason: name);
  final dir = _dir;
  if (dir == null) return;
  await tester.runAsync(() async {
    final b =
        _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage();
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory(dir).createSync(recursive: true);
    File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void _town(SessionController c, TownState t) {
  final s = c.session!.copy()..town = t;
  // ignore: invalid_use_of_visible_for_testing_member
  c.debugStep(SessionStep(s, const []));
}

/// A duel of two people in the arena, as the host has it. `local` has
/// the second side.
({WorldEngine we, SessionWorld w}) _duel() {
  final we = WorldEngine(sessionEngine(freeMovement: true));
  final w = we.create(we.engine.create());
  for (final (id, name, cls, k) in [
    ('local', 'Ana', 'guerrero', 'a'),
    ('p1', 'Bartolomea la Grande', 'maga', 'b'),
    ('p2', 'Celia', 'tirador', 'c'),
  ]) {
    we.addPlayer(w, id, _fighter(name, cls), duelKey: k * 32);
  }
  final step = we.startDuel(w,
      fight: '$_id:0',
      a: DuelSide.human('b' * 32),
      b: DuelSide.human('a' * 32),
      seed: 4,
      entrants: {'a' * 32, 'b' * 32});
  expect(step, isNotNull);
  return (we: we, w: w);
}

void main() {
  setUpAll(installBuildTemplates);

  test('each one sees its own fighter on its side, on a copy', () {
    final s = _duel().w.rooms[kArenaRoom]!.battle!;
    final before = [for (final x in s.state.party) x.id];
    expect(duelSideView(s.state, s.duel!, 'p1'), same(s.state));
    expect(duelSideView(s.state, s.duel!, 'p2'), same(s.state));
    final mine = duelSideView(s.state, s.duel!, 'local');
    expect(mine.party.single.id, DuelMatch.b);
    expect(mine.enemies.single.id, DuelMatch.a);
    expect([for (final x in s.state.party) x.id], before);
  });

  test('the title goes after the ascension', () {
    final p = _fighter('Ana', 'guerrero');
    final t = profileTitle(p.copyWith(tourneyPrizes: {_id: true}));
    expect(t, startsWith('${profileTitle(p)}, '));
    expect(profileTitle(p.copyWith(tourneyPrizes: {_id: false})),
        profileTitle(p));
  });

  for (final tag in ['es-AR', 'en', 'zh-Hans']) {
    final l = LocaleId.fromTag(tag)!;
    for (final size in const [Size(1280, 720), Size(1920, 1080)]) {
      final at = '${tag}_${size.width.toInt()}';

      testWidgets('tournament tabs $at', (tester) async {
        final c = await _pump(
            tester,
            l,
            size,
            (v, c) => Center(
                child: SizedBox(
                    width: 900,
                    height: 560,
                    child: TourneyView(view: v, controller: c))));
        await _save(tester, 'locked_$at');
        Future<void> tab(int i) async {
          await tester.tap(find.byKey(ValueKey('tourney-tab-$i')));
          await tester.pump();
        }

        for (final phase in TourneyPhase.values) {
          _town(c, TownState(tournament: _state(phase)));
          await tab(0);
          await _save(tester, 'status_${phase.name}_$at');
          await tab(1);
          expect(
              find.byKey(const ValueKey('tourney-bracket')),
              phase.index < TourneyPhase.running.index
                  ? findsNothing
                  : findsOneWidget);
          await _save(tester, 'bracket_${phase.name}_$at');
        }
        expect(find.byKey(const ValueKey('tourney-champion')), findsOneWidget);
        await tab(2);
        await tester.tap(find.byKey(const ValueKey('tourney-prize-trophy')));
        await tester.pump();
        await _save(tester, 'prizes_$at');
        // The test one says so on its three tabs.
        _town(c, TownState(tournamentTest: _state(TourneyPhase.running)));
        for (var i = 0; i < 3; i++) {
          await tab(i);
          expect(find.byType(TestTag), findsOneWidget);
          await _save(tester, 'test_tab${i}_$at');
        }
      });

      testWidgets('duel $at', (tester) async {
        final g = _duel();
        final shown = ValueNotifier<(GameSession, String)?>(null);
        addTearDown(shown.dispose);
        final c = await _pump(
            tester,
            l,
            size,
            (v, c) => ValueListenableBuilder(
                valueListenable: shown,
                builder: (context, x, _) {
                  if (x == null) return const SizedBox.shrink();
                  final view =
                      SessionView(session: x.$1, localId: x.$2, map: v.map);
                  return LayoutBuilder(
                      builder: (context, box) => Stack(children: [
                            Positioned.fill(
                                child: SessionBattleScreen(
                                    key: ValueKey(x.$2),
                                    view: view,
                                    sprites: _sprites,
                                    onCommand: (_) => true)),
                            Positioned.fill(
                                child: DuelOverlay(
                                    key: ValueKey('o${x.$2}'),
                                    view: view,
                                    controller: c,
                                    bottom: BattleViewState.barHeight(
                                        box.maxHeight, 1, 1, true))),
                          ]));
                }));
        _town(c,
            TownState(tournamentTest: _state(TourneyPhase.running)));
        Future<void> show(String who, String name) async {
          shown.value = (g.w.rooms[kArenaRoom]!.copy(), who);
          await tester.pump();
          for (var i = 0; i < 15; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          await _save(tester, '${name}_$at');
        }

        await show('local', 'duel_intro');
        expect(find.byKey(const ValueKey('duel-intro')), findsOneWidget);
        expect(find.byType(TestTag), findsOneWidget);
        SessionBattle b() => g.w.rooms[kArenaRoom]!.battle!;
        for (var i = 0;
            i < 400 && !(b().wait <= 0 && b().state.current != null);
            i++) {
          g.we.tick(g.w, 0.1);
        }
        await show('local', 'duel_b');
        expect(find.byKey(const ValueKey('duel-turn')), findsOneWidget);
        expect(find.byKey(const ValueKey('duel-leave')), findsNothing);
        await tester.tap(find.byKey(const ValueKey('duel-surrender')));
        await tester.pump();
        await _save(tester, 'duel_ask_$at');
        expect(
            find.byKey(const ValueKey('duel-surrender-yes')), findsOneWidget);
        await show('p1', 'duel_a');
        await show('p2', 'duel_spectator');
        expect(find.byKey(const ValueKey('duel-leave')), findsOneWidget);
        expect(
            tester.widget<BattleView>(find.byType(BattleView)).spectating,
            isTrue);
        expect(find.byKey(const ValueKey('duel-surrender')), findsNothing);
        g.we.removePlayer(g.w, 'p1');
        g.we.tick(g.w, 0.1);
        await show('local', 'duel_away');
        expect(find.byKey(const ValueKey('duel-away')), findsOneWidget);
        g.we.addPlayer(g.w, 'p3', _fighter('Bartolomea la Grande', 'maga'),
            duelKey: 'b' * 32);
        g.we.tick(g.w, 0.1);
        g.we.apply(g.w, 'p3', DuelSurrenderAction('$_id:0'));
        for (var i = 0; i < 100 && !b().outcomeShown; i++) {
          g.we.tick(g.w, 0.1);
        }
        await show('local', 'duel_result');
        expect(find.byKey(const ValueKey('duel-result')), findsOneWidget);
      });
    }

    testWidgets('call and watch cards $tag', (tester) async {
      final c = await _pump(
          tester,
          l,
          const Size(1280, 720),
          (v, c) => Center(
              child: SizedBox(
                  width: 420,
                  child: Builder(
                      builder: (context) =>
                          tourneyCallCard(context, c, v) ??
                          const SizedBox.shrink()))));
      expect(find.byType(DsCard), findsNothing);
      // Move on until it is Ana's fight.
      var s = _state(TourneyPhase.running);
      bool mine() {
        final (a, b) = s.bracket!.pair(s.bracket!.current!)!;
        return a == 'h1' || b == 'h1';
      }

      while (!mine()) {
        final f = s.bracket!.current!;
        s = TournamentRules.result(s, f, s.bracket!.pair(f)!.$1, {})!;
      }
      s = s.copyWith(callLeft: () => 60, callOn: true);
      _town(c, TownState(tournamentTest: s));
      await tester.pump();
      expect(find.byKey(const ValueKey('tourney-call-card')), findsOneWidget);
      expect(find.byType(TestTag), findsOneWidget);
      await _save(tester, 'card_call_$tag');
      s = s.copyWith(live: true, callLeft: () => null, callOn: false);
      _town(c, TownState(tournamentTest: s));
      await tester.pump();
      expect(find.byKey(const ValueKey('tourney-watch-card')), findsOneWidget);
      await _save(tester, 'card_watch_$tag');
      await tester.tap(find.byKey(const ValueKey('tourney-watch-no')));
      await tester.pump();
      expect(find.byKey(const ValueKey('tourney-watch-card')), findsNothing);
    });
  }

  testWidgets('sign-up asks for a saved key', (tester) async {
    final c = await _pump(tester, LocaleId.source, const Size(1280, 720),
        (v, c) => TourneyView(view: v, controller: c));
    final t = TownState(tournament: _state(TourneyPhase.ready, signed: false));
    _town(c, t);
    await tester.pump();
    DsButton signup() => tester
        .widget<DsButton>(find.byKey(const ValueKey('tourney-signup')));
    c.hasDuelKey = true;
    _town(c, t);
    await tester.pump();
    expect(signup().onPressed, isNotNull);
    expect(tourneyBadge(c, c.view!), isTrue);
    c.hasDuelKey = false;
    _town(c, t);
    await tester.pump();
    expect(signup().onPressed, isNull);
    expect(signup().tooltip, isNotNull);
    expect(tourneyBadge(c, c.view!), isFalse);
  });

  testWidgets('a low level can not sign up and gets no badge', (tester) async {
    final c = await _pump(tester, LocaleId.source, const Size(1280, 720),
        (v, c) => TourneyView(view: v, controller: c),
        profile: newProfile('Ana', 'guerrero'));
    c.hasDuelKey = true;
    _town(c, TownState(tournament: _state(TourneyPhase.ready, signed: false)));
    await tester.pump();
    final b = tester
        .widget<DsButton>(find.byKey(const ValueKey('tourney-signup')));
    expect(b.onPressed, isNull);
    expect(b.tooltip, isNotNull);
    expect(tourneyBadge(c, c.view!), isFalse);
  });

  testWidgets('equipos: modalidad del dueño y unirse a un capitán',
      (tester) async {
    final c = await _pump(tester, LocaleId.source, const Size(1280, 720),
        (v, c) => TourneyView(view: v, controller: c));
    c.hasDuelKey = true;
    final s = TournamentRules.setSize(
        _state(TourneyPhase.ready, signed: false), 2)!;
    _town(c, TownState(tournament: s));
    await tester.pump();
    if (c.isWorldOwner) {
      for (var n = 1; n <= TournamentState.maxSize; n++) {
        final b = tester
            .widget<DsButton>(find.byKey(ValueKey('tourney-format-$n')));
        expect(b.onPressed == null, n == 2, reason: '$n');
      }
    }
    final cap = s.entrants.single;
    final join = tester
        .widget<DsButton>(find.byKey(ValueKey('tourney-join-${cap.id}')));
    expect(join.onPressed, isNotNull);
  });
}
