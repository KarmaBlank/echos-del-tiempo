import 'dart:math' as math;

import '../data/ascension_catalog.dart';
import '../data/game_catalog.dart';
import '../data/tuning_catalog.dart';
import '../models/ascension.dart';
import '../models/attributes.dart';
import '../models/passive_tree.dart';
import '../models/player_state.dart';
import '../models/weapon.dart';
import 'js_math.dart';
import 'stats_calculator.dart';

/// Even power and limits of a duel (docs/specs/tournament.md § 5). Works
/// on copies: it never touches the profile.
abstract final class DuelRules {
  static TuningDef get _t => tuning(TuningId.duel);

  static int get level => _t.i('duelLevel');
  static int get minLevel => _t.i('minLevel');

  /// Whether a character can sign up (§ 3): level and ascension. Only for
  /// the real tournament; the test mode asks for nothing.
  static bool canEnter(
          {required String classId,
          required int level,
          required AscensionProgress ascension}) =>
      level >= minLevel && kAscensions[ascension.id]?.classId == classId;

  /// [limit]: the room's seconds per turn, `null` without limit.
  static double turnSec(double? limit) =>
      _t.d(limit == null ? 'turnSecLong' : 'turnSec');
  static double get reconnectSec => _t.d('reconnectSec');
  static double get introSec => _t.d('introSec');
  static double get endSec => _t.d('endSec');

  static int get maxTurns => _t.i('maxTurns');
  static int get maxPassives => _t.i('maxPassives');

  /// Step of NPC power above or below the players' average (§ 5.3.1).
  static double get npcSpread => _t.d('npcSpread');
  static int get maxTimeouts => _t.i('maxTimeouts');
  static int get maxControl => _t.i('maxControl');
  static double get breakMult => _t.d('breakMult');

  /// Damage multiplier of [round], for duels that take too long (§ 5.2).
  static double rise(int round) {
    final from = _t.i('riseFrom');
    return from <= 0 || round < from
        ? 1
        : 1 + _t.d('risePer') * (round - from + 1);
  }

  static double damageMult(int round) => _t.d('dmgMult') * rise(round);
  static double get healMult => _t.d('healMult');

  /// Teams (tournament.md § 14): less damage the bigger the largest side,
  /// the same for both sides, so focus fire doesn't end a fighter early.
  static double teamMult(int size) =>
      size <= 1 ? 1 : math.pow(size, -_t.d('teamDmgExp')).toDouble();

  /// [first]: nobody has dealt damage in this duel yet (`firstHitMult`).
  /// [size]: fighters of the largest side.
  static int damage(int amount, int round,
          {bool first = false, int size = 1}) =>
      amount <= 0
          ? 0
          : math.max(
              1,
              jsRound(amount *
                  damageMult(round) *
                  teamMult(size) *
                  (first ? _t.d('firstHitMult') : 1)));

  static int heal(int amount) =>
      amount <= 0 ? 0 : math.max(1, jsRound(amount * _t.d('healMult')));

  static double _class(String stat, String classId) =>
      (_t.values['$stat.$classId'] ?? 1).toDouble();

  static List<String> _first(List<String> nodes, String cap) {
    final n = _t.i(cap);
    return n <= 0 || nodes.length <= n ? nodes : nodes.sublist(0, n);
  }

  /// [b] at the duel level, without meals or trade power, and with the
  /// nodes that count in a duel.
  static PlayerBuild build(PlayerBuild b) => PlayerBuild(
        classId: b.classId,
        level: level,
        attributes: b.attributes,
        equippedWeapon: b.equippedWeapon,
        weaponUpgrades: b.weaponUpgrades,
        passiveProgress: PlayerPassiveProgress(
            _first(b.passiveProgress.takenNodeIds, 'maxPassives')),
        item: b.item,
        ascension: b.ascension.copyWith(
            nodes: _first(b.ascension.nodes, 'maxAscension')),
        ultSel: b.ultSel,
        ultLevel: b.ultLevel,
        mastery: b.mastery,
        colors: b.colors,
      );

