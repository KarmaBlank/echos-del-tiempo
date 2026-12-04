import 'package:echos_del_tiempo/game_engine/data/classes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/data/passive_tree_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/apprentice.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/apprentice_help_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/passive_tree_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/progression_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/stats_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kael's daily drill (apprentices.md § 10).
void main() {
  TownState town(List<String> npcs, {int day = 3, int seed = 7}) =>
      TownState(
        sky: SkyState(seed: seed, day: day),
        apprentices: {
          for (final n in npcs)
            n: ApprenticeState(n, name: 'Aldo', announceDay: 0, arrivalDay: 1),
        },
      );
  const at = (100.0, 100.0);

  /// [player] hits from the dummy itself at [now].
  DrillHit? hit(TownState s, String player,
          {double now = 10, double? last, double crit = 0, double dx = 0}) =>
      ApprenticeHelpRules.drillHit(s, player,
          dummy: at,
          px: at.$1 + dx,
          py: at.$2,
          now: now,
          lastHit: last,
          critChance: crit);

  /// A player whose drill today is [k].
  String playerWith(TownState s, DrillKind k) {
    for (var i = 0;; i++) {
      if (ApprenticeHelpRules.drill(s, 'p$i', s.sky.day) == k) return 'p$i';
    }
  }

  test('solo con el aprendiz de Kael', () {
    expect(ApprenticeHelpRules.drill(town(const []), 'Ana', 3), isNull);
    expect(ApprenticeHelpRules.drill(town(const ['ilda']), 'Ana', 3), isNull);
    expect(hit(town(const ['ilda']), 'Ana'), isNull);
    expect(ApprenticeHelpRules.drill(town(const ['kael']), 'Ana', 3), isNotNull);
    // Without the dummy (no house) the host takes no hit.
    expect(
        ApprenticeHelpRules.drillHit(town(const ['kael']), 'Ana',
            dummy: null, px: 0, py: 0, now: 1, critChance: 1),
        isNull);
  });

  test('determinista por semilla, día y jugador, y salen los dos tipos', () {
    final a = town(const ['kael'], seed: 5), b = town(const ['kael'], seed: 5);
    final seen = <DrillKind>{};
    for (var d = 1; d < 40; d++) {
      for (final p in ['Ana', 'Beto']) {
        final k = ApprenticeHelpRules.drill(a, p, d);
        expect(k, ApprenticeHelpRules.drill(b, p, d));
        seen.add(k!);
      }
    }
    expect(seen, DrillKind.values.toSet());
  });

  test('pegar 5 veces completa, y una vez por día', () {
    var s = town(const ['kael']);
    final p = playerWith(s, DrillKind.hits);
    var now = 10.0;
    for (var i = 1; i <= ApprenticeHelpRules.drillHits; i++) {
      final h = hit(s, p, now: now, last: now - 1)!;
      s = h.town;
      expect(h.done, i == ApprenticeHelpRules.drillHits);
      expect(ApprenticeHelpRules.drillProgress(s, p, 3), i);
      now += 1;
    }
    expect(ApprenticeHelpRules.drillDone(s, p, 3), isTrue);
    expect(hit(s, p, now: now + 5), isNull);
    // A new day clears `daily`: a new drill.
    final next = s.copyWith(sky: const SkyState(seed: 7, day: 4), daily: const {});
    expect(ApprenticeHelpRules.drillDone(next, p, 4), isFalse);
  });

  test('el crítico lo tira el anfitrión y completa', () {
    var s = town(const ['kael']);
    final p = playerWith(s, DrillKind.crit);
    final miss = hit(s, p, crit: 0)!;
    expect(miss.crit, isFalse);
    expect(miss.done, isFalse);
    expect(ApprenticeHelpRules.drillProgress(miss.town, p, 3), 0);
    s = miss.town;
    final h = hit(s, p, now: 11, last: 10, crit: 1)!;
    expect(h.crit, isTrue);
    expect(h.done, isTrue);
    expect(hit(h.town, p, now: 20, crit: 1), isNull);
  });

  test('límite de ritmo', () {
    final s = town(const ['kael']);
    expect(hit(s, 'Ana', now: 10, last: 9.8), isNull);
    expect(hit(s, 'Ana', now: 10, last: 10 - ApprenticeHelpRules.drillGapSec),
        isNotNull);
  });

  test('fuera de alcance se rechaza', () {
    final s = town(const ['kael']);
    expect(hit(s, 'Ana', dx: ApprenticeHelpRules.drillReach + 1), isNull);
    expect(hit(s, 'Ana', dx: ApprenticeHelpRules.drillReach - 1), isNotNull);
  });

  test('cuenta de XP: 7 % de lo que falta, +50 % si está bajo el promedio', () {
    final p = PlayerProfile(name: 'Ana', classId: 'guerrero', level: 5, xp: 0);
    expect(ApprenticeHelpRules.drillXp(p, 1000, 5), 70);
    expect(ApprenticeHelpRules.drillXp(p, 1000, 4), 70);
    expect(ApprenticeHelpRules.drillXp(p, 1000, 5.5), 105);
    final q = p.copyWith(xp: 900);
    expect(ApprenticeHelpRules.drillXp(q, 1000, 1), 7);
    expect(ApprenticeHelpRules.drillXp(q, 0, 1), 0);
  });

  test('con la XP del entrenamiento se sube de nivel', () {
    final rules = ProgressionRules(
        stats: StatsCalculator(
            classes: kClasses, treeRules: PassiveTreeRules(kPassiveTree)));
    final need = ProgressionRules.xpNeed(5);
    final p = PlayerProfile(
        name: 'Ana', classId: 'guerrero', level: 5, xp: need - 10);
    final xp = ApprenticeHelpRules.drillXp(p, need, 9);
    expect(xp, greaterThanOrEqualTo(1));
    final g = rules.gainXp(p, xp + 10);
    expect(g.levelsGained, 1);
    expect(g.profile.level, 6);
  });

  test('el progreso sobrevive al guardado', () {
    var s = town(const ['kael']);
    s = hit(s, 'Ana')!.town;
    final back = TownState.fromJson(s.toJson());
    expect(ApprenticeHelpRules.drillProgress(back, 'Ana', 3),
        ApprenticeHelpRules.drillProgress(s, 'Ana', 3));
    expect(back.daily[ApprenticeHelpRules.drillTriesKey('Ana', 3)], 1);
    // An old save without drill keys loads with no progress.
    final old = TownState.fromJson(town(const ['kael']).toJson());
    expect(ApprenticeHelpRules.drillProgress(old, 'Ana', 3), 0);
  });
}
