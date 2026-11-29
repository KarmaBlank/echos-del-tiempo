import 'dart:math' as math;

import '../data/game_catalog.dart';
import '../data/tuning_catalog.dart';
import '../models/attributes.dart';
import '../models/player_state.dart';
import '../models/weapon.dart';
import 'js_math.dart';
import 'stats_calculator.dart';

/// Even power and limits of a duel (docs/specs/tournament.md § 5). Works
/// on copies: it never touches the profile.
abstract final class DuelRules {
  static TuningDef get _t => tuning(TuningId.duel);

  static int get level => _t.i('duelLevel');
  static int get maxTurns => _t.i('maxTurns');
  static int get maxTimeouts => _t.i('maxTimeouts');
  static int get maxControl => _t.i('maxControl');
  static double get breakMult => _t.d('breakMult');

  static int damage(int amount) =>
      amount <= 0 ? 0 : math.max(1, jsRound(amount * _t.d('dmgMult')));

  static int heal(int amount) =>
      amount <= 0 ? 0 : math.max(1, jsRound(amount * _t.d('healMult')));

  /// [b] at the duel level, without meals or trade power.
  static PlayerBuild build(PlayerBuild b) => PlayerBuild(
        classId: b.classId,
        level: level,
        attributes: b.attributes,
        equippedWeapon: b.equippedWeapon,
        weaponUpgrades: b.weaponUpgrades,
        passiveProgress: b.passiveProgress,
        item: b.item,
        ascension: b.ascension,
        ultSel: b.ultSel,
        ultLevel: b.ultLevel,
        mastery: b.mastery,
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
  static DerivedStats even(DerivedStats d, DerivedStats ref) {
    final lo = _t.d('statMin'), hi = _t.d('statMax');
    double near(double v, double r) => v.clamp(r * lo, r * hi).toDouble();
    int nearI(int v, int r) => jsRound(near(v.toDouble(), r.toDouble()));
    double cap(double v, String stat) {
      final c = _t.d('cap.$stat');
      return v.clamp(-c, c).toDouble();
    }

    final stacks = _t.i('cap.status');
    return DerivedStats(
      maxHp: math.max(1, nearI(d.maxHp, ref.maxHp)),
      maxMp: nearI(d.maxMp, ref.maxMp),
      speed: near(d.speed, ref.speed),
      critChance: near(d.critChance, ref.critChance),
      critMultiplier: near(d.critMultiplier, ref.critMultiplier),
      defense: nearI(d.defense, ref.defense),
      defensePercent: near(d.defensePercent, ref.defensePercent),
      attack: math.max(1, nearI(d.attack, ref.attack)),
      magic: math.max(1, nearI(d.magic, ref.magic)),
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