  /// The standard build [b] is compared with: same class and weapon type,
  /// the best plain base of the duel level, half of the points in what
  /// makes it hit harder and half in VIT.
  static PlayerBuild reference(
      PlayerBuild b, StatsCalculator stats, GameCatalog catalog) {
    var weapon = b.equippedWeapon;
    WeaponDef? best;
    for (final w in catalog.weapons.values) {
      if (w.classId != b.classId ||
          w.type != weapon.type ||
          w.level > level) {
        continue;
      }
      if (best == null ||
          w.level > best.level ||
          (w.level == best.level && w.id.compareTo(best.id) < 0)) {
        best = w;
      }
    }
    weapon = best ?? weapon;
    final points = math.max(0, level - 1) * kAttrPerPoint;
    final offense = points ~/ 2;
    PlayerBuild with_(Attribute a) => PlayerBuild(
          classId: b.classId,
          level: level,
          attributes: PlayerAttributes.base(
                  catalog.classes[b.classId]!.baseAttributes)
              .add({a: offense}).add({Attribute.vit: points - offense}),
          equippedWeapon: weapon,
        );
    PlayerBuild? pick;
    var power = -1;
    for (final a in Attribute.values) {
      final candidate = with_(a);
      final d = stats.calculate(candidate);
      final p = math.max(d.attack, d.magic);
      if (p > power) {
        power = p;
        pick = candidate;
      }
    }
    return pick!;
  }

  /// [d] (the fighter's stats, without battle bonuses) kept between
  /// `statMin` and `statMax` of [ref]; stats whose reference is 0 have
  /// their own cap.
  ///
  /// [classId] adds what evens out the classes between themselves.
  static DerivedStats even(
      DerivedStats d, DerivedStats ref, String classId) {
    final hp = _class('hp', classId), power = _class('power', classId);
    final speed = ref.speed +
        (_t.d('speedBase') - ref.speed) * _t.d('speedMix').clamp(0.0, 1.0);
    final lo = _t.d('statMin'), hi = _t.d('statMax');
    double near(double v, double r) => v.clamp(r * lo, r * hi).toDouble();
    int nearI(int v, int r, [double mult = 1]) =>
        jsRound(near(v.toDouble(), r.toDouble()) * mult);
    double cap(double v, String stat) {
      final c = _t.d('cap.$stat');
      return v.clamp(-c, c).toDouble();
    }

    final stacks = _t.i('cap.status');
    return DerivedStats(
      maxHp: math.max(1, nearI(d.maxHp, ref.maxHp, hp)),
      maxMp: nearI(d.maxMp, ref.maxMp),
      speed: ref.speed <= 0
          ? speed
          : near(d.speed, ref.speed) / ref.speed * speed,
      critChance: near(d.critChance, ref.critChance),
      critMultiplier: near(d.critMultiplier, ref.critMultiplier),
      defense: nearI(d.defense, ref.defense),
      defensePercent: near(d.defensePercent, ref.defensePercent),
      attack: math.max(1, nearI(d.attack, ref.attack, power)),
      magic: math.max(1, nearI(d.magic, ref.magic, power)),
      ultChargeBonus: cap(d.ultChargeBonus, 'ult'),
      healBonus: cap(d.healBonus, 'heal'),
      keystones: d.keystones,
      mechanics: d.mechanics,
      statusBonus: {
        for (final e in d.statusBonus.entries)
          e.key: e.value.clamp(-stacks, stacks),
      },
      lifeSteal: cap(d.lifeSteal, 'lifeSteal'),
      regenPerTurn: cap(d.regenPerTurn, 'regen'),
      statusResist: d.statusResist
          .clamp(-_t.i('cap.statusResist'), _t.i('cap.statusResist')),
      healReceived: cap(d.healReceived, 'healReceived'),
      breakdown: d.breakdown,
    );
  }
}
