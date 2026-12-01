import '../data/ascension_catalog.dart';
import '../data/build_templates_catalog.dart';
import '../data/duel_npc_catalog.dart';
import '../models/ascension.dart';
import '../models/attributes.dart';
import '../models/battle_state.dart';
import '../models/passive_tree.dart';
import '../models/player_state.dart';
import '../models/weapon.dart';
import 'battle_engine.dart';
import 'build_template_rules.dart';
import 'companion_ai.dart';
import 'duel_rules.dart';
import 'mulberry32.dart';
import 'progression_rules.dart';

/// The NPC fighters and the fights nobody watches (docs/specs/
/// tournament.md § 4.1 and § 5.3).
class DuelNpcRules {
  const DuelNpcRules(this.progression);
  final ProgressionRules progression;

  /// [npc] at the duel level, always the same. Without its template (a
  /// damaged data file) it has a plain build and the first ascension of
  /// its class, so a tournament never gets stuck.
  BattlePartyMember member(DuelNpcDef npc) {
    final catalog = progression.catalog;
    final rules = BuildTemplateRules(progression);
    final level = DuelRules.level;
    BuildTemplate? t;
    for (final x in kBuildTemplates) {
      if (x.id == npc.templateId && x.classId == npc.classId) t = x;
    }
    final type = t == null || t.weapons.isEmpty
        ? null
        : rules.weapons.typeOf(t.weapons.first);
    WeaponDef? weapon;
    for (final pass in [type, null]) {
      for (final w in catalog.weapons.values) {
        if (w.classId != npc.classId ||
            w.level > level ||
            (pass != null && w.type != pass)) {
          continue;
        }
        if (weapon == null ||
            w.level > weapon.level ||
            (w.level == weapon.level && w.id.compareTo(weapon.id) < 0)) {
          weapon = w;
        }
      }
      if (weapon != null) break;
    }
    final own = kAscensions[t?.ascensionId];
    final asc = own != null && own.classId == npc.classId
        ? own
        : kAscensions.values
            .where((a) => a.classId == npc.classId)
            .firstOrNull;
    final nodes = <String>[];
    if (t != null && asc != null) {
      var points =
          BuildTemplateRules.trialsAt(level) * AscensionProgress.pointsPerTrial;
      for (final n in t.ascensionOrder) {
        final cost = asc.node(n)?.cost ?? 0;
        if (cost == 0) continue;
        if (cost > points) break;
        points -= cost;
        nodes.add(n);
      }
    }
    return BattlePartyMember(
      id: npc.id,
      name: npc.name,
      build: PlayerBuild(
        classId: npc.classId,
        level: level,
        attributes: t == null
            ? PlayerAttributes.base(
                catalog.classes[npc.classId]!.baseAttributes)
            : rules.attributesAt(npc.classId, t.attributes, level),
        equippedWeapon: weapon!,
        passiveProgress: PlayerPassiveProgress([
          if (t != null)
            for (final s in rules.timeline(t).steps)
              if (s.level <= level) s.node
        ]),
        ascension: asc == null
            ? AscensionProgress.empty
            : AscensionProgress(id: asc.id, nodes: nodes),
        ultSel: t?.ultActive,
      ),
    );
  }

  /// Plays a whole duel at once; the same [seed] gives the same winner.
  /// Returns whether [a] won.
  bool firstWins(BattlePartyMember a, BattlePartyMember b, int seed) {
    final catalog = progression.catalog;
    final engine = BattleEngine(
        stats: progression.stats, catalog: catalog, random: mulberry32(seed));
    final ai = CompanionAi(catalog);
    final first = BattlePartyMember(id: 'f0', name: a.name, build: a.build);
    final second = BattlePartyMember(id: 'f1', name: b.name, build: b.build);
    var s = engine.startDuel(a: first, b: second, seed: seed).state;
    for (var i = 0; i < 2000 && !s.ended; i++) {
      final cur = s.current;
      BattleStep? next;
      if (cur != null && cur.alive && cur.isPlayer) {
        final pick = ai.choose(s, cur.id);
        for (final c in [if (pick != null) pick, ...CompanionAi.fallbacks]) {
          next = engine.command(s, cur.id, c);
          if (next != null) break;
        }
        next ??= engine.timeout(s);
      } else if (cur != null && cur.alive) {
        next = engine.enemyTurn(s);
      }
      if (next == null) {
        if (cur != null) s = s.copy()..currentId = null;
        next = engine.nextTurn(s);
      }
      s = next.state;
    }
    return (s.duel!.winner ?? s.duel!.first) == 'f0';
  }
}
