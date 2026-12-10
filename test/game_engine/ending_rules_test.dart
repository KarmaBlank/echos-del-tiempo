import 'package:echos_del_tiempo/game_engine/models/game_map.dart';
import 'package:echos_del_tiempo/game_engine/data/town_layout.dart';
import 'package:echos_del_tiempo/game_engine/data/world_events_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_event.dart';
import 'package:echos_del_tiempo/game_engine/models/era_ending.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/session_event.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/ending_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_plan.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_event_rules.dart';
import 'package:echos_del_tiempo/game_engine/serialization/event_json.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ecos_session_test.dart' show beatBoss, endgamer;
import 'session_test_helpers.dart';

/// The end of the era (docs/specs/ending.md).
const _hero = EraHero(
    id: 'p0',
    name: 'Ana',
    classId: 'maga',
    level: 50,
    highlight: EraHighlight.damage,
    value: 41230);
const _ending = EraEnding(day: 164, heroes: [_hero]);

EraMember _m(String id) =>
    (id: id, name: id, classId: 'guerrero', level: 50, ascensionId: null);

void main() {
  group('trigger', () {
    test('only the last zone, a won mission and a world without ending', () {
      const town = TownState();
      expect(EndingRules.due(town, 10, won: true), isTrue);
      expect(EndingRules.due(town, 9, won: true), isFalse);
      expect(EndingRules.due(town, 10, won: false), isFalse);
      expect(EndingRules.due(town.copyWith(ending: _ending), 10, won: true),
          isFalse);
    });

    test('apply keeps the first ending (once per world)', () {
      final t = EndingRules.apply(const TownState(), _ending);
      const other = EraEnding(day: 999, heroes: []);
      expect(EndingRules.apply(t, other).ending, _ending);
    });

    test('beating the Devorador records heroes, statue and the event', () {
      final e = sessionEngine(zones: true);
      var s = inField(e, 'z10', profiles: [endgamer('Ana')]);
      final last = s.mission!.floors - 1;
      while (s.mission!.floor < last) {
        final f = e.mapFor(s).floor(s.mission!.floor)!;
        s = moveTo(e, s, 'p0', f.stairsDown!.x, f.stairsDown!.y);
        s = e.tick(s, 0.05).state;
      }
      final log = <SessionEvent>[];
      s = beatBoss(e, s, log);
      expect(s.result?.success, isTrue);
      final end = s.town.ending!;
      expect(end.heroes.single.name, 'Ana');
      expect(end.heroes.single.level, 50);
      expect(end.bosses, 10);
      expect(end.heroes.single.highlight, isNot(EraHighlight.healing));
      expect(log.whereType<EraEndedEvent>(), hasLength(1));
      expect(s.town.marks[EndingRules.statueId], isNotNull);
      // The save goes on: the victory lap, not an end of the game.
      expect(s.mode, SessionMode.field);
    });
  });

  group('tally and highlights', () {
    test('damage, final blow and healing go to different heroes', () {
      final t = FightTally(1)
        ..add(const [
          ActionEvent('a', BattleActionKind.attack),
          DamageEvent('boss', 500),
          ActionEvent('c', BattleActionKind.skill),
          HealEvent('a', 300),
          ActionEvent('b', BattleActionKind.attack),
          DamageEvent('boss', 100),
          KnockedOutEvent('boss'),
        ], {'a', 'b', 'c'});
      expect(t.damage, {'a': 500, 'b': 100});
      expect(t.healing, {'c': 300});
      expect(t.finalBlow, 'b');
      final h = EndingRules.highlights(['a', 'b', 'c'], t);
      expect(h['a'], (EraHighlight.damage, 500));
      expect(h['b'], (EraHighlight.finalBlow, 0));
      expect(h['c'], (EraHighlight.healing, 300));
    });

    test('record keeps only who fought, in party order', () {
      final t = FightTally(1)..add(const [], {'b', 'a'});
      final r = EndingRules.record(3, [_m('a'), _m('b'), _m('x')], tally: t);
      expect([for (final h in r.heroes) h.id], ['b', 'a']);
      expect(r.heroes.every((h) => h.highlight == EraHighlight.none), isTrue);
    });
  });

  group('statue', () {
    final ended = const TownState().copyWith(ending: _ending);

    test('stands near the fountain only after the end', () {
      expect(
          TownPlan.landmarksOf(const TownState())
              .where((l) => l.spot == TownSpot.heroes),
          isEmpty);
      final l = TownPlan.landmarkOf(ended, TownSpot.heroes);
      final f = TownPlan.landmarkOf(ended, TownSpot.fountain);
      expect((l.x - f.x).abs() + (l.y - f.y).abs(), lessThan(8));
      expect(TownPlan.of(ended).tiles.any((r) => r.contains(Tile.heroStatue)), isTrue);
    });

    test('movable with EDITAR PUEBLO, never deleted', () {
      final l = TownPlan.landmarkOf(ended, TownSpot.heroes);
      final (ox, oy) = ended.origin;
      final r = TownRules.move(ended, EndingRules.statueId, l.x + ox + 1,
          l.y + oy);
      expect(r.error, isNull);
      expect(r.town!.marks[EndingRules.statueId], (l.x + 1, l.y));
      expect(
          TownRules.move(const TownState(), EndingRules.statueId, 5, 5).town,
          isNull);
      expect(ended.build(EndingRules.statueId), isNull);
    });
  });

  group('echoes of the turning point', () {
    final oren = kWorldEvents.def('lore_oren_future')!;
    test('only the turning-point echo stops after the end', () {
      expect(EndingRules.isTurningPointEcho(oren), isTrue);
      expect(EndingRules.eventAllowed(oren, ended: false), isTrue);
      expect(EndingRules.eventAllowed(oren, ended: true), isFalse);
      for (final d in kWorldEvents.events) {
        if (d.id == oren.id) continue;
        expect(EndingRules.eventAllowed(d, ended: true), isTrue, reason: d.id);
      }
    });

    test('the roll never picks it once the era ended', () {
      const ctx = WorldEventContext(residents: {'oren'}, eraEnded: true);
      for (var day = 15; day < 400; day += 5) {
        final r = WorldEventRules.roll(7, day, kWorldEvents, ctx: ctx);
        expect(r.any((a) => a.def == oren.id), isFalse);
      }
    });
  });

  group('save', () {
    test('town JSON round trip (save and wire)', () {
      final t = const TownState().copyWith(ending: _ending);
      expect(TownState.fromJson(t.toJson()).ending, _ending);
      expect(TownState.fromJson(t.farmJson()).ending, _ending);
      expect(TownState.fromJson(const TownState().toJson()).ending, isNull);
    });

    test('the event travels', () {
      const j = EventJson();
      final back = j.fromJson(j.toJson(const EraEndedEvent(_ending)));
      expect((back as EraEndedEvent).ending, _ending);
    });
  });
}
