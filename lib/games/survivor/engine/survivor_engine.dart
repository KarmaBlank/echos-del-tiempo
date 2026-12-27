import 'dart:math' as math;
import 'dart:typed_data';

import 'survivor_catalog.dart';
import 'survivor_layout.dart';

/// Run state (§ 2).
enum RunStatus { running, victory, defeat }

/// Visual marks the screen turns into effects (§ 10). Never game state.
abstract final class MarkKind {
  static const slash = 0, death = 1, damage = 2, bossChest = 3, zap = 4;
  static const slam = 5, chestOpen = 6, riftBlast = 7, siege = 8, combo = 9;
  static const selfRevive = 10, beamFire = 11, beamFrost = 12, beamShock = 13;
  static const mineBlast = 14, finalBoss = 15, dash = 16, nova = 17;
  static const aegis = 18, roll = 19, frenzy = 20, rewind = 21, storm = 22;
  static const snare = 23, bossSpawn = 24, rail = 25, shardPop = 26;
  static const riposte = 27;

  /// A run event starts (value = [RunEvent] index) or ends well/badly.
  static const event = 28, eventWon = 29, eventLost = 30;

  /// A player's ping (value = the player's slot in the party).
  static const ping = 31;

  /// A boss enters its second phase; a boss altar breaks (§ 13.21).
  static const bossPhase = 32, altarBreak = 33;

  /// The necromancer calls its horde; the engineer overclocks (§ 13.23).
  static const horde = 34, overclock = 35;

  /// A hero drinks a kept potion (§ 13.24).
  static const potion = 36;

  /// A weapon evolved (§ 13.27): value is its [WeaponKind] index.
  static const evolve = 37;

  /// An evolved ring pulls back in; a shot jumps to another foe (§ 13.37).
  static const implode = 38, hop = 39;

  /// Spin's full circle and Combo's huge cut (§ 13.37): value is
  /// element index × 1000 + reach.
  static const spin = 40, bigCut = 41;

  /// § 13.40: a fusion; value = the base weapon's index.
  static const fusion = 42;
}

/// Who joins a run: the hero and the permanent perks of its player
/// (§ 9, meta progression travels in the `hello`).
class PlayerSetup {
  const PlayerSetup(this.heroId, {this.meta = const {}, this.locked = const {}});
  final String heroId;
  final Map<String, int> meta;

  /// Weapons this player has not unlocked yet (achievements, § 13.13):
  /// never offered to them.
  final Set<String> locked;
}

class SHero {
  SHero(this.id, this.heroId, this.x, this.y,
      {this.meta = const {}, this.locked = const {}})
      : def = SurvivorCatalog.hero(heroId) {
    weapons[mainWeapon] = tree(TreeNode.drill) ? 2 : 1;
    hp = maxHp;
    rerolls = metaLevel(MetaPerk.reroll);
    revives = metaLevel(MetaPerk.revival);
    potions = metaLevel(MetaPerk.reserve);
    banishes = SurvivorCatalog.banishes + metaLevel(MetaPerk.exile);
    // Head start (§ 13.28): a few upgrades before the first gem.
    pendingPicks = metaLevel(MetaPerk.headstart);
    // The ability equipped in the tree (§ 13.27), if it was unlocked.
    final (a, b) = def.alternates;
    active = meta['act:${a.name}'] == 1 && tree(TreeNode.altA)
        ? a
        : meta['act:${b.name}'] == 1 && tree(TreeNode.altB)
            ? b
            : def.active;
  }

  /// Skill tree nodes bought for this hero (§ 13.27), sent in [meta] as
  /// `t:<node>`.
  bool tree(TreeNode n) => (meta['t:${n.name}'] ?? 0) >= 1;

  /// Ranks of a minor tree node (§ 13.31), 0 when not bought.
  int nodeRank(TreeNode n) => (meta['t:${n.name}'] ?? 0).clamp(0, n.maxRank);
  bool cap(Capstone c) => tree(TreeNode.capstone) && def.capstone == c;

  /// The ability on SPACE: the hero's own or one its tree unlocked.
  late ActiveKind active;
  double get activeCooldown =>
      active.cooldown *
      (tree(TreeNode.quick) ? 0.75 : 1) *
      (1 - 0.04 * nodeRank(TreeNode.focus));

  /// Twice (§ 13.28): a second use stored while the first recharges.
  bool spare = false;

  /// Afterglow (§ 13.28): seconds of +25% damage after the ability.
  double glow = 0;

  /// Zeal (§ 13.31): seconds of extra might after the ability.
  double zealT = 0;

  /// Kills toward the next Repetition volley (§ 13.33).
  int repeatKills = 0;

  /// Hero rules (§ 13.33). Warrior's Streak: kills in a row without
  /// being hit, and seconds since the last kill. Mage's Channel: 0..1.
  int streak = 0;

  /// Marksman (§ 13.33): where its own weapon points, (0, 0) until the
  /// mouse moved.
  double aimX = 0, aimY = 0;

  /// The weapon this hero starts with: its own, or the one it chose
  /// (Marksman, § 13.33).
  WeaponKind get mainWeapon {
    for (final w in SurvivorCatalog.marksmanWeapons) {
      if (meta['sw:${w.name}'] == 1 && trait == HeroTrait.volley) return w;
    }
    return def.weapon;
  }

  /// Whether [w] fires where the mouse points.
  bool aims(WeaponKind w) =>
      trait == HeroTrait.volley && w == mainWeapon && (aimX != 0 || aimY != 0);
  double streakIdle = 0;
  double channel = 0;

  /// Berserker's Blood (§ 13.34): seconds since the last kill.
  double bloodIdle = 0;

  /// Trapper and Engineer (§ 13.34): mines or turrets ready to place
  /// with a click.
  int charges = 0;

  /// Necromancer's Souls (§ 13.34).
  int souls = 0, hordeSouls = 0;

  /// Reaction's field (§ 13.34): one every half second at most.
  double fieldCd = 0;

  /// Whether this hero places [w] by hand instead of where it stands.
  bool placesBy(WeaponKind w) =>
      (trait == HeroTrait.trapper && w == WeaponKind.mine) ||
      (trait == HeroTrait.engineering && w == WeaponKind.turret);

  /// What the hero's rule shows on the HUD, 0..100 (§ 13.33).
  int get ruleValue => switch (trait) {
        HeroTrait.fury => streak,
        HeroTrait.affinity => (channel * 100).round(),
        HeroTrait.bloodthirst =>
          ((traitII ? 110 : 80) * (1 - hp / maxHp)).round(),
        HeroTrait.trapper || HeroTrait.engineering => charges,
        HeroTrait.necromancy => souls,
        HeroTrait.elemental => combos,
        _ => 0,
      };

  /// Seconds standing still (Stance) and without being hurt (Second
  /// wind), and until the Barrier is up again (§ 13.28).
  double still = 0, calm = 0, barrierCd = 0;

  /// Cards in each offer (Insight adds one, § 13.28).
  int get offerSize => 3 + metaLevel(MetaPerk.insight);

  int get maxWeapons => SurvivorCatalog.maxWeapons + (cap(Capstone.gear) ? 1 : 0);
  int get maxPassives =>
      SurvivorCatalog.maxPassives + (cap(Capstone.hand) ? 1 : 0);

  /// Stillness (capstone): seconds until it can stop time again.
  double stillCd = 0;

  /// Swapping (§ 13.27): the offer to go back to.
  List<String> swapFrom = const [];

  /// Offers in a row without a partner passive it needs (§ 13.30).
  int partnerDry = 0;

  final String id;
  final String heroId;
  final HeroDef def;

  /// Permanent perks (MetaPerk.name → level).
  final Map<String, int> meta;
  final Set<String> locked;

  /// For the achievements: combos set off and allies raised.
  int combos = 0, revivesGiven = 0;

  /// Element each weapon picked at level 5 and the axis it evolved on
  /// (`dmg`, `spd`, `area`), § 13.23.
  final affinity = <WeaponKind, Element>{};
  final evoAxis = <WeaponKind, String>{};

  /// Fusions (§ 13.40): base → the partner it carries, the elements both
  /// hit with, the partner's own recharge, fusions made and whether one
  /// waits (and was put off for later).
  final fused = <WeaponKind, WeaponKind>{};
  final fusedEl = <WeaponKind, (Element, Element)>{};
  final riderCd = <WeaponKind, double>{};
  int fusions = 0, fusionTick = 0;
  bool fusionReady = false, fusionLater = false;

  /// Weapons whose evolution was put off until the next fusion tick.
  final evoLater = <WeaponKind>{};

  /// Holy (§ 13.39): seconds until this hero heals from a holy death again.
  double holyCd = 0;

  /// Whether [w] fires inside a fused weapon.
  bool rides(WeaponKind w) => fused.containsValue(w);

  /// Cuts each Combo weapon swung (§ 13.37): every third one is huge.
  final swings = <WeaponKind, int>{};

  /// The evolution form a weapon took (§ 13.37), null before or with an
  /// old axis.
  EvoForm? formOf(WeaponKind w) =>
      (weapons[w] ?? 0) >= SurvivorCatalog.evoLevel
          ? EvoForm.byName(evoAxis[w])
          : null;

  /// Weapons that picked life steal as their affinity (§ 13.25), and the
  /// life the hero can still steal this second.
  final leech = <WeaponKind>{};
  double leechBudget = 0;

  /// Options thrown out for this run, and how many more it can throw.
  final banished = <String>{};
  int banishes = SurvivorCatalog.banishes;

  /// Seconds left of double damage (Adrenaline), of the horde
  /// (necromancer) and of the overclock (engineer).
  double adrenaline = 0, horde = 0, overclock = 0;

  /// Kills toward the next spark (Spark).
  int sparkKills = 0;

  /// Potions kept for later (§ 13.24), drunk on Q, and the stacks of
  /// overflow damage taken once everything was maxed.
  int potions = 0, surge = 0;

  /// Last Stand is on: the passive and under half life.
  bool get lastStand => passive(PassiveKind.lastStand) > 0 && hp < maxHp / 2;
  int metaLevel(MetaPerk m) => (meta[m.name] ?? 0).clamp(0, m.maxLevel);

  double x, y;
  double hp = 1;
  double fx = 1, fy = 0;
  double inX = 0, inY = 0;
  bool downed = false;
  double revive = 0;
  double hurt = 0;
  double invuln = 0;
  double frenzy = 0;

  /// Dash or roll in course: seconds left, speed, whether it burns foes
  /// on the way, and who it already hit.
  double dashLeft = 0, dashVx = 0, dashVy = 0, dashPower = 1;
  bool dashBurns = false;
  final dashHits = <int>{};

  /// Altar blessing: more damage and speed while it lasts (§ 13.10).
  double blessing = 0;
  double activeCd = 0;
  double riposteCd = 0;
  int kills = 0;
  int pendingPicks = 0;

  /// The maxed-out upgrade this hero always takes (§ 13.41), one of
  /// [SurvivorEngine.alwaysOptions]; null = ask every time.
  String? always;
  int rerolls = 0;
  int revives = 0;
  int prismCycle = 0;
  List<String> offer = const [];
  final weapons = <WeaponKind, int>{};
  final passives = <PassiveKind, int>{};
  final cooldowns = <WeaponKind, double>{};

  /// Trait damage factor, refreshed every step (fury, bloodthirst).
  double stepMul = 1;

  /// Last [SurvivorCatalog.echoWindow] seconds of (x, y, hp) (§ 5).
  final trail = <(double, double, double)>[];
  double trailClock = 0;
  double echoClock = 0;

  int passive(PassiveKind p) => passives[p] ?? 0;
  HeroTrait get trait => def.trait;

  double get maxHp =>
      (def.maxHp +
          20 * passive(PassiveKind.vitality) +
          20 * metaLevel(MetaPerk.vitality)) *
      (1 + 0.05 * nodeRank(TreeNode.vigor)) *
      (trait == HeroTrait.bulwark && tree(TreeNode.traitII) ? 1.2 : 1) *
      (tree(TreeNode.glass) ? 0.75 : 1) *
      (tree(TreeNode.stone) ? 1.4 : 1);

  /// The essence branch: steps of the hero's own trait (§ 13.27).
  bool get traitI => tree(TreeNode.traitI);
  bool get traitII => tree(TreeNode.traitII);
  double get speed =>
      def.speed *
      (1 +
          0.08 * passive(PassiveKind.agility) +
          0.05 * metaLevel(MetaPerk.agility)) *
      (blessing > 0 ? 1.15 : 1) *
      (lastStand ? 1 + 0.08 * passive(PassiveKind.lastStand) : 1) *
      (tree(TreeNode.stone) ? 0.88 : 1) *
      (1 + 0.02 * nodeRank(TreeNode.stride));
  double get might =>
      (1 + 0.12 * passive(PassiveKind.might) + 0.10 * metaLevel(MetaPerk.might)) *
      (1 + SurvivorCatalog.surgeStep * surge) *
      stepMul *
      (blessing > 0 ? 1.3 : 1) *
      (tree(TreeNode.glass) ? 1.35 : 1) *
      (glow > 0 ? 1.25 : 1) *
      (1 + 0.02 * nodeRank(TreeNode.fury)) *
      (zealT > 0 ? 1 + 0.04 * nodeRank(TreeNode.zeal) : 1) *
      (still >= 1 ? 1 + 0.10 * metaLevel(MetaPerk.stance) : 1);
  double get haste =>
      (1 -
          0.07 * passive(PassiveKind.spirit) -
          0.04 * metaLevel(MetaPerk.spirit)) *
      (1 - 0.02 * nodeRank(TreeNode.precision)) *
      (frenzy > 0 ? 0.5 : 1);
  double get reach =>
      1 +
      0.12 * passive(PassiveKind.reach) +
      0.05 * metaLevel(MetaPerk.reach);
  double get pickup =>
      (60.0 + 28 * passive(PassiveKind.magnet) + 20 * metaLevel(MetaPerk.magnet)) *
      (1 + 0.08 * nodeRank(TreeNode.gather));
  double get regen =>
      0.5 * metaLevel(MetaPerk.vitality) +
      0.25 * nodeRank(TreeNode.mend) +
      (calm >= 4 ? 1.0 * metaLevel(MetaPerk.secondWind) : 0);
  double get echoPeriod => trait == HeroTrait.chrono
      ? (traitI ? 20 : 25)
      : SurvivorCatalog.echoEvery - 8 * metaLevel(MetaPerk.echoes);
  double get echoMul =>
      trait == HeroTrait.chrono ? 1 : SurvivorCatalog.echoDamage;
  int get maxEchoes => trait == HeroTrait.chrono
      ? (traitII ? 5 : 4)
      : SurvivorCatalog.maxEchoesPerPlayer;
  double get comboMul =>
      (1 + 0.25 * metaLevel(MetaPerk.elements)) *
      (trait == HeroTrait.elemental ? (traitII ? 1.5 : 1.25) : 1);
  double get statusMul =>
      (1 + 0.15 * metaLevel(MetaPerk.linger));

  /// Rank of [w]'s affinity (§ 13.26): 0 without one; grows with the
  /// weapon's level and with other weapons sharing it.
  int rank(WeaponKind w) {
    final lv = weapons[w] ?? 0;
    final int base;
    if (leech.contains(w)) {
      base = SurvivorCatalog.affinityRank(
          lv, leech.where(weapons.containsKey).length);
    } else {
      final a = affinity[w];
      if (a == null) return 0;
      final same = affinity.entries
          .where((e) => e.value == a && weapons.containsKey(e.key))
          .length;
      base = SurvivorCatalog.affinityRank(lv, same);
    }
    if (base == 0) return 0;
    return (base + rankBonus(w)).clamp(1, SurvivorCatalog.maxRank);
  }

  /// Ranks the Altar and the tree add to [w]'s affinity (§ 13.27).
  int rankBonus(WeaponKind w) =>
      metaLevel(MetaPerk.roots) +
      (w == mainWeapon && tree(TreeNode.signature) ? 1 : 0) +
      (leech.contains(w) && cap(Capstone.thirst) ? 1 : 0);

  /// Best life-steal rank, which sets the heal cap per second.
  int get leechRank =>
      leech.fold(0, (best, w) => math.max(best, rank(w)));
  WeaponKind get primary => weapons.keys.first;

  /// Extra projectiles from the Amount passive (levels 2 and 5).
  int get amountBonus {
    final a = passive(PassiveKind.amount);
    return a >= 5 ? 2 : (a >= 2 ? 1 : 0);
  }
}

class SFoe {
  SFoe(this.uid, this.kind, this.x, this.y, this.hp, {this.elite = false})
      : def = SurvivorCatalog.foes[kind],
        maxHp = hp;
  final int uid;
  final int kind;
  final FoeDef def;
  final bool elite;
  double x, y;
  double hp;
  final double maxHp;
  double flash = 0;
  double kx = 0, ky = 0;
  double frozen = 0;

  /// Seconds until a Guard shield can shove it again (§ 13.27).
  double shoved = 0;

  /// Already hit once (First strike, § 13.28).
  bool struck = false;

  /// Seconds left in the hourglass's sand (§ 13.29): +20% damage taken.
  double sand = 0;

  /// Burning, frozen, shocked or echoing (§ 13.29).
  bool get marked => status.values.any((t) => t > 0);
  double lastDamage = 0;

  /// Seconds pressing against a wall; past a limit the foe slips
  /// Unused since foes follow the flow field (kept for old callers).
  double stuck = 0, ghost = 0;
  String lastHit = '';

  /// The treasure runner: flees, does no harm, leaves riches.
  bool runner = false;

  /// Walking toward the left (the sprite turns that way).
  bool faceLeft = false;

  /// Gone without a trace (a runner when its event ends): no loot.
  bool vanished = false;

  /// Element → seconds left (§ 4.4).
  final status = <Element, double>{};

  /// Ranked affinities on it (§ 13.26): burn and cold per second, slow
  /// and extra damage taken. Zero means the plain status.
  double burn = 0, bite = 0, slow = 0, amp = 0;

  /// Element → the two-element weapon that put it there (see `_hit`).
  final statusSrc = <Element, String>{};

  /// Seconds until this foe can suffer another combo, or another fusion
  /// of an evolved weapon (§ 13.23).
  double comboCd = 0, fuseCd = 0;

  /// § 13.39: poison stacks, and how much water slows it.
  int poison = 0;
  double soak = 0;

  /// Boss freezes in a row (each one shorter) and the time until one of
  /// them is forgotten.
  int freezes = 0;
  double chillTimer = 0;

  /// Elite traits, one bit per [EliteTrait] (§ 13.21).
  int traits = 0;
  bool hasTrait(EliteTrait t) => traits & (1 << t.index) != 0;

  /// Shield trait: damage it soaks before life, and the wait before it
  /// grows back.
  double shield = 0, shieldMax = 0, shieldWait = 0;

  /// Shooters and summoners: seconds to the next attack; a shooter aims
  /// ([aim] > 0, drawn as a warning) before it spits.
  double attackCd = 2, aim = 0;
  double aimX = 0, aimY = 0;

  /// Where it looks (toward its hero): armored foes are hard in front.
  double fx = 1, fy = 0;

  /// Attacks and phases, bosses only.
  BossBrain? brain;
  double get radius => def.radius * (elite ? 1.4 : 1);
  bool has(Element e) => (status[e] ?? 0) > 0;
}

/// Run events (§ 13.10), one at each of [SurvivorCatalog.eventTimes].
abstract final class RunEvent {
  static const meteors = 0, cursed = 1, runner = 2, zone = 3, altar = 4;
  static const count = 5;
}

/// Projectile kinds on the wire (`pr`).
enum ShotKind {
  bolt,
  axe,
  spear,
  orb,
  dagger,
  anchor,
  quarrel,
  mine,
  bomb,
  shard,
  rod,
  vortex,

  /// Not shots: the necromancer's minions and the engineer's turrets,
  /// sent with the shots so clients glide them the same way.
  minion,
  turret,

  /// A foe's or boss's shot (§ 13.21): it hurts heroes, not foes.
  spit,

  /// The pendulum (§ 13.29): swings out from its hero and back.
  pendulum,

  /// Table-built weapons (§ 13.30): drawn with their weapon's sprite.
  missile,
  lob,
  zone,

  /// The flying cut of the Wave form (§ 13.37).
  wave,
}

/// A minion or a turret (§ 13.23).
class SPet {
  SPet(this.owner, this.x, this.y, {this.turret = false});
  final String owner;
  final bool turret;
  double x, y;
  double cd = 0;
  bool faceLeft = false;
  int id = 0;
}

class SShot {
  SShot(this.kind, this.owner, this.x, this.y, this.vx, this.vy,
      {required this.damage,
      required this.life,
      this.pierce = 0,
      this.radius = 8,
      this.gravity = 0,
      this.el = Element.none,
      this.el2 = Element.none});
  /// The table-built weapon that fired it (§ 13.30), -1 for others.
  int wpn = -1;
  final ShotKind kind;
  final String owner;
  double x, y, vx, vy;
  final double damage;
  double life;
  int pierce;
  final double radius;
  final double gravity;
  final Element el, el2;
  final hit = <int>{};
  double spin = 0;

  /// Fired by a weapon with life steal (§ 13.25), and the rank of that
  /// weapon's affinity (§ 13.26).
  bool leech = false;
  int rank = 0;
  double age = 0;
  bool turned = false;

  /// Stable id for the wire, so clients can glide it between snapshots
  /// (0 until first sent).
  int id = 0;

  /// Orbs (tome): which slot of how many, and per-foe re-hit times.
  int slot = 0, slots = 1;
  double orbitR = 0;
  final rehit = <int, double>{};
  bool fromEcho = false;

  /// Mines, bombs, vortexes: blast / pull radius.
  double blast = 0;

  /// Rods and vortexes: seconds to the next tick.
  double tick = 0;

  /// The evolution form of the weapon that fired it (§ 13.37), and how
  /// many times a Bounce shot already jumped.
  EvoForm? form;
  int bounces = 0;
}

/// A replay of a hero's last minute that fires its first weapon (§ 5).
class SEcho {
  SEcho(this.owner, this.heroId, this.weapon, this.level, this.path, this.mul);
  final String owner;
  final String heroId;
  final WeaponKind weapon;
  final int level;
  final List<(double, double, double)> path;
  final double mul;
  double t = 0;
  double cooldown = 0;
  double x = 0, y = 0;
  double fx = 1, fy = 0;
  late final String tag = '$owner~${identityHashCode(this)}';
  bool get done => t >= path.length * SurvivorCatalog.echoSample;
}

/// A rift (§ 3.5): warns, then blows up.
class SRift {
  SRift(this.x, this.y, this.r, this.fuse, {this.damage, this.hurtsFoes = true})
      : total = fuse;
  final double x, y, r;
  double fuse;
  final double total;

  /// Damage to heroes inside (null = the usual rift blast).
  final double? damage;
  final bool hurtsFoes;
}

/// A boss's attack state (§ 13.21).
class BossBrain {
  BossBrain(this.kit);
  final BossKit kit;

  /// Seconds to the next attack.
  double cd = 3;

  /// The attack under way (null = walking) and its clock.
  BossMove? move;
  BossMove? last;
  double busy = 0, total = 0;
  int phase = 1;

  /// Ward: the only element that hurts it, and for how long.
  Element ward = Element.none;
  double wardLeft = 0;

  /// The phase that already raised altars (once per phase).
  int altarsPhase = 0;

  /// Leap: from and to; height above the ground (drawn).
  double fromX = 0, fromY = 0, toX = 0, toY = 0, height = 0;

  /// Charge: warning left, direction, distance left, heroes already hit.
  double warn = 0, dirX = 0, dirY = 0, left = 0;
  final struck = <String>{};
  SLane? lane;

  /// Ring: waves left, time to the next, turning angle.
  int waves = 0;
  double waveClock = 0, angle = 0;
}

/// A burning puddle (§ 13.21). Boss ones chase the nearest hero.
class SPool {
  SPool(this.x, this.y, this.r, this.life, this.dps, {this.speed = 0})
      : total = life;
  double x, y;
  final double r, dps, speed, total;
  double life;
}

/// The lane a boss is about to ram along: drawn red while it waits.
class SLane {
  SLane(this.x1, this.y1, this.x2, this.y2, this.w, this.warn) : total = warn;
  final double x1, y1, x2, y2, w, total;
  double warn;
}

/// A boss altar: while one stands, its boss takes no damage. A hero
/// standing on it breaks it.
class SBossAltar {
  SBossAltar(this.boss, this.x, this.y);
  final int boss;
  final double x, y;
  double progress = 0;
  double life = 30;
}

/// The whole simulation, pure Dart (§ 7). Only the host runs it; clients
/// get [toSnapshot] by the network.
class SurvivorEngine {
  SurvivorEngine(
      {required Map<String, PlayerSetup> heroes,
      this.seed = 7,
      this.map = 0,
      int tier = 0})
      : tier = tier.clamp(0, SurvivorCatalog.maxTier),
        _rng = math.Random(seed),
        mapDef = SurvivorCatalog.maps[map.clamp(0, SurvivorCatalog.maps.length - 1)],
        layout = SurvivorLayout.of(seed, map) {
    var i = 0;
    for (final e in heroes.entries) {
      final a = i * math.pi * 2 / heroes.length;
      final (sx, sy) = layout.pushOut(layout.startX + math.cos(a) * 24,
          layout.startY + math.sin(a) * 24, 7);
      final p = players[e.key] =
          SHero(e.key, e.value.heroId, sx, sy,
              meta: e.value.meta, locked: e.value.locked);
      // Soloist (§ 13.31) starts with its slots empty.
      if (p.metaLevel(MetaPerk.arsenal) > 0 && !p.tree(TreeNode.lone)) {
        final spare = WeaponKind.values
            .where((w) =>
                !p.weapons.containsKey(w) &&
                !SurvivorCatalog.othersSignature(w, p.mainWeapon, p.def.weapon) &&
                !p.locked.contains(w.name))
            .toList();
        p.weapons[spare[_rng.nextInt(spare.length)]] = 1;
      }
      if (p.pendingPicks > 0) _nextOffer(p);
      i++;
    }
  }

  final int seed;
  final int map;

  /// Vigil level of the map (§ 13.14): 0 = normal, up to maxTier.
  final int tier;

  /// Run events cleared by the party (achievements).
  int eventsWon = 0;
  final MapDef mapDef;
  final SurvivorLayout layout;
  final math.Random _rng;
  final players = <String, SHero>{};
  final foes = <SFoe>[];
  final shots = <SShot>[];
  final gems = <(double, double, int)>[];

  /// Some gem is flying to a hero: snapshots then carry the gems every
  /// time, so clients see them glide (§ 13.31).
  bool gemsFlying = false;
  final echoes = <SEcho>[];
  final rifts = <SRift>[];
  final chests = <(double, double)>[];

  /// Life potions lying around (§ 13.31): whoever picks one heals.
  final potions = <(double, double)>[];
  double _potionClock = SurvivorCatalog.potionEvery;

  /// Minions and turrets of the signature weapons (§ 13.23).
  final pets = <SPet>[];

  /// Foe projectiles, puddles, ram lanes and boss altars (§ 13.21).
  final foeShots = <SShot>[];
  final pools = <SPool>[];
  final lanes = <SLane>[];
  final bossAltars = <SBossAltar>[];
  final _delayed = <(double, void Function())>[];

  /// Short-lived visual marks: kind ([MarkKind]), x, y, angle or value.
  /// Readers keep their own cursor ([markCount]).
  final marks = <(int, double, double, double)>[];
  int _marksDropped = 0;
  int _marksThisStep = 0;

  /// Marks ever made (cursor for [toSnapshot]'s `sinceMark`).
  int get markCount => _marksDropped + marks.length;

  void _mark(int kind, double x, double y, double v) {
    if (kind == MarkKind.damage && _marksThisStep > 48) return;
    _marksThisStep++;
    marks.add((kind, x, y, v));
  }

  double time = 0;
  int level = 1;
  int xp = 0;
  double _xpAcc = 0;
  RunStatus status = RunStatus.running;
  int _uid = 0;
  int _shotUid = 0;
  int _zap = 0;
  int bossesKilled = 0;
  int combos = 0;
  bool finalSpawned = false;

  /// Volleys fired by echoes (tests and stats).
  int echoVolleys = 0;
  double _spawnDebt = 0;
  double _chestClock = 60;

  /// Who paused the room (`null` = running). Anyone pauses, anyone
  /// resumes (§ 13.7).
  String? pausedBy;

  /// Seconds the room has waited for level-up picks (§ 13.7).
  double pickWait = 0;

  /// After this many seconds waiting, pending picks are taken for the
  /// slow players (first option).
  static const pickTimeout = 30.0;

  /// Some hero still has to pick: the run waits for everyone.
  bool get waitingPicks =>
      players.values.any((p) => p.pendingPicks > 0 && p.offer.isNotEmpty);
  double _riftClock = 60;
  final _bossesDone = <int>{};
  final _siegesDone = <int>{};

  int get xpToNext => SurvivorCatalog.xpToNext(level, players.length);

  double get _xpMul =>
      1 +
      0.08 *
          players.values
              .map((p) => p.metaLevel(MetaPerk.wisdom))
              .fold(0, math.max) +
      0.06 *
          players.values
              .map((p) => p.passive(PassiveKind.growth))
              .fold(0, (a, b) => a + b);

  // ------------------------------------------------------------------
  // Input
  // ------------------------------------------------------------------

  /// The mouse direction of a hero that aims its own weapon (§ 13.33).
  void setAim(String id, double x, double y) {
    final p = players[id];
    if (p == null || !x.isFinite || !y.isFinite) return;
    final len = math.sqrt(x * x + y * y);
    if (len < 1e-3) return;
    p.aimX = x / len;
    p.aimY = y / len;
  }

  void setInput(String id, double x, double y) {
    final p = players[id];
    if (p == null) return;
    final len = math.sqrt(x * x + y * y);
    if (len > 1) {
      x /= len;
      y /= len;
    }
    p.inX = x.isFinite ? x : 0;
    p.inY = y.isFinite ? y : 0;
  }

  /// The hero takes option [index] of its current offer.
  /// Soloist (§ 13.31): what the start weapon gains from the empty
  /// weapon slots, 0 without the node.
  static double loneBonus(SHero h) => h.tree(TreeNode.lone)
      ? SurvivorCatalog.loneEach * math.max(0, h.maxWeapons - h.weapons.length)
      : 0;

  /// [pick] with this index passes: takes nothing (§ 13.31).
  static const passIndex = -2;

  /// Whether [offer] can be passed: not affinities, evolutions or the
  /// second step of a swap, which are choices of their own.
  static bool canPass(List<String> offer) =>
      offer.isNotEmpty &&
      !offer.any((o) =>
          o.startsWith('a:') ||
          o.startsWith('e:') ||
          o.startsWith('d:') ||
          o.startsWith('f:'));

  void pick(String id, int index) {
    final p = players[id];
    if (p == null || p.pendingPicks <= 0) return;
    if (index == passIndex && canPass(p.offer)) {
      p.pendingPicks--;
      _nextOffer(p);
      return;
    }
    if (index < 0 || index >= p.offer.length) return;
    final o = p.offer[index];
    if (o == fusionLater) {
      // § 13.40: the fusion waits; this level-up gets its normal offer.
      p.fusionLater = true;
      _nextOffer(p);
      return;
    }
    if (o == evolveLater) {
      // § 13.40: that weapon waits, so it can still fuse.
      final w = WeaponKind.byName(p.offer.first.split(':')[1]);
      if (w != null) p.evoLater.add(w);
      _nextOffer(p);
      return;
    }
    if (o.startsWith('x:')) {
      // Swapping (§ 13.27): first what goes out, or back.
      final inn = o.substring(2);
      final weapon = inn.startsWith('w:');
      p.swapFrom = p.offer;
      p.offer = [
        if (weapon)
          for (final w in p.weapons.keys) 'd:w:${w.name}:$inn'
        else
          for (final k in p.passives.keys) 'd:p:${k.name}:$inn',
        'back',
      ];
      return;
    }
    if (o == 'back') {
      p.offer = p.swapFrom.isEmpty ? _rollOffer(p) : p.swapFrom;
      p.swapFrom = const [];
      return;
    }
    if (o.startsWith('d:')) {
      _swap(p, o);
      p.swapFrom = const [];
    } else {
      _apply(p, o);
    }
    p.pendingPicks--;
    _nextOffer(p);
  }

  /// The option that puts a fusion off (§ 13.40).
  static const fusionLater = 'f:later';

  /// The option that puts an evolution off (§ 13.40).
  static const evolveLater = 'e:later';

  /// § 13.40: every two minutes a hero gets one fusion to make.
  void _fusionClock(SHero p) {
    final t = (time / SurvivorCatalog.fusionEvery).floor();
    if (t <= p.fusionTick) return;
    p.fusionTick = t;
    p.evoLater.clear();
    if (p.fusions >= p.maxWeapons) return;
    p.fusionReady = true;
    p.fusionLater = false;
  }

  /// The pairs [p] can fuse now, base first, the most levels first.
  static List<(WeaponKind, WeaponKind)> fusionPairs(SHero p) {
    final ok = [
      for (final e in p.weapons.entries)
        if (e.value >= SurvivorCatalog.fusionLevel &&
            e.value < SurvivorCatalog.evoLevel &&
            !SurvivorCatalog.unfusable.contains(e.key) &&
            !p.fusedEl.containsKey(e.key))
          e.key,
    ]..sort((a, b) => a.index - b.index);
    final pairs = <(WeaponKind, WeaponKind)>[
      for (var i = 0; i < ok.length; i++)
        for (var j = i + 1; j < ok.length; j++) (ok[i], ok[j]),
    ];
    int lv((WeaponKind, WeaponKind) q) => p.weapons[q.$1]! + p.weapons[q.$2]!;
    pairs.sort((x, y) => lv(y) - lv(x));
    return pairs;
  }

  /// Fuses [a] and [b] of [p] (§ 13.40): the base keeps its slot, the
  /// partner rides inside it, both hit with the fusion's elements.
  void fuse(SHero p, WeaponKind a, WeaponKind b) {
    if (!fusionPairs(p).contains(SurvivorCatalog.fusionPair(a, b))) return;
    final (base, rider) = SurvivorCatalog.fusionPair(a, b);
    final els = SurvivorCatalog.fusedElements(_element(p, base), _element(p, rider));
    final lv = math.max(p.weapons[base]!, p.weapons.remove(rider)!);
    p.weapons[base] = lv;
    p.cooldowns.remove(rider);
    p.leech.remove(rider);
    p.affinity.remove(rider);
    p.fused[base] = rider;
    p.fusedEl[base] = els;
    p.fusedEl[rider] = els;
    p.fusions++;
    p.fusionReady = false;
    p.fusionLater = false;
    p.evoLater
      ..remove(base)
      ..remove(rider);
    _mark(MarkKind.fusion, p.x, p.y, base.index.toDouble());
  }

  /// `d:<kind>:<out>:<kind>:<in>`: [out] leaves and [in] comes in with
  /// half its levels, at least one (§ 13.27).
  void _swap(SHero p, String o) {
    final parts = o.split(':');
    if (parts.length < 5) return;
    if (parts[1] == 'w') {
      final out = WeaponKind.byName(parts[2]), inn = WeaponKind.byName(parts[4]);
      if (out == null || inn == null || !p.weapons.containsKey(out)) return;
      final lv = math.min(p.weapons.remove(out)!, SurvivorCatalog.maxWeaponLevel);
      p.affinity.remove(out);
      p.leech.remove(out);
      p.evoAxis.remove(out);
      p.evoLater.remove(out);
      p.cooldowns.remove(out);
      if (p.fused.remove(out) case final rider?) {
        p.fusedEl.remove(rider);
        p.riderCd.remove(rider);
        if (rider == WeaponKind.tome) {
          shots.removeWhere((s) => s.kind == ShotKind.orb && s.owner == p.id);
        }
      }
      p.fusedEl.remove(out);
      if (out == WeaponKind.minions || out == WeaponKind.turret) {
        pets.removeWhere(
            (m) => m.owner == p.id && m.turret == (out == WeaponKind.turret));
      }
      if (out == WeaponKind.tome) {
        shots.removeWhere((s) => s.kind == ShotKind.orb && s.owner == p.id);
      }
      p.weapons[inn] = math.max(1, (lv + 1) ~/ 2);
    } else {
      final out = PassiveKind.byName(parts[2]), inn = PassiveKind.byName(parts[4]);
      if (out == null || inn == null || !p.passives.containsKey(out)) return;
      final lv = p.passives.remove(out)!;
      p.passives[inn] = math.max(1, (lv + 1) ~/ 2);
      p.hp = math.min(p.hp, p.maxHp);
    }
    _mark(MarkKind.potion, p.x, p.y, 0);
  }

  /// Spends one re-roll (Altar perk) on a new offer.
  void reroll(String id) {
    final p = players[id];
    if (p == null || p.pendingPicks <= 0 || p.rerolls <= 0) return;
    p.rerolls--;
    _nextOffer(p);
  }

  /// [id] pauses ([on]) or resumes the whole room.
  void setPaused(String id, bool on) {
    if (!players.containsKey(id) || status != RunStatus.running) return;
    pausedBy = on ? id : null;
  }

  void removePlayer(String id) {
    if (pausedBy == id) pausedBy = null;
    players.remove(id);
    shots.removeWhere((s) => s.owner.split('~').first == id);
    echoes.removeWhere((e) => e.owner == id);
    pets.removeWhere((m) => m.owner == id);
    _checkDefeat();
  }

  // ------------------------------------------------------------------
  // Step
  // ------------------------------------------------------------------

  void step(double dt) {
    if (status != RunStatus.running || players.isEmpty) return;
    dt = dt.clamp(0, 0.1);
    if (pausedBy != null) return;
    // Level-ups stop the run until every hero picked (§ 13.7).
    if (waitingPicks) {
      pickWait += dt;
      if (pickWait < pickTimeout) return;
      for (final p in players.values) {
        while (p.pendingPicks > 0 && p.offer.isNotEmpty) {
          pick(p.id, 0);
        }
      }
    }
    pickWait = 0;
    time += dt;
    _marksThisStep = 0;
    if (marks.length > 500) {
      _marksDropped += marks.length - 500;
      marks.removeRange(0, marks.length - 500);
    }
    _movePlayers(dt);
    _spawn(dt);
    _events(dt);
    _moveFoes(dt);
    _statuses(dt);
    _hurtPlayers(dt);
    _shields();
    _stepHazards(dt);
    _revive(dt);
    for (final p in players.values) {
      _fusionClock(p);
      p.holyCd = math.max(0, p.holyCd - dt);
      if (!p.downed) _fireWeapons(p, dt);
    }
    _stepEchoes(dt);
    _stepShots(dt);
    _runDelayed();
    _reap();
    _stepGems(dt);
    _stepPotions(dt);
    _checkDefeat();
  }

  void _movePlayers(double dt) {
    for (final p in players.values) {
      p.hurt = math.max(0, p.hurt - dt);
      p.riposteCd = math.max(0, p.riposteCd - dt);
      p.invuln = math.max(0, p.invuln - dt);
      p.frenzy = math.max(0, p.frenzy - dt);
      p.blessing = math.max(0, p.blessing - dt);
      p.activeCd = math.max(0, p.activeCd - dt);
      if (p.activeCd <= 0 && !p.spare && p.tree(TreeNode.twice)) {
        // Twice: the ready use is stored and the next starts charging.
        p.spare = true;
        p.activeCd = p.activeCooldown;
      }
      p.glow = math.max(0, p.glow - dt);
      p.zealT = math.max(0, p.zealT - dt);
      p.barrierCd = math.max(0, p.barrierCd - dt);
      p.calm += dt;
      p.still = p.inX == 0 && p.inY == 0 ? p.still + dt : 0;
      p.stillCd = math.max(0, p.stillCd - dt);
      p.adrenaline = math.max(0, p.adrenaline - dt);
      p.horde = math.max(0, p.horde - dt);
      p.fieldCd = math.max(0, p.fieldCd - dt);
      p.overclock = math.max(0, p.overclock - dt);
      if (p.downed) continue;
      p.hp = math.min(p.maxHp, p.hp + p.regen * dt);
      if (p.leech.isNotEmpty || p.cap(Capstone.thirst)) {
        // Life steal refills its per-second allowance (§ 13.25).
        final cap = p.maxHp * SurvivorCatalog.leechCapPct(p.leechRank);
        p.leechBudget = math.min(cap, p.leechBudget + cap * dt);
      }
      if (p.inX != 0 || p.inY != 0) {
        final l = math.sqrt(p.inX * p.inX + p.inY * p.inY);
        p.fx = p.inX / l;
        p.fy = p.inY / l;
      }
      if (p.dashLeft > 0) {
        _stepDash(p, dt);
      } else {
        final (nx, ny) = layout.pushOut(
            p.x + p.inX * p.speed * dt, p.y + p.inY * p.speed * dt, 7);
        p.x = nx;
        p.y = ny;
      }
      // Trait damage factor.
      var mul = 1.0;
      if (p.trait == HeroTrait.fury) {
        // Streak (§ 13.33): +2% per kill in a row; after 3 s without a
        // kill it fades, a stack every 0.4 s.
        p.streakIdle += dt;
        if (p.streakIdle > 3 && p.streak > 0) {
          p.streakIdle -= 0.4;
          p.streak--;
        }
        mul *= 1 + p.streak * (p.traitI ? 0.03 : 0.02);
      }
      if (p.trait == HeroTrait.affinity) {
        // Channel (§ 13.33): standing still builds power, moving spends it.
        final moving = p.inX != 0 || p.inY != 0 || p.dashLeft > 0;
        p.channel = (p.channel +
                (moving ? -0.6 : (p.traitI ? 0.4 : 0.25)) * dt)
            .clamp(0.0, 1.0);
        mul *= 1 + p.channel * (p.traitII ? 1.5 : 1.0);
      }
      if (p.trait == HeroTrait.bloodthirst) {
        // Blood (§ 13.34): 2 s without a kill and the life runs out,
        // never below 1.
        p.bloodIdle += dt;
        if (p.bloodIdle > SurvivorCatalog.bloodGrace && p.hp > 1) {
          p.hp = math.max(1, p.hp - SurvivorCatalog.bloodDrain * p.maxHp * dt);
        }
        mul *= 1 + (p.traitII ? 1.1 : 0.8) * (1 - p.hp / p.maxHp);
      }
      if (p.adrenaline > 0) mul *= 2;
      if (p.lastStand) mul *= 1 + 0.1 * p.passive(PassiveKind.lastStand);
      p.stepMul = mul;
      p.trailClock += dt;
      while (p.trailClock >= SurvivorCatalog.echoSample) {
        p.trailClock -= SurvivorCatalog.echoSample;
        p.trail.add((p.x, p.y, p.hp));
        const cap = SurvivorCatalog.echoWindow ~/ SurvivorCatalog.echoSample;
        if (p.trail.length > cap) p.trail.removeAt(0);
      }
    }
  }

  Iterable<SHero> get _standing => players.values.where((p) => !p.downed);

  List<int> get _pool {
    final pool = <int>[];
    final minute = time ~/ 60;
    for (final w in mapDef.waves.entries) {
      for (final id in w.value) {
        final i = SurvivorCatalog.foeIndex(id);
        // Vigil I and up: shooters come two minutes early (§ 13.21).
        final early = tier >= SurvivorCatalog.tierShootersEarly &&
            i >= 0 &&
            SurvivorCatalog.foes[i].role == FoeRole.shooter;
        if ((early ? math.max(0, w.key - 2) : w.key) <= minute) pool.add(i);
      }
    }
    return pool;
  }

  void _spawn(double dt) {
    for (final b in mapDef.bosses.entries) {
      if (time >= b.key && !_bossesDone.contains(b.key)) {
        _bossesDone.add(b.key);
        final f = _spawnFoe(SurvivorCatalog.foeIndex(b.value));
        if (f != null) _mark(MarkKind.bossSpawn, f.x, f.y, f.kind.toDouble());
      }
    }
    if (!finalSpawned && time >= SurvivorCatalog.runSeconds) {
      finalSpawned = true;
      final f = _spawnFoe(SurvivorCatalog.foeIndex(mapDef.finalBoss));
      if (f != null) _mark(MarkKind.finalBoss, f.x, f.y, f.kind.toDouble());
    }
    final n = players.length;
    final rate = (0.9 + math.min(time, 600) / 34) *
        (0.6 + 0.4 * n) *
        (finalSpawned ? 0.5 : 1) *
        (1 + 0.12 * tier);
    _spawnDebt += rate * dt;
    final pool = _pool;
    while (_spawnDebt >= 1) {
      _spawnDebt -= 1;
      if (foes.length >= SurvivorCatalog.maxFoes || pool.isEmpty) continue;
      // The newest foes are a bit more likely (§ 3.2).
      final i = pool.length <= 2
          ? _rng.nextInt(pool.length)
          : math.max(_rng.nextInt(pool.length), _rng.nextInt(pool.length));
      final elite = time > 90 &&
          _rng.nextDouble() < 0.012 &&
          foes.where((f) => f.elite).length < 2;
      if (SurvivorCatalog.foes[pool[i]].role == FoeRole.pack && !elite) {
        _spawnPack(pool[i]);
      } else {
        _spawnFoe(pool[i], elite: elite);
      }
    }
  }

  /// A pack (§ 13.21): a few fast foes together, ahead of where a hero
  /// walks, so they cut the way instead of trailing behind.
  void _spawnPack(int kind) {
    final alive = _standing.toList();
    if (alive.isEmpty) return;
    final p = alive[_rng.nextInt(alive.length)];
    final moving = p.inX != 0 || p.inY != 0;
    final a = moving
        ? math.atan2(p.fy, p.fx) + (_rng.nextDouble() - 0.5) * 1.2
        : _rng.nextDouble() * math.pi * 2;
    final cx = p.x + math.cos(a) * 400, cy = p.y + math.sin(a) * 290;
    final n = 3 + _rng.nextInt(2) + players.length ~/ 2;
    for (var k = 0; k < n && foes.length < SurvivorCatalog.maxFoes; k++) {
      final b = k * math.pi * 2 / n;
      _spawnFoe(kind,
          at: ((cx + math.cos(b) * 22).clamp(24.0, layout.width - 24),
              (cy + math.sin(b) * 22).clamp(24.0, layout.height - 24)));
    }
    _spawnDebt -= n * 0.6;
  }

  SFoe? _spawnFoe(int kind, {bool elite = false, (double, double)? at}) {
    final alive = _standing.toList();
    if (alive.isEmpty || kind < 0) return null;
    final def = SurvivorCatalog.foes[kind];
    double x, y;
    if (at != null) {
      (x, y) = at;
      if (!def.boss && layout.blocked(x, y, def.radius * 0.6)) return null;
    } else {
      final anchor = alive[_rng.nextInt(alive.length)];
      (double, double)? spot;
      for (var k = 0; k < 8 && spot == null; k++) {
        final a = _rng.nextDouble() * math.pi * 2;
        final sx = anchor.x + math.cos(a) * 420, sy = anchor.y + math.sin(a) * 300;
        if (sx < 24 || sy < 24 || sx > layout.width - 24 || sy > layout.height - 24) {
          continue;
        }
        if (def.boss ||
            (!layout.blocked(sx, sy, def.radius * 0.6) &&
                layout.stepsOn(layout.reach, sx, sy) >= 0)) {
          spot = (sx, sy);
        }
      }
      if (spot == null) return null;
      (x, y) = spot;
    }
    final n = players.length;
    final t = math.min(time, 660);
    final scale = def.boss
        ? (1 + t / 300) * mapDef.difficulty * (1 + 0.6 * (n - 1))
        : (1 + t / 180 + math.pow(t / 220, 2)) *
            mapDef.difficulty *
            (1 + 0.45 * (n - 1)) *
            (elite ? 6 : 1);
    final hpTier = 1 + 0.4 * tier;
    final f = SFoe(_uid++, kind, x, y, def.hp * scale * hpTier * SurvivorCatalog.foeLife, elite: elite);
    if (def.boss) f.brain = BossBrain(SurvivorCatalog.bossKit(def.id));
    if (elite && !def.boss) {
      // One trait, two from Vigil III (§ 13.21).
      final traits = [...EliteTrait.values]..shuffle(_rng);
      final n = tier >= SurvivorCatalog.tierTwoTraits ? 2 : 1;
      for (final t in traits.take(n)) {
        f.traits |= 1 << t.index;
      }
      if (f.hasTrait(EliteTrait.shield)) f.shield = f.shieldMax = f.maxHp * 0.5;
    }
    f.attackCd = 1 + _rng.nextDouble() * 2;
    foes.add(f);
    return f;
  }

  // ------------------------------------------------------------------
  // Run events (§ 3.4–3.5)
  // ------------------------------------------------------------------

  /// The run event in course ([RunEvent], -1 = none) and its clock.
  int event = -1;
  double eventLeft = 0;
  double _eventTick = 0;
  int _eventsDone = 0;

  /// Order of the events of this run: every kind once before repeats.
  late final List<int> _eventOrder = () {
    final r = math.Random(seed ^ 0x5eed);
    final a = List.generate(RunEvent.count, (i) => i)..shuffle(r);
    return [...a, r.nextInt(RunEvent.count), r.nextInt(RunEvent.count)];
  }();

  /// Cursed chest (x, y): three upgrades for everyone, and a horde.
  (double, double)? cursed;

  /// Altar (x, y, progress 0..1); a hero beside it fills it.
  (double, double, double)? altar;

  /// Closing zone (x, y, radius): outside it burns.
  (double, double, double)? zone;
  double _zoneFrom = 0;

  void _startEvent(int k) {
    event = k;
    _eventTick = 0;
    final alive = _standing.toList();
    if (alive.isEmpty) return;
    final cx = alive.map((p) => p.x).reduce((a, b) => a + b) / alive.length;
    final cy = alive.map((p) => p.y).reduce((a, b) => a + b) / alive.length;
    switch (k) {
      case RunEvent.meteors:
        eventLeft = 9;
      case RunEvent.cursed:
        eventLeft = 40;
        cursed = _freeSpotNearHero(240, 420);
        if (cursed == null) event = -1;
      case RunEvent.runner:
        eventLeft = 22;
        // One runner at a time.
        foes.removeWhere((f) => f.runner);
        final at = _freeSpotNearHero(200, 320);
        final pool = _pool;
        final f = at == null || pool.isEmpty
            ? null
            : _spawnFoe(pool.first, at: at, elite: true);
        if (f == null) {
          event = -1;
        } else {
          f.runner = true;
          f.traits = 0;
          f.shield = f.shieldMax = 0;
        }
      case RunEvent.zone:
        eventLeft = 24;
        _zoneFrom = 560;
        zone = (cx, cy, _zoneFrom);
      case RunEvent.altar:
        eventLeft = 45;
        final at = _freeSpotNearHero(220, 380);
        altar = at == null ? null : (at.$1, at.$2, 0);
        if (altar == null) event = -1;
    }
    if (event >= 0) _mark(MarkKind.event, cx, cy, k.toDouble());
  }

  void _endEvent(bool won, double x, double y) {
    if (won) eventsWon++;
    _mark(won ? MarkKind.eventWon : MarkKind.eventLost, x, y, event.toDouble());
    event = -1;
    eventLeft = 0;
    cursed = null;
    altar = null;
    zone = null;
    // Leftover runners vanish on the next reap. Never remove them here:
    // this runs while _reap walks [foes].
    for (final f in foes) {
      if (f.runner && f.hp > 0) {
        f.hp = 0;
        f.vanished = true;
      }
    }
  }

  void _stepEvent(double dt) {
    const times = SurvivorCatalog.eventTimes;
    if (event < 0 && _eventsDone < times.length && time >= times[_eventsDone]) {
      _startEvent(_eventOrder[_eventsDone % _eventOrder.length]);
      _eventsDone++;
    }
    if (event < 0) return;
    eventLeft -= dt;
    _eventTick += dt;
    final alive = _standing.toList();
    switch (event) {
      case RunEvent.meteors:
        // Falling stars: many short-fused blasts around the party.
        if (_eventTick >= 0.3 && alive.isNotEmpty) {
          _eventTick = 0;
          final p = alive[_rng.nextInt(alive.length)];
          final a = _rng.nextDouble() * math.pi * 2;
          final d = _rng.nextDouble() * 260;
          rifts.add(SRift(p.x + math.cos(a) * d, p.y + math.sin(a) * d, 40, 1.1));
        }
        if (eventLeft <= 0) _endEvent(true, 0, 0);
      case RunEvent.cursed:
        final c = cursed!;
        for (final p in alive) {
          final dx = p.x - c.$1, dy = p.y - c.$2;
          if (dx * dx + dy * dy < 22 * 22) {
            _openChest(c.$1, c.$2, 3, MarkKind.chestOpen);
            _siege();
            final pool = _pool;
            for (var i = 0; i < 2 + players.length && pool.isNotEmpty; i++) {
              final at = _freeSpotNearHero(200, 320);
              if (at != null) _spawnFoe(pool.last, at: at, elite: true);
            }
            _endEvent(true, c.$1, c.$2);
            return;
          }
        }
        if (eventLeft <= 0) _endEvent(false, c.$1, c.$2);
      case RunEvent.runner:
        if (eventLeft <= 0) {
          final f = foes.where((f) => f.runner).firstOrNull;
          _endEvent(false, f?.x ?? 0, f?.y ?? 0);
        }
      case RunEvent.zone:
        final z = zone!;
        final k = (1 - eventLeft / 24).clamp(0.0, 1.0);
        final r = _zoneFrom - (_zoneFrom - 230) * math.min(1, k * 1.3);
        zone = (z.$1, z.$2, r);
        for (final p in alive) {
          final dx = p.x - z.$1, dy = p.y - z.$2;
          if (dx * dx + dy * dy > r * r) {
            _damageHero(p, (14 + time / 25) * dt);
          }
        }
        if (eventLeft <= 0) _endEvent(true, z.$1, z.$2);
      case RunEvent.altar:
        final (ax, ay, prog) = altar!;
        final near = alive.any((p) =>
            (p.x - ax) * (p.x - ax) + (p.y - ay) * (p.y - ay) < 80 * 80);
        final next = near ? prog + dt / 18 : prog;
        altar = (ax, ay, next);
        // While it fills, the place draws foes.
        if (near && _eventTick >= 0.45) {
          _eventTick = 0;
          final pool = _pool;
          if (pool.isNotEmpty) {
            final a = _rng.nextDouble() * math.pi * 2;
            _spawnFoe(pool[_rng.nextInt(pool.length)],
                at: (ax + math.cos(a) * 300, ay + math.sin(a) * 300));
          }
        }
        if (next >= 1) {
          for (final p in players.values) {
            p.blessing = 45;
          }
          _endEvent(true, ax, ay);
        } else if (eventLeft <= 0) {
          _endEvent(false, ax, ay);
        }
    }
  }

  /// A player points at a spot for the others (§ 13.10).
  void ping(String id, double x, double y) {
    final slot = players.keys.toList().indexOf(id);
    if (slot < 0) return;
    _mark(MarkKind.ping, x.clamp(0, layout.width), y.clamp(0, layout.height),
        slot.toDouble());
  }

  void _events(double dt) {
    _stepEvent(dt);
    // Map chests.
    _chestClock -= dt;
    if (_chestClock <= 0) {
      _chestClock = 100;
      if (chests.isEmpty) {
        final at = _freeSpotNearHero(260, 480);
        if (at != null) chests.add(at);
      }
    }
    for (final c in [...chests]) {
      for (final p in _standing) {
        final dx = p.x - c.$1, dy = p.y - c.$2;
        if (dx * dx + dy * dy < 22 * 22) {
          chests.remove(c);
          _openChest(c.$1, c.$2, 1, MarkKind.chestOpen);
          break;
        }
      }
    }
    // Rifts: warn, then explode.
    if (time >= 60) {
      _riftClock -= dt;
      if (_riftClock <= 0) {
        // Fewer than before (§ 13.31): foes' shots already keep the
        // party moving.
        _riftClock = math.max(10, 20 - time / 60);
        final count = 1 + (players.length + 1) ~/ 2 + time ~/ 300;
        final alive = _standing.toList();
        for (var i = 0; i < count && alive.isNotEmpty; i++) {
          final p = alive[_rng.nextInt(alive.length)];
          final a = _rng.nextDouble() * math.pi * 2;
          final d = _rng.nextDouble() * 90;
          rifts.add(SRift(p.x + math.cos(a) * d, p.y + math.sin(a) * d, 46, 1.6));
        }
      }
    }
    for (final r in rifts) {
      r.fuse -= dt;
      if (r.fuse > 0) continue;
      _mark(MarkKind.riftBlast, r.x, r.y, r.r);
      for (final p in _standing) {
        final dx = p.x - r.x, dy = p.y - r.y;
        if (dx * dx + dy * dy < r.r * r.r) {
          _damageHero(p, r.damage ?? 18 + time / 12);
        }
      }
      if (r.hurtsFoes) {
        for (final f in [...foes]) {
          final dx = f.x - r.x, dy = f.y - r.y;
          if (dx * dx + dy * dy < r.r * r.r) _hit(f, 80, '', dx, dy);
        }
      }
    }
    rifts.removeWhere((r) => r.fuse <= 0);
    // Sieges: a ring of foes closes in on the team.
    for (final s in SurvivorCatalog.sieges) {
      if (time >= s && !_siegesDone.contains(s)) {
        _siegesDone.add(s);
        _siege();
      }
    }
  }

  void _siege() {
    final alive = _standing.toList();
    if (alive.isEmpty) return;
    final cx = alive.map((p) => p.x).reduce((a, b) => a + b) / alive.length;
    final cy = alive.map((p) => p.y).reduce((a, b) => a + b) / alive.length;
    final pool = _pool;
    final kind = pool.isEmpty ? 0 : pool[_rng.nextInt(math.min(3, pool.length))];
    final n = 28 + 8 * players.length;
    for (var i = 0; i < n; i++) {
      final a = i * math.pi * 2 / n;
      _spawnFoe(kind, at: (cx + math.cos(a) * 300, cy + math.sin(a) * 300));
    }
    _mark(MarkKind.siege, cx, cy, 300);
  }

  (double, double)? _freeSpotNearHero(double min, double max) {
    final alive = _standing.toList();
    if (alive.isEmpty) return null;
    for (var i = 0; i < 12; i++) {
      final p = alive[_rng.nextInt(alive.length)];
      final a = _rng.nextDouble() * math.pi * 2;
      final d = min + _rng.nextDouble() * (max - min);
      final x = (p.x + math.cos(a) * d).clamp(40.0, layout.width - 40);
      final y = (p.y + math.sin(a) * d).clamp(40.0, layout.height - 40);
      if (!layout.blocked(x, y, 14)) return (x, y);
    }
    return null;
  }

  void _openChest(double x, double y, int picks, int mark) {
    _mark(mark, x, y, picks.toDouble());
    for (final p in players.values) {
      p.pendingPicks += picks;
      if (!p.downed) p.hp = math.min(p.maxHp, p.hp + p.maxHp * 0.25);
      if (p.offer.isEmpty) _nextOffer(p);
    }
  }

  // ------------------------------------------------------------------
  // Foes
  // ------------------------------------------------------------------

  SHero? _nearestHero(double x, double y) {
    SHero? best;
    var bd = double.infinity;
    for (final p in _standing) {
      final d = (p.x - x) * (p.x - x) + (p.y - y) * (p.y - y);
      if (d < bd) {
        bd = d;
        best = p;
      }
    }
    return best;
  }

  /// Who a foe goes for: a Paladin close enough draws it (Oath,
  /// § 13.33); else the nearest hero.
  SHero? _foeTarget(SFoe f) {
    for (final p in _standing) {
      if (p.trait != HeroTrait.bulwark) continue;
      final dx = p.x - f.x, dy = p.y - f.y;
      if (dx * dx + dy * dy < SurvivorCatalog.oathTaunt * SurvivorCatalog.oathTaunt) {
        return p;
      }
    }
    return _nearestHero(f.x, f.y);
  }

  /// Path to the heroes around ridges, ponds and groves (§ 13.3),
  /// rebuilt a few times a second.
  Int32List? _flow;
  double _flowAge = 1;

  void _moveFoes(double dt) {
    _flowAge += dt;
    if (_flow == null || _flowAge > 0.3) {
      _flowAge = 0;
      _flow = layout.flow([for (final p in _standing) (p.x, p.y)]);
    }
    final flow = _flow!;
    // Cheap separation with a spatial hash so crowds don't stack (§ 3.3).
    final grid = _foeGrid();
    for (final f in foes) {
      f.flash = math.max(0, f.flash - dt);
      // A boss mid-attack finishes it even when frozen.
      if (f.frozen > 0) {
        f.frozen -= dt;
        if (f.brain?.move == null) continue;
      }
      final t = _foeTarget(f);
      if (t != null) {
        final dx = t.x - f.x, dy = t.y - f.y;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d > 0.01) {
          f.fx = dx / d;
          f.fy = dy / d;
        }
      }
      if (f.brain != null && _bossStep(f, t, dt)) continue;
      var vx = 0.0, vy = 0.0;
      var speed = (f.runner ? 78 : f.def.speed) *
          (f.has(Element.frost) ? 1 - SurvivorCatalog.slowPct(0) - f.slow : 1) *
          (f.has(Element.water) ? 1 - f.soak : 1) *
          (f.def.role == FoeRole.pack ? 1.15 : 1) *
          (f.hasTrait(EliteTrait.swift) ? 1.6 : 1);
      // Shooters keep their distance, summoners run away (§ 13.21).
      final keep = t == null ? 1.0 : _keepAway(f, t, dt);
      speed *= keep.abs();
      if (t != null && keep != 0) {
        // Commons walk the field around obstacles; bosses go straight.
        final step =
            f.def.boss || f.runner ? null : layout.next(flow, f.x, f.y);
        var gx = step?.$1 ?? t.x, gy = step?.$2 ?? t.y;
        if (f.runner || keep < 0) {
          // Runs away from the nearest hero.
          gx = f.x * 2 - t.x;
          gy = f.y * 2 - t.y;
        }
        final dx = gx - f.x, dy = gy - f.y;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d > 1) {
          vx = dx / d * speed;
          vy = dy / d * speed;
          // Face where it walks; a mostly vertical step keeps the side.
          if (dx.abs() > d * 0.2) f.faceLeft = dx < 0;
        }
      }
      final cx = (f.x / 32).floor(), cy = (f.y / 32).floor();
      for (var ox = -1; ox <= 1; ox++) {
        for (var oy = -1; oy <= 1; oy++) {
          for (final o in grid[_key(cx + ox, cy + oy)] ?? const <SFoe>[]) {
            if (identical(o, f)) continue;
            final dx = f.x - o.x, dy = f.y - o.y;
            final min = f.radius + o.radius;
            final d2 = dx * dx + dy * dy;
            if (d2 < min * min && d2 > 0.01) {
              final d = math.sqrt(d2);
              final push = (min - d) / min * 60;
              vx += dx / d * push;
              vy += dy / d * push;
            }
          }
        }
      }
      final wx = f.x + (vx + f.kx) * dt, wy = f.y + (vy + f.ky) * dt;
      var nx = wx, ny = wy;
      if (!f.def.boss) {
        (nx, ny) = layout.pushOut(wx, wy, math.min(f.radius * 0.6, 6));
      } else {
        nx = nx.clamp(16.0, layout.width - 16);
        ny = ny.clamp(16.0, layout.height - 16);
      }
      f.x = nx;
      f.y = ny;
      f.kx *= math.pow(0.02, dt).toDouble();
      f.ky *= math.pow(0.02, dt).toDouble();
    }
  }

  // ------------------------------------------------------------------
  // Roles, bosses and hazards (§ 13.21)
  // ------------------------------------------------------------------

  /// One blow (or one second of contact) of a foe of [def], scaled like
  /// contact damage: time, map, Vigil level.
  double _foeBlow(FoeDef def, double k) =>
      def.damage *
      (1 + time / 300) *
      (0.8 + 0.2 * mapDef.difficulty) *
      (1 + 0.2 * tier) *
      k;

  /// What share of a blow of elements [el]/[el2] gets through: 0 while
  /// boss altars stand or a ward refuses the element, more on the boss's
  /// weakness, less on its resistance.
  double _guard(SFoe f, Element el, Element el2) {
    final b = f.brain;
    if (b == null) return 1;
    if (bossAltars.any((a) => a.boss == f.uid)) return 0;
    if (b.ward != Element.none && el != b.ward && el2 != b.ward) return 0;
    var k = 1.0;
    if (b.kit.weak != Element.none && (el == b.kit.weak || el2 == b.kit.weak)) {
      k *= 1.5;
    }
    if (b.kit.resist != Element.none &&
        (el == b.kit.resist || el2 == b.kit.resist)) {
      k *= 0.5;
    }
    return k;
  }

  /// Shooters and summoners: speed factor toward their hero; 0 holds the
  /// spot, negative backs away. Also runs their attacks.
  double _keepAway(SFoe f, SHero t, double dt) {
    final role = f.def.role;
    if (f.runner || (role != FoeRole.shooter && role != FoeRole.summoner)) {
      return 1;
    }
    final dx = t.x - f.x, dy = t.y - f.y;
    final d = math.sqrt(dx * dx + dy * dy);
    f.attackCd -= dt;
    if (role == FoeRole.shooter) {
      if (f.aim > 0) {
        // Aiming: stands still, then spits at where the hero was when
        // the warning started.
        f.aim -= dt;
        if (f.aim <= 0) {
          final (ux, uy) = _dir(f.x, f.y, f.aimX, f.aimY);
          foeShots.add(SShot(ShotKind.spit, '', f.x, f.y, ux * 125, uy * 125,
              damage: _foeBlow(f.def, f.elite ? 1.3 : 0.9),
              life: 4.5,
              radius: 6));
          f.attackCd = 2.6 + _rng.nextDouble();
        }
        return 0;
      }
      if (f.attackCd <= 0 && d < 330) {
        f.aim = 0.55;
        f.aimX = t.x;
        f.aimY = t.y;
        return 0;
      }
      return d < 150 ? -0.8 : (d < 230 ? 0 : 1);
    }
    // Summoner: calls a few of the weakest foes of the map and flees.
    if (f.attackCd <= 0 && d < 420) {
      f.attackCd = 6;
      final pool = _pool;
      if (pool.isNotEmpty && foes.length < SurvivorCatalog.maxFoes - 10) {
        _mark(MarkKind.bossSpawn, f.x, f.y, -1);
        for (var k = 0; k < 3; k++) {
          final a = _rng.nextDouble() * math.pi * 2;
          final at = (f.x + math.cos(a) * 30, f.y + math.sin(a) * 30);
          _later(0, () => _spawnFoe(pool.first, at: at));
        }
      }
    }
    return d < 200 ? -1 : (d < 320 ? 0 : 1);
  }

  /// Runs a boss's attacks. True while the attack moves it (leap,
  /// charge) or holds it still (ring): its usual walk is skipped.
  bool _bossStep(SFoe f, SHero? t, double dt) {
    final b = f.brain!;
    if (b.phase == 1 && f.hp < f.maxHp * 0.5) {
      b.phase = 2;
      b.cd = math.min(b.cd, 1);
      _mark(MarkKind.bossPhase, f.x, f.y, f.kind.toDouble());
    }
    if (b.wardLeft > 0) {
      b.wardLeft -= dt;
      if (b.wardLeft <= 0) b.ward = Element.none;
    }
    final move = b.move;
    if (move == null) {
      b.cd -= dt;
      if (b.cd <= 0 && t != null) _bossStart(f, b, t);
      return b.move == BossMove.leap ||
          b.move == BossMove.charge ||
          b.move == BossMove.ring;
    }
    b.busy -= dt;
    switch (move) {
      case BossMove.leap:
        final k = (1 - b.busy / b.total).clamp(0.0, 1.0);
        f.x = b.fromX + (b.toX - b.fromX) * k;
        f.y = b.fromY + (b.toY - b.fromY) * k;
        b.height = math.sin(math.pi * k) * 80;
        if (b.busy <= 0) {
          b.height = 0;
          _bossDone(f, b);
        }
      case BossMove.charge:
        if (b.warn > 0) {
          b.warn -= dt;
          b.lane?.warn = math.max(0, b.warn);
          break;
        }
        final step = math.min(b.left, 640 * dt);
        b.left -= step;
        f.x = (f.x + b.dirX * step).clamp(16.0, layout.width - 16);
        f.y = (f.y + b.dirY * step).clamp(16.0, layout.height - 16);
        final reach = f.radius + 22;
        for (final p in _standing) {
          if (b.struck.contains(p.id)) continue;
          final dx = p.x - f.x, dy = p.y - f.y;
          if (dx * dx + dy * dy < reach * reach) {
            b.struck.add(p.id);
            _damageHero(p, _foeBlow(f.def, 1.5));
          }
        }
        if (b.left <= 0) _bossDone(f, b);
      case BossMove.ring:
        b.waveClock -= dt;
        if (b.waveClock <= 0 && b.waves > 0) {
          b.waves--;
          b.waveClock = 0.55;
          const n = 20;
          for (var i = 0; i < n; i++) {
            // Three gaps two shots wide.
            if (i % 7 < 2) continue;
            final a = b.angle + i * math.pi * 2 / n;
            foeShots.add(SShot(ShotKind.spit, '', f.x, f.y,
                math.cos(a) * 115, math.sin(a) * 115,
                damage: _foeBlow(f.def, 0.6), life: 5, radius: 7,
                el: Element.echo));
          }
          b.angle += 0.3;
        }
        if (b.waves <= 0 && b.waveClock <= 0) _bossDone(f, b);
      default:
        _bossDone(f, b);
    }
    return true;
  }

  void _bossDone(SFoe f, BossBrain b) {
    b.last = b.move;
    b.move = null;
    if (b.lane != null) lanes.remove(b.lane);
    b.lane = null;
    b.cd = (b.phase >= 2 ? 3.2 : 4.8) + _rng.nextDouble();
  }

  void _bossStart(SFoe f, BossBrain b, SHero t) {
    final third = b.phase >= 2 || tier >= SurvivorCatalog.tierThirdMove;
    final options = [
      for (final m in b.kit.moves.take(third ? 3 : 2))
        if (m != b.last &&
            !(m == BossMove.altars && b.altarsPhase == b.phase) &&
            !(m == BossMove.ward && b.wardLeft > 0))
          m
    ];
    if (options.isEmpty) {
      b.cd = 1;
      return;
    }
    final m = options[_rng.nextInt(options.length)];
    b.move = m;
    switch (m) {
      case BossMove.leap:
        b.busy = b.total = 1.2;
        b.fromX = f.x;
        b.fromY = f.y;
        b.toX = t.x.clamp(30.0, layout.width - 30);
        b.toY = t.y.clamp(30.0, layout.height - 30);
        rifts.add(SRift(b.toX, b.toY, 76, 1.2,
            damage: _foeBlow(f.def, 1.8), hurtsFoes: false));
      case BossMove.charge:
        final (ux, uy) = _dir(f.x, f.y, t.x, t.y);
        b.dirX = ux;
        b.dirY = uy;
        b.left = 470;
        b.warn = 0.75;
        b.busy = 9;
        b.struck.clear();
        final lane = SLane(f.x, f.y, f.x + ux * 470, f.y + uy * 470,
            (f.radius + 22) * 2, 0.75);
        b.lane = lane;
        lanes.add(lane);
      case BossMove.ring:
        b.waves = 3;
        b.waveClock = 0.35;
        b.angle = _rng.nextDouble() * math.pi * 2;
        b.busy = 9;
      case BossMove.pools:
        final long = tier >= SurvivorCatalog.tierLongPools ? 2 : 1;
        for (var k = 0; k < (b.phase >= 2 ? 3 : 2); k++) {
          final a = _rng.nextDouble() * math.pi * 2;
          pools.add(SPool(f.x + math.cos(a) * 50, f.y + math.sin(a) * 50, 34,
              8.0 * long, _foeBlow(f.def, 0.55),
              speed: 34 + 6.0 * k));
        }
        _mark(MarkKind.slam, f.x, f.y, 60);
      case BossMove.summon:
        final pool = _pool;
        if (pool.isNotEmpty) {
          for (var k = 0; k < 2 + players.length; k++) {
            final a = k * math.pi * 2 / (2 + players.length);
            final at = (f.x + math.cos(a) * 90, f.y + math.sin(a) * 90);
            _later(0, () => _spawnFoe(pool.last, at: at, elite: true));
          }
          _mark(MarkKind.bossSpawn, f.x, f.y, -1);
        }
      case BossMove.altars:
        b.altarsPhase = b.phase;
        final n = players.length > 2 ? 4 : 3;
        final a0 = _rng.nextDouble() * math.pi * 2;
        for (var k = 0; k < n; k++) {
          final a = a0 + k * math.pi * 2 / n;
          for (var d = 360.0; d >= 160; d -= 50) {
            final x = (f.x + math.cos(a) * d).clamp(40.0, layout.width - 40);
            final y = (f.y + math.sin(a) * d).clamp(40.0, layout.height - 40);
            if (!layout.blocked(x, y, 16)) {
              bossAltars.add(SBossAltar(f.uid, x, y));
              break;
            }
          }
        }
        _mark(MarkKind.bossPhase, f.x, f.y, f.kind.toDouble());
      case BossMove.ward:
        final els = [Element.fire, Element.frost, Element.shock, Element.echo]
          ..remove(b.kit.resist);
        b.ward = els[_rng.nextInt(els.length)];
        b.wardLeft = 7;
    }
  }

  /// Where a hero's Mirror or Guard shields are now (§ 13.27). Clients
  /// draw them with the same formula.
  static List<(double, double)> shieldSpots(
      double x, double y, int count, double orbit, double t, double phase) => [
        for (var i = 0; i < count; i++)
          (
            x + math.cos(t * SurvivorCatalog.shieldSpin + phase + i * math.pi * 2 / count) * orbit,
            y + math.sin(t * SurvivorCatalog.shieldSpin + phase + i * math.pi * 2 / count) * orbit,
          ),
      ];

  /// Mirror sends foe shots back; Guard shoves foes away. Neither hurts
  /// on its own (§ 13.27).
  void _shields() {
    for (final p in _standing) {
      final aegis = p.cap(Capstone.aegis) ? 1 : 0;
      final m = p.passive(PassiveKind.mirror);
      if (m > 0 && foeShots.isNotEmpty) {
        final spots = shieldSpots(p.x, p.y, SurvivorCatalog.shieldCount(m) + aegis,
            SurvivorCatalog.mirrorOrbit, time, 0);
        for (final s in [...foeShots]) {
          if (s.life <= 0) continue;
          final hit = spots.any((c) =>
              (s.x - c.$1) * (s.x - c.$1) + (s.y - c.$2) * (s.y - c.$2) <
              (s.radius + 9) * (s.radius + 9));
          if (!hit) continue;
          s.life = 0;
          _mark(MarkKind.zap, s.x, s.y, math.atan2(-s.vy, -s.vx));
          shots.add(SShot(ShotKind.spit, p.id, s.x, s.y, -s.vx * 1.8, -s.vy * 1.8,
              damage: (14 + 8 * m) * p.might * (aegis > 0 ? 2 : 1),
              life: 2,
              radius: s.radius,
              el: Element.echo));
        }
      }
      final g = p.passive(PassiveKind.guard);
      if (g > 0) {
        final spots = shieldSpots(p.x, p.y, SurvivorCatalog.shieldCount(g) + aegis,
            SurvivorCatalog.guardOrbit, time, math.pi / 2);
        for (final f in foes) {
          if (f.def.boss || f.runner || f.shoved > time) continue;
          for (final c in spots) {
            final dx = f.x - c.$1, dy = f.y - c.$2;
            final r = f.radius + 10;
            if (dx * dx + dy * dy > r * r) continue;
            final ox = f.x - p.x, oy = f.y - p.y;
            final d = math.max(1.0, math.sqrt(ox * ox + oy * oy));
            final k = SurvivorCatalog.guardShove * (1 + 0.15 * g) * (f.elite ? 0.4 : 1);
            f.kx += ox / d * k;
            f.ky += oy / d * k;
            f.shoved = time + 0.6;
            if (aegis > 0) _applyElement(f, Element.frost, p);
            break;
          }
        }
      }
    }
  }

  /// Foe shots, puddles and boss altars.
  void _stepHazards(double dt) {
    for (final s in foeShots) {
      s.x += s.vx * dt;
      s.y += s.vy * dt;
      s.life -= dt;
      for (final p in _standing) {
        final r = s.radius + 7;
        final dx = p.x - s.x, dy = p.y - s.y;
        if (dx * dx + dy * dy < r * r) {
          _damageHero(p, s.damage);
          s.life = 0;
          break;
        }
      }
    }
    foeShots.removeWhere((s) =>
        s.life <= 0 ||
        s.x < 0 ||
        s.y < 0 ||
        s.x > layout.width ||
        s.y > layout.height);
    for (final pl in pools) {
      pl.life -= dt;
      if (pl.speed > 0) {
        final t = _nearestHero(pl.x, pl.y);
        if (t != null) {
          final (ux, uy) = _dir(pl.x, pl.y, t.x, t.y);
          pl.x += ux * pl.speed * dt;
          pl.y += uy * pl.speed * dt;
        }
      }
      for (final p in _standing) {
        final dx = p.x - pl.x, dy = p.y - pl.y;
        if (dx * dx + dy * dy < pl.r * pl.r) _damageHero(p, pl.dps * dt);
      }
    }
    pools.removeWhere((pl) => pl.life <= 0);
    for (final a in bossAltars) {
      a.life -= dt;
      final near = _standing.any((p) =>
          (p.x - a.x) * (p.x - a.x) + (p.y - a.y) * (p.y - a.y) < 36 * 36);
      if (near) a.progress += dt / 1.8;
      if (a.progress >= 1) _mark(MarkKind.altarBreak, a.x, a.y, 0);
    }
    bossAltars.removeWhere((a) => a.progress >= 1 || a.life <= 0);
  }

  Map<int, List<SFoe>> _foeGrid() {
    final grid = <int, List<SFoe>>{};
    for (final f in foes) {
      grid.putIfAbsent(_cell(f.x, f.y), () => []).add(f);
    }
    return grid;
  }

  static int _key(int cx, int cy) => cx * 73856093 ^ cy * 19349663;
  static int _cell(double x, double y) =>
      _key((x / 32).floor(), (y / 32).floor());

  /// Burn ticks and status timers (§ 4.4).
  void _statuses(double dt) {
    for (final f in foes) {
      f.sand = math.max(0, f.sand - dt);
      f.comboCd = math.max(0, f.comboCd - dt);
      f.fuseCd = math.max(0, f.fuseCd - dt);
      if (f.shieldMax > 0) {
        f.shieldWait -= dt;
        if (f.shieldWait <= 0) {
          f.shield = math.min(f.shieldMax, f.shield + f.shieldMax * 0.25 * dt);
        }
      }
      if (f.chillTimer > 0) {
        f.chillTimer -= dt;
        if (f.chillTimer <= 0 && f.freezes > 0) {
          f.freezes--;
          f.chillTimer = SurvivorCatalog.bossFreezeDecay;
        }
      }
      if (f.status.isEmpty) continue;
      if (f.has(Element.fire)) {
        f.hp -= ((4 + time / 40) * (f.def.boss ? 2 : 1) + f.burn) *
            dt *
            _guard(f, Element.fire, Element.none);
        if (f.hp <= 0) _credit(f);
      }
      if (f.poison > 0 && f.has(Element.poison) && f.hp > 0) {
        f.hp -= (2 + time / 60) *
            f.poison *
            (f.def.boss ? 2 : 1) *
            dt *
            _guard(f, Element.poison, Element.none);
        if (f.hp <= 0) _credit(f);
      }
      if (f.bite > 0 && f.has(Element.frost) && f.hp > 0) {
        // Ranked frost bites, twice as hard while frozen (§ 13.26).
        f.hp -= f.bite *
            (f.frozen > 0 ? 2 : 1) *
            dt *
            _guard(f, Element.frost, Element.none);
        if (f.hp <= 0) _credit(f);
      }
      for (final e in f.status.keys.toList()) {
        final left = f.status[e]! - dt;
        if (left <= 0) {
          f.status.remove(e);
          f.statusSrc.remove(e);
          _clearRank(f, e);
        } else {
          f.status[e] = left;
        }
      }
    }
  }

  void _damageHero(SHero p, double dmg) {
    if (p.downed || p.invuln > 0) return;
    final barrier = p.metaLevel(MetaPerk.barrier);
    if (barrier > 0 && p.barrierCd <= 0) {
      // Barrier (§ 13.28): one blow every so often does nothing.
      p.barrierCd = SurvivorCatalog.barrierEvery(barrier);
      p.invuln = 0.3;
      _mark(MarkKind.aegis, p.x, p.y, 34);
      return;
    }
    p.calm = 0;
    if (p.trait == HeroTrait.bulwark) dmg *= p.traitI ? 0.65 : 0.75;
    // Oath (§ 13.33): allies near a Paladin share half its guard.
    if (p.trait != HeroTrait.bulwark) {
      for (final o in _standing) {
        if (o.trait != HeroTrait.bulwark) continue;
        final dx = o.x - p.x, dy = o.y - p.y;
        if (dx * dx + dy * dy < SurvivorCatalog.oathReach * SurvivorCatalog.oathReach) {
          dmg *= o.traitI ? 0.825 : 0.875;
          break;
        }
      }
    }
    // Streak (§ 13.33): a blow breaks it (halves it with Whirlwind).
    if (p.trait == HeroTrait.fury && dmg > 0.5) {
      p.streak = p.traitII ? p.streak ~/ 2 : 0;
    }
    dmg *= 1 - 0.06 * p.passive(PassiveKind.armor);
    dmg *= 1 - 0.04 * p.metaLevel(MetaPerk.armor);
    dmg *= 1 - 0.03 * p.nodeRank(TreeNode.hide);
    final rip = p.weapons[WeaponKind.riposte];
    if (rip != null && p.riposteCd <= 0) _riposte(p, rip);
    p.hp -= dmg;
    p.hurt = 0.15;
    final grace = p.metaLevel(MetaPerk.grace);
    if (grace > 0) p.invuln = math.max(p.invuln, 0.2 * grace);
    final thorns = p.metaLevel(MetaPerk.thorns);
    if (thorns > 0) {
      // Thorns (§ 13.28): whoever is close gets hurt back.
      for (final f in foes) {
        final dx = f.x - p.x, dy = f.y - p.y;
        if (dx * dx + dy * dy < 70 * 70) {
          _hit(f, 12.0 * thorns * (1 + level * 0.05), p.id, dx, dy,
              knock: 120, quiet: true);
        }
      }
    }
    if (p.hp > 0 &&
        p.hp < p.maxHp * 0.3 &&
        p.stillCd <= 0 &&
        p.cap(Capstone.stillness)) {
      // Stillness (§ 13.27): time stops around the hero.
      p.stillCd = SurvivorCatalog.stillEvery;
      _mark(MarkKind.rewind, p.x, p.y, 0);
      for (final f in foes) {
        final dx = f.x - p.x, dy = f.y - p.y;
        if (dx * dx + dy * dy < 260 * 260) _freeze(f, 3);
      }
    }
    if (p.hp > 0) return;
    p.hp = 0;
    p.downed = true;
    p.revive = 0;
  }

  /// Second chance (Altar, § 13.32): a downed hero gets up on its own,
  /// with half its life and a shockwave, when its player says so
  /// (SPACE) or when the whole party is down.
  bool _selfRevive(SHero p) {
    if (!p.downed || p.revives <= 0) return false;
    p.revives--;
    p.downed = false;
    p.revive = 0;
    p.hp = p.maxHp * 0.5;
    p.invuln = 2;
    _mark(MarkKind.selfRevive, p.x, p.y, 120);
    for (final f in foes) {
      final dx = f.x - p.x, dy = f.y - p.y;
      if (dx * dx + dy * dy < 120 * 120) _hit(f, 40, p.id, dx, dy, knock: 400);
    }
    return true;
  }

  void _hurtPlayers(double dt) {
    for (final p in _standing.toList()) {
      var dps = 0.0;
      for (final f in foes) {
        if (f.frozen > 0 || f.runner) continue;
        final r = f.radius + 8;
        final dx = f.x - p.x, dy = f.y - p.y;
        if (f.brain?.height case final h? when h > 8) continue;
        if (dx * dx + dy * dy < r * r) {
          final hit = _foeBlow(f.def, f.elite ? 1.5 : 1);
          dps += hit;
          // Vampire elites heal on what they bite (§ 13.21).
          if (f.hasTrait(EliteTrait.vampire)) {
            f.hp = math.min(f.maxHp, f.hp + hit * 3 * dt);
          }
        }
      }
      // A crowd hurts, but never kills in under ~3 s (§ 6).
      if (dps > 0) _damageHero(p, math.min(dps, p.maxHp * 0.34) * dt);
    }
  }

  void _revive(double dt) {
    for (final p in players.values) {
      if (!p.downed) continue;
      var rate = 0.0;
      SHero? helper;
      for (final o in _standing) {
        final d2 = (o.x - p.x) * (o.x - p.x) + (o.y - p.y) * (o.y - p.y);
        if (d2 < SurvivorCatalog.reviveRange * SurvivorCatalog.reviveRange) {
          rate = math.max(
              rate,
              (o.trait == HeroTrait.bulwark ? 2.0 : 1.0) *
                  (1 + 0.3 * o.metaLevel(MetaPerk.kinship)));
          helper = o;
        }
      }
      p.revive = rate > 0 ? p.revive + dt * rate : math.max(0, p.revive - dt * 0.5);
      if (p.revive >= SurvivorCatalog.reviveSeconds) {
        helper?.revivesGiven++;
        p.downed = false;
        p.revive = 0;
        p.hp = p.maxHp * 0.5;
        p.invuln = 1.5;
      }
    }
  }

  void _checkDefeat() {
    if (status == RunStatus.running &&
        players.isNotEmpty &&
        players.values.every((p) => p.downed)) {
      // Nobody left to help: whoever kept a second chance uses it.
      var up = false;
      for (final p in players.values) {
        up = _selfRevive(p) || up;
      }
      if (!up) status = RunStatus.defeat;
    }
  }

  // ------------------------------------------------------------------
  // Active abilities (§ 1.1)
  // ------------------------------------------------------------------

  void useActive(String id) {
    final p = players[id];
    if (p != null && p.downed && status == RunStatus.running) {
      _selfRevive(p);
      return;
    }
    if (p == null ||
        p.downed ||
        (p.activeCd > 0 && !p.spare) ||
        status != RunStatus.running) {
      return;
    }
    if (p.activeCd <= 0) {
      p.activeCd = p.activeCooldown;
    } else {
      p.spare = false;
    }
    // Mastery (§ 13.27): the ability reloads every weapon and heals.
    if (p.tree(TreeNode.mastery)) {
      p.cooldowns.updateAll((_, v) => 0);
      p.hp = math.min(p.maxHp, p.hp + p.maxHp * 0.08);
    }
    if (p.tree(TreeNode.afterglow)) p.glow = 5;
    // Minor nodes (§ 13.31): Recover heals, Zeal hits harder for 4 s.
    if (p.nodeRank(TreeNode.recover) case final r when r > 0) {
      p.hp = math.min(p.maxHp, p.hp + p.maxHp * 0.02 * r);
    }
    if (p.nodeRank(TreeNode.zeal) > 0) p.zealT = 4;
    final dx = p.inX != 0 || p.inY != 0 ? p.inX : p.fx;
    final dy = p.inX != 0 || p.inY != 0 ? p.inY : p.fy;
    final l = math.sqrt(dx * dx + dy * dy);
    final ux = l == 0 ? 1.0 : dx / l, uy = l == 0 ? 0.0 : dy / l;
    final power = (1 + level * 0.1) * p.might;
    switch (p.active) {
      case ActiveKind.dash:
        _mark(MarkKind.dash, p.x, p.y, math.atan2(uy, ux));
        _startDash(p, ux, uy, ActiveKind.dash, power);
        p.invuln = 0.35;
      case ActiveKind.frostNova:
        _mark(MarkKind.nova, p.x, p.y, 130);
        _area(p, 130, (f) {
          _hit(f, 15 * power, p.id, f.x - p.x, f.y - p.y, el: Element.frost);
          _freeze(f, f.def.boss ? 0.6 : 2);
        });
      case ActiveKind.aegis:
        _mark(MarkKind.aegis, p.x, p.y, 150);
        p.invuln = 2.5;
        for (final o in players.values) {
          if (o.downed) continue;
          final d2 = (o.x - p.x) * (o.x - p.x) + (o.y - p.y) * (o.y - p.y);
          if (d2 < 150 * 150) o.hp = math.min(o.maxHp, o.hp + o.maxHp * 0.25);
        }
      case ActiveKind.roll:
        _mark(MarkKind.roll, p.x, p.y, math.atan2(uy, ux));
        _startDash(p, ux, uy, ActiveKind.roll, power);
        p.invuln = 0.5;
      case ActiveKind.frenzy:
        _mark(MarkKind.frenzy, p.x, p.y, 0);
        p.frenzy = 5;
        p.cooldowns.updateAll((_, v) => 0);
      case ActiveKind.rewind:
        final back = p.trail.length - 15;
        if (back >= 0) {
          final (ox, oy, ohp) = p.trail[back];
          _mark(MarkKind.rewind, p.x, p.y, 0);
          p.x = ox;
          p.y = oy;
          p.hp = math.min(p.maxHp, math.max(p.hp, ohp));
          _mark(MarkKind.rewind, p.x, p.y, 1);
        }
        p.invuln = 0.3;
      case ActiveKind.storm:
        _mark(MarkKind.storm, p.x, p.y, 160);
        _area(p, 160, (f) {
          final dx = f.x - p.x, dy = f.y - p.y;
          _hit(f, 10 * power, p.id, dx, dy, el: Element.fire);
          _hit(f, 10 * power, p.id, dx, dy, el: Element.frost);
          _hit(f, 10 * power, p.id, dx, dy, el: Element.shock);
        });
      case ActiveKind.snare:
        _mark(MarkKind.snare, p.x, p.y, 150);
        _area(p, 150, (f) {
          _freeze(f, f.def.boss ? 1 : 3);
        });
      case ActiveKind.horde:
        _mark(MarkKind.horde, p.x, p.y, 90);
        p.horde = 8;
        // Souls (§ 13.34): the horde spends them, one more per five.
        p.hordeSouls = p.souls;
        p.souls = 0;
      case ActiveKind.overclock:
        _mark(MarkKind.overclock, p.x, p.y, 0);
        p.overclock = 5;
    }
    // Adrenaline (§ 13.23): the ability is followed by double damage.
    final adr = p.passive(PassiveKind.adrenaline);
    if (adr > 0) p.adrenaline = 1.5 + 0.5 * adr;
  }

  /// The riposte (§ 4.1): a frozen shockwave every time the hero is hit.
  void _riposte(SHero p, int lv) {
    final l = math.min(lv, SurvivorCatalog.maxWeaponLevel);
    final evo = lv >= SurvivorCatalog.evoLevel;
    p.riposteCd = math.max(0.25, _cooldown(WeaponKind.riposte, lv)) * p.haste;
    final r = (60 + 8 * l) * p.reach * (evo ? 1.25 : 1);
    _mark(MarkKind.riposte, p.x, p.y, r);
    _area(p, r, (f) {
      _hit(f, (20 + 8 * l) * p.might * (evo ? 1.5 : 1), p.id, f.x - p.x,
          f.y - p.y,
          knock: 300,
          el: WeaponKind.riposte.element,
          el2: evo ? WeaponKind.riposte.evoElement : Element.none,
          leech: p.leech.contains(WeaponKind.riposte),
          rank: p.rank(WeaponKind.riposte));
    });
  }

  /// Dash and roll travel for a moment instead of teleporting (§ 1.1):
  /// the hero is seen crossing the gap, and a client can predict it.
  void _startDash(SHero p, double ux, double uy, ActiveKind kind, double power) {
    final (dist, secs) = SurvivorCatalog.dashTravel(kind);
    p
      ..dashLeft = secs
      ..dashVx = ux * dist / secs
      ..dashVy = uy * dist / secs
      ..dashBurns = kind == ActiveKind.dash
      ..dashPower = power
      ..dashHits.clear();
  }

  void _stepDash(SHero p, double dt) {
    final t = math.min(dt, p.dashLeft);
    p.dashLeft -= dt;
    final dx = p.dashVx * t, dy = p.dashVy * t;
    final steps = math.max(1, (math.sqrt(dx * dx + dy * dy) / 10).ceil());
    for (var s = 0; s < steps; s++) {
      _blink(p, dx / steps, dy / steps);
      if (!p.dashBurns) continue;
      for (final f in [...foes]) {
        if (p.dashHits.contains(f.uid)) continue;
        final fx = f.x - p.x, fy = f.y - p.y;
        if (fx * fx + fy * fy < (26 + f.radius) * (26 + f.radius)) {
          p.dashHits.add(f.uid);
          _hit(f, 30 * p.dashPower, p.id, fx, fy, knock: 320, el: Element.fire);
        }
      }
    }
  }

  void _blink(SHero p, double dx, double dy) {
    final (nx, ny) = layout.pushOut(p.x + dx, p.y + dy, 7);
    p.x = nx;
    p.y = ny;
  }

  void _area(SHero p, double r, void Function(SFoe) each) {
    for (final f in [...foes]) {
      final dx = f.x - p.x, dy = f.y - p.y;
      if (dx * dx + dy * dy < (r + f.radius) * (r + f.radius)) each(f);
    }
  }

  // ------------------------------------------------------------------
  // Weapons (§ 4)
  // ------------------------------------------------------------------

  void _fireWeapons(SHero p, double dt) {
    for (final e in p.fused.entries.toList()) {
      _fireRider(p, e.value, p.weapons[e.key] ?? 1, dt);
    }
    for (final e in p.weapons.entries.toList()) {
      final w = e.key;
      final rank = p.rank(w);
      if (rank == 0) {
        _fireWeapon(p, w, e.value, dt);
        continue;
      }
      // Life steal (§ 13.25) and ranked affinities (§ 13.26): blows
      // struck now and shots fired now carry the weapon's rank.
      final before = shots.length, leech = p.leech.contains(w);
      _leeching = leech;
      _rankNow = rank;
      _fireWeapon(p, w, e.value, dt);
      _leeching = false;
      _rankNow = 0;
      for (var i = before; i < shots.length; i++) {
        if (shots[i].owner != p.id) continue;
        shots[i].leech = leech;
        shots[i].rank = rank;
      }
    }
  }

  /// Blows dealt right now come from a weapon with life steal, and the
  /// rank of its affinity (§ 13.26).
  bool _leeching = false;
  int _rankNow = 0;

  void _fireWeapon(SHero p, WeaponKind w, int lv, double dt) {
    if (w == WeaponKind.tome) {
      _keepOrbs(p.id, lv, p.reach, p.might, fromEcho: false);
      return;
    }
    // The riposte answers hits (_damageHero), it never fires alone.
    if (w == WeaponKind.riposte) return;
    if (w == WeaponKind.minions) {
      _minions(p, lv, dt);
      return;
    }
    if (w == WeaponKind.turret) {
      _turrets(p, lv, dt);
      return;
    }
    final cd = (p.cooldowns[w] ?? 0) - dt;
    if (cd > 0) {
      p.cooldowns[w] = cd;
      return;
    }
    final evo = lv >= SurvivorCatalog.evoLevel;
    p.cooldowns[w] = _cooldown(w, lv) *
            p.haste *
            (evo ? _axis(p.evoAxis[w]).$3 : 1) *
            _treeHaste(p, w) +
        cd.clamp(-0.05, 0).toDouble();
    if (p.placesBy(w)) {
      // The Trapper keeps it for a click (§ 13.34).
      p.charges = math.min(SurvivorCatalog.chargeCap, p.charges + 1);
      return;
    }
    _fire(w, lv, p.id, p.x, p.y, p.fx, p.fy, p.might, p.reach);
  }

  /// The partner inside a fused weapon (§ 13.40): its own shape at the
  /// base's level (never evolved), slower, with the fusion's elements.
  void _fireRider(SHero p, WeaponKind w, int lv, double dt) {
    final l = math.min(lv, SurvivorCatalog.maxWeaponLevel);
    if (w == WeaponKind.tome) {
      _keepOrbs(p.id, l, p.reach, p.might, fromEcho: false);
      return;
    }
    final cd = (p.riderCd[w] ?? 0) - dt;
    if (cd > 0) {
      p.riderCd[w] = cd;
      return;
    }
    p.riderCd[w] = _cooldown(w, l) * p.haste * SurvivorCatalog.riderSlow +
        cd.clamp(-0.05, 0).toDouble();
    _fire(w, l, p.id, p.x, p.y, p.fx, p.fy, p.might, p.reach);
  }

  /// Trapper and Engineer (§ 13.34): a ready mine or turret goes where
  /// the player clicked ([dx], [dy] from the hero; not too far).
  void place(String id, double dx, double dy) {
    final p = players[id];
    if (p == null || p.downed || status != RunStatus.running) return;
    if (p.charges <= 0 || !dx.isFinite || !dy.isFinite) return;
    final w = p.trait == HeroTrait.trapper ? WeaponKind.mine : WeaponKind.turret;
    final lv = p.weapons[w];
    if (lv == null) return;
    final d = math.sqrt(dx * dx + dy * dy);
    const reach = SurvivorCatalog.placeReach;
    if (d > reach) {
      dx *= reach / d;
      dy *= reach / d;
    }
    final (x, y) = layout.pushOut(p.x + dx, p.y + dy, 8);
    p.charges--;
    if (w == WeaponKind.mine) {
      _fire(w, lv, p.id, x, y, p.fx, p.fy, p.might, p.reach);
    } else {
      final l = math.min(lv, SurvivorCatalog.maxWeaponLevel);
      final cap = 2 +
          l ~/ 3 +
          (lv >= SurvivorCatalog.evoLevel ? 1 : 0) +
          (p.traitI ? 1 : 0);
      final mine = [for (final m in pets) if (m.owner == p.id && m.turret) m];
      if (mine.length >= cap) pets.remove(mine.first);
      pets.add(SPet(p.id, x, y, turret: true));
    }
    _mark(MarkKind.dash, x, y, 0);
  }

  static double _cooldown(WeaponKind w, int lv) {
    final l = math.min(lv, SurvivorCatalog.maxWeaponLevel);
    if (w.spec case final sp?) return sp.cooldown(l);
    return switch (w) {
      WeaponKind.blade => 1.1 - 0.1 * l,
      WeaponKind.staff => 1.05 - 0.08 * l,
      WeaponKind.axe => 1.7 - 0.1 * l,
      WeaponKind.spear => 1.35 - 0.1 * l,
      WeaponKind.daggers => 0.95 - 0.07 * l,
      WeaponKind.hammer => 2.3 - 0.15 * l,
      WeaponKind.wand => 1.5 - 0.1 * l,
      WeaponKind.shield => 0.45,
      WeaponKind.anchor => 1.8 - 0.12 * l,
      WeaponKind.crossbow => 1.6 - 0.1 * l,
      WeaponKind.prism => 1.2 - 0.08 * l,
      WeaponKind.mine => 1.4 - 0.08 * l,
      WeaponKind.rifle => 2.4 - 0.15 * l,
      WeaponKind.bomb => 2.0 - 0.1 * l,
      WeaponKind.shard => 1.6 - 0.08 * l,
      WeaponKind.riposte => 0.8 - 0.06 * l,
      WeaponKind.rod => 6.0 - 0.3 * l,
      WeaponKind.vortex => 5.0 - 0.25 * l,
      WeaponKind.tome => 0,
      WeaponKind.minions => 1.6 - 0.08 * l,
      WeaponKind.turret => 1.8 - 0.1 * l,
      WeaponKind.hourglass => 3.4 - 0.15 * l,
      WeaponKind.whip => 1.3 - 0.08 * l,
      WeaponKind.scythe => 1.9 - 0.1 * l,
      WeaponKind.pendulum => 1.7 - 0.08 * l,
      _ => 1.0,
    };
  }

  /// Damage, area and cooldown factors of an evolution by its axis
  /// (§ 13.23); no axis = the old even evolution.
  static (double, double, double) _axis(String? a) => switch (a) {
        'dmg' => (1.9, 1.15, 0.85),
        'spd' => (1.3, 1.15, 0.55),
        'area' => (1.3, 1.6, 0.85),
        // § 13.37: the forms are even in numbers; what they do differs.
        // Beat trades reach for pace.
        'beat' => (1.1, 0.95, 0.5),
        _ => (1.5, 1.25, 0.8),
      };

  /// The element a hero's weapon hits with: its affinity or its own.
  static Element _element(SHero? h, WeaponKind w) =>
      h?.fusedEl[w]?.$1 ?? h?.affinity[w] ?? w.element;

  /// The second element of a weapon's blows: its fusion's, or its
  /// evolution's (a fused weapon of one element evolves into two).
  static Element _element2(SHero? h, WeaponKind w, bool evo) {
    final f = h?.fusedEl[w];
    if (f != null && f.$2 != Element.none) return f.$2;
    return evo ? w.evoElement : Element.none;
  }

  /// Damage factor of a weapon for its hero: evolution axis, and +20%
  /// when the affinity doubled down on the weapon's own element.
  static double _weaponMight(SHero? h, WeaponKind w, int lv) =>
      (lv >= SurvivorCatalog.evoLevel ? _axis(h?.evoAxis[w]).$1 : 1) *
      (h?.affinity[w] != null && h?.affinity[w] == w.element ? 1.2 : 1) *
      (h == null ? 1 : _treeMight(h, w));

  /// The tree on a weapon's damage (§ 13.27): the first weapon's branch,
  /// and the gauntlet, +10% for each other weapon of the same element.
  static double _treeMight(SHero h, WeaponKind w) {
    var m = 1.0;
    if (w == h.mainWeapon) {
      if (h.tree(TreeNode.edge)) m *= 1.15;
      m *= 1 + 0.04 * h.nodeRank(TreeNode.sharpen);
      if (h.tree(TreeNode.signature)) m *= 1.15;
      if (h.tree(TreeNode.heavy)) m *= 1.6;
      if (h.tree(TreeNode.swift)) m *= 0.85;
      // Soloist (§ 13.31): more for every empty weapon slot.
      m *= 1 + loneBonus(h);
    }
    if (w.projectile && h.trait == HeroTrait.volley && h.traitI) m *= 1.15;
    if (w.signature &&
        h.traitII &&
        (h.trait == HeroTrait.necromancy || h.trait == HeroTrait.engineering)) {
      m *= 1.2;
    }
    // Souls (§ 13.34): each one, +2% for the minions.
    if (w == WeaponKind.minions && h.trait == HeroTrait.necromancy) {
      m *= 1 + 0.02 * h.souls;
    }
    if (h.cap(Capstone.gauntlet)) {
      final el = _element(h, w);
      if (el != Element.none) {
        final same = h.weapons.keys
            .where((o) => o != w && _element(h, o) == el)
            .length;
        m *= 1 + 0.10 * same;
      }
    }
    return m;
  }

  // ------------------------------------------------------------------
  // Signature weapons (§ 13.23)
  // ------------------------------------------------------------------

  /// The necromancer's minions: they go for the foes near their master,
  /// strike with its damage, area and haste, and never die.
  void _minions(SHero p, int lv, double dt) {
    const w = WeaponKind.minions;
    final l = math.min(lv, SurvivorCatalog.maxWeaponLevel);
    final evo = lv >= SurvivorCatalog.evoLevel;
    final base = 3 +
        l ~/ 2 +
        (p.horde > 0 ? 3 + p.hordeSouls ~/ 5 : 0) +
        (p.trait == HeroTrait.necromancy && p.traitI ? 1 : 0);
    // Legion (§ 13.30): twice as many; every other one shoots.
    final want = evo ? base * 2 : base;
    final mine = [for (final m in pets) if (m.owner == p.id && !m.turret) m];
    while (mine.length < want) {
      final a = mine.length * 2.1;
      final m = SPet(p.id, p.x + math.cos(a) * 20, p.y + math.sin(a) * 20);
      pets.add(m);
      mine.add(m);
    }
    while (mine.length > want) {
      pets.remove(mine.removeLast());
    }
    final dm = p.might * _weaponMight(p, w, lv);
    final area = p.reach * (evo ? _axis(p.evoAxis[w]).$2 : 1);
    final el = _element(p, w), el2 = evo ? w.evoElement : Element.none;
    // They keep close (§ 13.30): only foes near their hero, and back to
    // their ring when nothing is.
    final leash = SurvivorCatalog.minionLeash * p.reach;
    for (var i = 0; i < mine.length; i++) {
      final m = mine[i];
      m.cd -= dt;
      if (evo && i.isOdd) {
        _minionShooter(p, m, i, mine.length, l, dm, el, el2, leash);
        continue;
      }
      SFoe? t;
      var bd = leash * leash;
      for (final f in foes) {
        if (f.runner) continue;
        final hx = f.x - p.x, hy = f.y - p.y;
        if (hx * hx + hy * hy > leash * leash) continue;
        final d = (f.x - m.x) * (f.x - m.x) + (f.y - m.y) * (f.y - m.y);
        if (d < bd) {
          bd = d;
          t = f;
        }
      }
      final a = i * math.pi * 2 / mine.length + time * 0.8;
      final gx = t?.x ?? p.x + math.cos(a) * 34;
      final gy = t?.y ?? p.y + math.sin(a) * 26;
      final dx = gx - m.x, dy = gy - m.y;
      final d = math.sqrt(dx * dx + dy * dy);
      final reach = (t?.radius ?? 0) + 10;
      if (d > reach) {
        final far = (m.x - p.x) * (m.x - p.x) + (m.y - p.y) * (m.y - p.y) >
            leash * leash;
        final step = math.min(d - reach, (far ? 320 : 200) * dt);
        final (nx, ny) =
            layout.pushOut(m.x + dx / d * step, m.y + dy / d * step, 5);
        m.x = nx;
        m.y = ny;
      }
      if (dx.abs() > 1) m.faceLeft = dx < 0;
      if (t != null && d <= reach + 2 && m.cd <= 0) {
        m.cd = (0.6 - 0.03 * l) *
            p.haste *
            (evo ? _axis(p.evoAxis[w]).$3 : 1) *
            _treeHaste(p, w);
        final dmg = (19 + 5 * l) * dm;
        final target = t;
        _hit(target, dmg, p.id, target.x - m.x, target.y - m.y,
            knock: 60, el: el, el2: el2);
        // A small cleave around the one it bit.
        final r = 30 * area;
        for (final o in [...foes]) {
          if (identical(o, target)) continue;
          final ox = o.x - target.x, oy = o.y - target.y;
          if (ox * ox + oy * oy < r * r) {
            _hit(o, dmg * 0.6, p.id, ox, oy, knock: 40, quiet: true);
          }
        }
        if (evo) {
          // Legion's biters burst where they bite.
          _mark(MarkKind.shardPop, target.x, target.y, 36 * area);
          _burst(target.x, target.y, 36 * area, dmg * 0.5, p.id);
        }
      }
    }
  }

  /// A Legion shooter (§ 13.30): stays on its ring behind the biters
  /// and fires at the nearest foe within its hero's leash.
  void _minionShooter(SHero p, SPet m, int i, int n, int l, double dm,
      Element el, Element el2, double leash) {
    const dt = 1 / 60;
    final a = i * math.pi * 2 / n - time * 0.6;
    final gx = p.x + math.cos(a) * 48, gy = p.y + math.sin(a) * 38;
    final dx = gx - m.x, dy = gy - m.y;
    final d = math.sqrt(dx * dx + dy * dy);
    if (d > 2) {
      final step = math.min(d, 260 * dt);
      final (nx, ny) = layout.pushOut(m.x + dx / d * step, m.y + dy / d * step, 5);
      m.x = nx;
      m.y = ny;
    }
    final t = _nearestFoes(m.x, m.y, 1);
    if (t.isEmpty || m.cd > 0) return;
    final f = t.first;
    final hx = f.x - p.x, hy = f.y - p.y;
    if (hx * hx + hy * hy > (leash + 80) * (leash + 80)) return;
    m.cd = (0.9 - 0.03 * l) * p.haste;
    m.faceLeft = f.x < m.x;
    final (ux, uy) = _dir(m.x, m.y, f.x, f.y);
    shots.add(SShot(ShotKind.bolt, p.id, m.x, m.y, ux * 300, uy * 300,
        damage: (12 + 3 * l) * dm, life: 1.2, radius: 6, el: el, el2: el2));
  }

  /// The engineer's turrets: one is planted where it stands every few
  /// seconds; the oldest goes when there are too many, and any left far
  /// behind is taken apart.
  void _turrets(SHero p, int lv, double dt) {
    const w = WeaponKind.turret;
    final l = math.min(lv, SurvivorCatalog.maxWeaponLevel);
    final evo = lv >= SurvivorCatalog.evoLevel;
    final ax = _axis(p.evoAxis[w]);
    final dm = p.might * _weaponMight(p, w, lv);
    final area = p.reach * (evo ? ax.$2 : 1);
    final cdMul = (evo ? ax.$3 : 1.0) * _treeHaste(p, w);
    final el = _element(p, w), el2 = evo ? w.evoElement : Element.none;
    final mine = [for (final m in pets) if (m.owner == p.id && m.turret) m];
    for (final t in [...mine]) {
      final dx = t.x - p.x, dy = t.y - p.y;
      if (dx * dx + dy * dy > 560 * 560) {
        pets.remove(t);
        mine.remove(t);
        _mark(MarkKind.shardPop, t.x, t.y, 0);
      }
    }
    final cap = 2 +
        l ~/ 3 +
        (evo ? 1 : 0) +
        (p.trait == HeroTrait.engineering && p.traitI ? 1 : 0);
    final cd = (p.cooldowns[w] ?? 0) - dt;
    p.cooldowns[w] = cd;
    if (cd <= 0) {
      p.cooldowns[w] = (3.5 - 0.15 * l) * p.haste * cdMul;
      if (p.placesBy(w)) {
        // The Engineer keeps it for a click (§ 13.34).
        p.charges = math.min(SurvivorCatalog.chargeCap, p.charges + 1);
      } else {
        if (mine.length >= cap) pets.remove(mine.removeAt(0));
        final t = SPet(p.id, p.x, p.y, turret: true);
        pets.add(t);
        mine.add(t);
      }
    }
    for (final t in mine) {
      t.cd -= dt * (p.overclock > 0 ? 2 : 1);
      if (t.cd > 0) continue;
      final near = _nearestFoes(t.x, t.y, 1);
      if (near.isEmpty) continue;
      final f = near.first;
      final range = 270 * area;
      final dx = f.x - t.x, dy = f.y - t.y;
      if (dx * dx + dy * dy > range * range) continue;
      // Closer to its engineer, it fires faster.
      final pd = (t.x - p.x) * (t.x - p.x) + (t.y - p.y) * (t.y - p.y);
      t.cd = (0.6 - 0.03 * l) * p.haste * cdMul * (pd < 140 * 140 ? 0.75 : 1);
      t.faceLeft = dx < 0;
      final (ux, uy) = _dir(t.x, t.y, f.x, f.y);
      shots.add(SShot(ShotKind.quarrel, p.id, t.x, t.y - 6, ux * 380, uy * 380,
          damage: (16 + 5 * l) * dm,
          life: 1.2,
          pierce: 1 + (evo ? 2 : 0),
          radius: 6,
          el: el,
          el2: el2));
    }
  }

  SHero? _heroOf(String owner) => players[owner.split('~').first];

  void _fire(WeaponKind w, int lv, String owner, double x, double y, double fx,
      double fy, double might, double reach,
      {bool echo = false, double echoMul = 1}) {
    final hero = _heroOf(owner);
    final l = math.min(lv, SurvivorCatalog.maxWeaponLevel);
    // Marksman (§ 13.33): its own weapon fires where the mouse points.
    _aimed = !echo && hero != null && hero.aims(w);
    if (_aimed) {
      fx = hero!.aimX;
      fy = hero.aimY;
    }
    final evo = lv >= SurvivorCatalog.evoLevel;
    final dm = might * (echo ? echoMul : 1) * _weaponMight(hero, w, lv);
    final area = reach * (evo ? _axis(hero?.evoAxis[w]).$2 : 1);
    final extra = (evo ? 1 : 0) +
        (w.projectile
            ? (hero?.trait == HeroTrait.volley
                    ? (hero!.traitII ? 2 : 1)
                    : 0) +
                (hero?.amountBonus ?? 0)
            : 0);
    var el = _element(hero, w);
    final el2 = _element2(hero, w, evo);
    final form = evo ? EvoForm.byName(hero?.evoAxis[w]) : null;
    if (echo) echoVolleys++;
    if (w.spec case final sp?) {
      _fireSpec(w, sp, l, evo, owner, x, y, fx, fy, dm, area, extra, el, el2,
          echo);
      return;
    }
    SShot shot(ShotKind k, double sx, double sy, double vx, double vy,
            {required double damage,
            required double life,
            int pierce = 0,
            double radius = 8,
            double gravity = 0}) =>
        _shape(SShot(k, owner, sx, sy, vx, vy,
            damage: damage,
            life: life,
            pierce: pierce,
            radius: radius,
            gravity: gravity,
            el: el,
            el2: el2)
          ..fromEcho = echo
          ..form = form
          ..wpn = form == null ? -1 : w.index);
    switch (w) {
      case WeaponKind.blade:
        final range = (64 + 10 * l) * area;
        final dmg = (14 + 6 * l) * dm;
        _slash(owner, x, y, fx, fy, range, dmg, el, el2);
        if (l >= 4 || evo) _slash(owner, x, y, -fx, -fy, range, dmg, el, el2);
        if (evo) {
          _slash(owner, x, y, -fy, fx, range, dmg, el, el2);
          _slash(owner, x, y, fy, -fx, range, dmg, el, el2);
        }
        _cutForm(hero, w, form, owner, x, y, fx, fy, range, dmg, el, el2, echo);
      case WeaponKind.staff:
        final n = 1 + (l + 1) ~/ 2 + extra;
        final targets = _nearestFoes(x, y, n);
        for (var i = 0; i < n; i++) {
          final t = targets.isEmpty ? null : targets[i % targets.length];
          final (dx, dy) = t == null ? (fx, fy) : _dir(x, y, t.x, t.y);
          shots.add(shot(ShotKind.bolt, x, y, dx * 320, dy * 320,
              damage: (10 + 5 * l) * dm, life: 1.4, radius: 7 * area));
        }
      case WeaponKind.axe:
        final n = 1 + (l >= 3 ? 1 : 0) + (l >= 5 ? 1 : 0) + extra;
        for (var i = 0; i < n; i++) {
          final vx = (_rng.nextDouble() * 2 - 1) * 130 + fx * 40;
          shots.add(shot(ShotKind.axe, x, y, vx, -430,
              damage: (20 + 8 * l) * dm,
              life: 1.7,
              pierce: 99,
              radius: 11 * area,
              gravity: 900));
        }
      case WeaponKind.spear:
        // Echo weapon: the thrust repeats where it began (§ 4.1).
        void thrust() {
          final n = 1 + (l >= 4 ? 1 : 0) + extra;
          for (var i = 0; i < n; i++) {
            final side = (i - (n - 1) / 2) * 14;
            shots.add(shot(ShotKind.spear, x - fy * side, y + fx * side,
                fx * 520, fy * 520,
                damage: (16 + 6 * l) * dm,
                life: 0.9 * area,
                pierce: 2 + l,
                radius: 9));
          }
        }
        thrust();
        _later(0.6, thrust);
        if (evo) _later(1.2, thrust);
      case WeaponKind.daggers:
        final n = 1 + (l + 1) ~/ 2 + extra;
        final t = _aimed ? const <SFoe>[] : _nearestFoes(x, y, 1);
        final (bx, by) = t.isEmpty ? (fx, fy) : _dir(x, y, t[0].x, t[0].y);
        final base = math.atan2(by, bx);
        for (var i = 0; i < n; i++) {
          final a = base + (i - (n - 1) / 2) * 0.16;
          shots.add(shot(ShotKind.dagger, x, y, math.cos(a) * 480,
              math.sin(a) * 480,
              damage: (9 + 4 * l) * dm,
              life: 1.1 * area,
              pierce: l >= 3 ? 1 : 0,
              radius: 6));
        }
      case WeaponKind.hammer:
        final r = (52 + 10 * l) * area;
        _mark(MarkKind.slam, x, y, r);
        for (final f in [...foes]) {
          final dx = f.x - x, dy = f.y - y;
          if (dx * dx + dy * dy < (r + f.radius) * (r + f.radius)) {
            _hit(f, (24 + 10 * l) * dm, owner, dx, dy, knock: 260, el: el, el2: el2);
          }
        }
        _ringForm(w, form, owner, x, y, r, (24 + 10 * l) * dm, el, el2);
      case WeaponKind.wand:
        final first = _nearestFoes(x, y, 1);
        if (first.isEmpty) break;
        final chain = 2 + l + (evo ? 2 : 0);
        final id = (_zap++ % 997) + 1.0;
        _mark(MarkKind.zap, x, y, id);
        var cur = first[0];
        final done = <int>{};
        for (var i = 0; i <= chain; i++) {
          done.add(cur.uid);
          _mark(MarkKind.zap, cur.x, cur.y, id);
          _hit(cur, (14 + 6 * l) * dm, owner, cur.x - x, cur.y - y,
              knock: 40, el: el, el2: el2);
          SFoe? next;
          var bd = 130.0 * 130;
          for (final f in foes) {
            if (done.contains(f.uid) || f.hp <= 0) continue;
            final d2 = (f.x - cur.x) * (f.x - cur.x) + (f.y - cur.y) * (f.y - cur.y);
            if (d2 < bd) {
              bd = d2;
              next = f;
            }
          }
          if (next == null) break;
          cur = next;
        }
      case WeaponKind.shield:
        final r = (40 + 6 * l) * area;
        for (final f in [...foes]) {
          final dx = f.x - x, dy = f.y - y;
          if (dx * dx + dy * dy < (r + f.radius) * (r + f.radius)) {
            _hit(f, (5 + 3 * l) * dm, owner, dx, dy, knock: 80, el: el, el2: el2, quiet: true);
          }
        }
        _ringForm(w, form, owner, x, y, r, (5 + 3 * l) * dm, el, el2);
      case WeaponKind.anchor:
        final n = 1 + (l >= 3 ? 1 : 0) + (l >= 5 ? 1 : 0) + extra;
        final t = _nearestFoes(x, y, 1);
        final (bx, by) = t.isEmpty ? (fx, fy) : _dir(x, y, t[0].x, t[0].y);
        final base = math.atan2(by, bx);
        for (var i = 0; i < n; i++) {
          final a = base + (i - (n - 1) / 2) * 0.5;
          shots.add(shot(ShotKind.anchor, x, y, math.cos(a) * 360,
              math.sin(a) * 360,
              damage: (18 + 7 * l) * dm, life: 2.2, pierce: 999, radius: 12 * area));
        }
      case WeaponKind.crossbow:
        final dirs = (l >= 4 ? 8 : 4) + (evo ? 4 : 0) + extra * 2;
        for (var i = 0; i < dirs; i++) {
          final a = i * math.pi * 2 / dirs + time;
          shots.add(shot(ShotKind.quarrel, x, y, math.cos(a) * 380,
              math.sin(a) * 380,
              damage: (12 + 5 * l) * dm,
              life: 1.2 * area,
              pierce: 1 + l ~/ 2,
              radius: 7));
        }
      case WeaponKind.prism:
        // Cycles fire → frost → shock each shot: a combo engine (§ 4.1).
        if (hero != null) {
          el = const [Element.fire, Element.frost, Element.shock][hero.prismCycle++ % 3];
        }
        final beams = 1 + (l >= 4 ? 1 : 0) + (evo ? 1 : 0);
        final t = _nearestFoes(x, y, beams);
        for (var b = 0; b < beams; b++) {
          final (bx, by) = t.isEmpty
              ? (fx, fy)
              : _dir(x, y, t[b % t.length].x, t[b % t.length].y);
          final len = 260 * area;
          _mark(MarkKind.beamFire + el.index - 1, x, y, math.atan2(by, bx));
          for (final f in [...foes]) {
            final dx = f.x - x, dy = f.y - y;
            final along = dx * bx + dy * by;
            if (along < 0 || along > len) continue;
            final across = (dx * by - dy * bx).abs();
            if (across < 10 * area + f.radius) {
              _hit(f, (12 + 6 * l) * dm, owner, bx, by, knock: 60, el: el, el2: el2);
            }
          }
        }
      case WeaponKind.mine:
        final cap = (3 + l) *
            (hero?.trait == HeroTrait.trapper ? (hero!.traitII ? 3 : 2) : 1);
        final mine = shots.where((s) => s.kind == ShotKind.mine && s.owner == owner).toList();
        if (mine.length >= cap) mine.first.life = 0;
        shots.add(shot(ShotKind.mine, x, y, 0, 0,
            damage: (30 + 10 * l) * dm, life: 10, pierce: 0, radius: 16)
          ..blast = (50 + 6 * l) *
              area *
              (hero?.trait == HeroTrait.trapper ? (hero!.traitI ? 1.5 : 1.3) : 1));
      case WeaponKind.rifle:
        // A rail of lightning through everything in a long line.
        final t = _aimed ? const <SFoe>[] : _nearestFoes(x, y, 1);
        final (bx, by) = t.isEmpty ? (fx, fy) : _dir(x, y, t[0].x, t[0].y);
        void rail(double ux, double uy) {
          final len = 520 * area;
          _mark(MarkKind.rail, x, y, math.atan2(uy, ux));
          for (final f in [...foes]) {
            final dx = f.x - x, dy = f.y - y;
            final along = dx * ux + dy * uy;
            if (along < 0 || along > len) continue;
            if ((dx * uy - dy * ux).abs() < 7 + f.radius) {
              _hit(f, (40 + 15 * l) * dm, owner, ux, uy,
                  knock: 200, el: el, el2: el2);
            }
          }
        }
        rail(bx, by);
        if (evo) rail(-bx, -by);
      case WeaponKind.bomb:
        // Artillery: bombs arc onto the crowd and blow up.
        final n = 1 + (l >= 4 ? 1 : 0) + extra;
        final t = _nearestFoes(x, y, n * 3);
        for (var i = 0; i < n; i++) {
          final target = t.isEmpty ? null : t[_rng.nextInt(t.length)];
          final tx = target?.x ?? x + fx * 160 + (_rng.nextDouble() - 0.5) * 80;
          final ty = target?.y ?? y + fy * 160 + (_rng.nextDouble() - 0.5) * 80;
          const flight = 0.8;
          shots.add(shot(ShotKind.bomb, x, y, (tx - x) / flight,
              (ty - y) / flight - 240,
              damage: (28 + 11 * l) * dm,
              life: flight,
              gravity: 600,
              radius: 6)
            ..blast = (44 + 5 * l) * area);
        }
      case WeaponKind.shard:
        // Time shards: each hit detonates again a moment later.
        final n = 1 + (l >= 3 ? 1 : 0) + (l >= 6 ? 1 : 0) + extra;
        final t = _nearestFoes(x, y, n);
        for (var i = 0; i < n; i++) {
          final f = t.isEmpty ? null : t[i % t.length];
          final (dx, dy) = f == null
              ? (math.cos(i * 2.1 + time), math.sin(i * 2.1 + time))
              : _dir(x, y, f.x, f.y);
          shots.add(shot(ShotKind.shard, x, y, dx * 400, dy * 400,
              damage: (12 + 5 * l) * dm, life: 1.2, radius: 7));
        }
      case WeaponKind.rod:
        // A lightning rod planted at your feet zaps whoever comes near.
        shots.add(shot(ShotKind.rod, x, y, 0, 0,
            damage: (10 + 4 * l) * dm, life: 4 + 0.3 * l, radius: 0)
          ..blast = 120 * area
          ..pierce = 2 + l ~/ 3 + (evo ? 2 : 0));
      case WeaponKind.vortex:
        // A frozen whirl that drags the crowd into one point.
        final t = _nearestFoes(x, y, 1);
        final vx = t.isEmpty ? x + fx * 120 : t[0].x;
        final vy = t.isEmpty ? y + fy * 120 : t[0].y;
        shots.add(shot(ShotKind.vortex, vx, vy, 0, 0,
            damage: (6 + 3 * l) * dm, life: 2.5 + (evo ? 1 : 0), radius: 0)
          ..blast = 110 * area);
      case WeaponKind.minions:
        // An echo of the necromancer: a burst of spirits where it stood.
        final r = 55 * area;
        _mark(MarkKind.nova, x, y, r);
        for (final f in [...foes]) {
          final dx = f.x - x, dy = f.y - y;
          if (dx * dx + dy * dy < r * r) {
            _hit(f, (8 + 3 * l) * dm, owner, dx, dy, el: el, el2: el2, quiet: true);
          }
        }
      case WeaponKind.turret:
        // An echo of the engineer: one bolt at the nearest foe.
        final t = _nearestFoes(x, y, 1);
        if (t.isNotEmpty) {
          final (ux, uy) = _dir(x, y, t[0].x, t[0].y);
          shots.add(shot(ShotKind.quarrel, x, y, ux * 380, uy * 380,
              damage: (9 + 3.5 * l) * dm, life: 1.2, radius: 6));
        }
      case WeaponKind.hourglass:
        // Sand around the hero: slows, and the foes in it take more.
        final r = (95 + 12 * l) * area;
        _mark(MarkKind.nova, x, y, r);
        for (final f in [...foes]) {
          final dx = f.x - x, dy = f.y - y;
          if (dx * dx + dy * dy < (r + f.radius) * (r + f.radius)) {
            _hit(f, (5 + 2.5 * l) * dm, owner, dx, dy,
                knock: 0, el: el, el2: el2, quiet: true);
            f.sand = 3;
            if (evo) f.frozen = math.max(f.frozen, 0.6);
          }
        }
        _ringForm(w, form, owner, x, y, r, (5 + 2.5 * l) * dm, el, el2);
      case WeaponKind.whip:
        // A long lash to both sides that drags the foes in.
        final range = (105 + 14 * l) * area;
        final dmg = (13 + 6 * l) * dm;
        final sides = evo ? const [0.0, math.pi, math.pi / 2, -math.pi / 2] : const [0.0, math.pi];
        for (final a in sides) {
          _mark(MarkKind.slash, x, y, a);
          final ux = math.cos(a), uy = math.sin(a);
          for (final f in [...foes]) {
            final dx = f.x - x, dy = f.y - y;
            final along = dx * ux + dy * uy;
            final across = (dx * uy - dy * ux).abs();
            if (along < 0 || along > range + f.radius || across > 26 + f.radius) continue;
            _hit(f, dmg, owner, -dx, -dy, knock: 150, el: el, el2: el2);
          }
        }
        _cutForm(hero, w, form, owner, x, y, fx, fy, range, dmg, el, el2, echo);
      case WeaponKind.scythe:
        // A sweep all around; the run's kills sharpen it, and foes
        // already burning, frozen or shocked take more.
        final r = (62 + 8 * l) * area;
        final charge = 1 + math.min(0.5, (hero?.kills ?? 0) / 2000);
        for (var i = 0; i < 4; i++) {
          _mark(MarkKind.slash, x, y, i * math.pi / 2 + time);
        }
        for (final f in [...foes]) {
          final dx = f.x - x, dy = f.y - y;
          if (dx * dx + dy * dy < (r + f.radius) * (r + f.radius)) {
            _hit(f, (14 + 6 * l) * dm * charge * (f.marked ? 1.3 : 1), owner,
                dx, dy, knock: 120, el: el, el2: el2);
          }
        }
        _ringForm(w, form, owner, x, y, r, (14 + 6 * l) * dm * charge, el, el2);
      case WeaponKind.pendulum:
        // Swings out and back; it sets off the statuses it meets.
        final n = 1 + (l >= 4 ? 1 : 0) + extra;
        for (var i = 0; i < n; i++) {
          final a = math.atan2(fy, fx) + i * math.pi * 2 / n;
          shots.add(shot(ShotKind.pendulum, x, y, math.cos(a), math.sin(a),
              damage: (16 + 7 * l) * dm, life: 1.1, pierce: 99, radius: 11 * area)
            ..blast = (115 + 10 * l) * area
            ..tick = 1.1);
        }
      default:
        // The riposte answers blows, the tome keeps orbs: nothing here.
        break;
    }
  }

  /// The volley being fired is aimed by hand (§ 13.33).
  bool _aimed = false;

  /// Fires a table-built weapon (§ 13.30).
  void _fireSpec(WeaponKind w, WeaponSpec sp, int l, bool evo, String owner,
      double x, double y, double fx, double fy, double dm, double area,
      int extra, Element el, Element el2, bool echo) {
    final hero = _heroOf(owner);
    final form = evo ? EvoForm.byName(hero?.evoAxis[w]) : null;
    SShot make(ShotKind k, double sx, double sy, double vx, double vy,
            {required double life,
            int pierce = 0,
            double radius = 8,
            double gravity = 0}) =>
        _shape(SShot(k, owner, sx, sy, vx, vy,
            damage: sp.damage(l) * dm,
            life: life,
            pierce: pierce,
            radius: radius,
            gravity: gravity,
            el: el,
            el2: el2)
          ..fromEcho = echo
          ..wpn = w.index
          ..form = form);
    final n = sp.count(l) + extra;
    switch (sp.style) {
      case WeaponStyle.missile:
        final t = _aimed ? const <SFoe>[] : _nearestFoes(x, y, n);
        final base = math.atan2(fy, fx);
        for (var i = 0; i < n; i++) {
          final (dx, dy) = t.isEmpty
              ? (math.cos(base + 0.25 * (i - (n - 1) / 2)),
                  math.sin(base + 0.25 * (i - (n - 1) / 2)))
              : _dir(x, y, t[i % t.length].x, t[i % t.length].y);
          shots.add(make(ShotKind.missile, x, y, dx * sp.speed, dy * sp.speed,
              life: sp.life,
              pierce: sp.pierce + (evo ? 2 : 0),
              radius: sp.size * area));
        }
      case WeaponStyle.lob:
        final t = _nearestFoes(x, y, 4);
        const g = 900.0;
        final tt = sp.life;
        for (var i = 0; i < n; i++) {
          final (tx, ty) = t.isEmpty
              ? (x + fx * 150 + (i - (n - 1) / 2) * 40, y + fy * 150)
              : (t[(i + _rng.nextInt(t.length)) % t.length].x,
                  t[(i + _rng.nextInt(t.length)) % t.length].y);
          shots.add(make(ShotKind.lob, x, y, (tx - x) / tt,
              (ty - y) / tt - 0.5 * g * tt,
              life: tt, gravity: g)
            ..blast = sp.size * area);
        }
      case WeaponStyle.zone:
        final t = _nearestFoes(x, y, n);
        for (var i = 0; i < n; i++) {
          final (zx, zy) = t.isEmpty
              ? (x + fx * 120 + i * 50, y + fy * 120)
              : (t[i % t.length].x, t[i % t.length].y);
          shots.add(make(ShotKind.zone, zx, zy, 0, 0,
              life: sp.life + (evo ? 1 : 0), radius: 0)
            ..blast = sp.size * area);
        }
      case WeaponStyle.pulse:
        final r = sp.size * area * (1 + 0.06 * l);
        void ring() {
          _mark(MarkKind.nova, x, y, r);
          for (final f in [...foes]) {
            final dx = f.x - x, dy = f.y - y;
            if (dx * dx + dy * dy < (r + f.radius) * (r + f.radius)) {
              _specHit(f, sp.damage(l) * dm, owner, dx, dy, w, el, el2,
                  knock: 160);
            }
          }
        }
        ring();
        if (evo) _later(0.35, ring);
        _ringForm(w, form, owner, x, y, r, sp.damage(l) * dm, el, el2);
      case WeaponStyle.slash:
        final range = sp.size * area * (1 + 0.05 * l);
        final a0 = math.atan2(fy, fx);
        final dirs = [
          a0,
          if (n >= 2 || l >= 4) a0 + math.pi,
          if (evo) ...[a0 + math.pi / 2, a0 - math.pi / 2],
        ];
        for (final a in dirs) {
          _mark(MarkKind.slash, x, y, a);
          for (final f in [...foes]) {
            final dx = f.x - x, dy = f.y - y;
            final d = math.sqrt(dx * dx + dy * dy);
            if (d > range + f.radius) continue;
            if (d < 18 || _angleDiff(math.atan2(dy, dx), a).abs() < 0.9) {
              _specHit(f, sp.damage(l) * dm, owner, dx, dy, w, el, el2);
            }
          }
        }
        _cutForm(hero, w, form, owner, x, y, fx, fy, range, sp.damage(l) * dm,
            el, el2, echo);
    }
  }

  // ------------------------------------------------------------------
  // Evolution forms (§ 13.37)
  // ------------------------------------------------------------------

  /// Lance: the shot goes through everything, faster and a little longer.
  SShot _shape(SShot s) {
    if (s.form == EvoForm.lance) {
      s.pierce = math.max(s.pierce, 999);
      s.vx *= 1.35;
      s.vy *= 1.35;
      s.life *= 1.15;
    }
    return s;
  }

  /// A blow of a form: with the weapon's synergy when it has a table.
  void _formHit(SFoe f, double dmg, String owner, double dx, double dy,
      WeaponKind? w, Element el, Element el2,
      {double knock = 140, bool leech = false, int rank = 0}) {
    if (w?.spec != null) {
      _specHit(f, dmg, owner, dx, dy, w!, el, el2,
          knock: knock, leech: leech, rank: rank);
    } else {
      _hit(f, dmg, owner, dx, dy,
          knock: knock, el: el, el2: el2, leech: leech, rank: rank);
    }
  }

  /// Push and Implode, after a ring of radius [r] around (x, y).
  void _ringForm(WeaponKind w, EvoForm? form, String owner, double x,
      double y, double r, double dmg, Element el, Element el2) {
    switch (form) {
      case EvoForm.push:
        // Everyone in the ring is thrown out to its edge and past it.
        final reach = r * 1.15;
        _mark(MarkKind.nova, x, y, reach);
        for (final f in foes) {
          if (f.def.boss || f.hp <= 0) continue;
          final dx = f.x - x, dy = f.y - y;
          final d = math.sqrt(dx * dx + dy * dy);
          if (d > reach + f.radius || d < 1) continue;
          final out = math.min(80.0, reach + 24 - d);
          f.x += dx / d * out;
          f.y += dy / d * out;
        }
      case EvoForm.implode:
        // A moment later a second ring drags them back in and hits again.
        _later(0.4, () {
          final reach = r * 1.3;
          _mark(MarkKind.implode, x, y, reach);
          for (final f in [...foes]) {
            if (f.hp <= 0) continue;
            final dx = f.x - x, dy = f.y - y;
            if (dx * dx + dy * dy > (reach + f.radius) * (reach + f.radius)) {
              continue;
            }
            if (!f.def.boss) {
              f.x -= dx * 0.6;
              f.y -= dy * 0.6;
            }
            _formHit(f, dmg * 0.6, owner, -dx, -dy, w, el, el2, knock: 0);
          }
        });
      default:
        break;
    }
  }

  /// A cut of a form, at angle [a] (§ 13.37).
  void _formCut(String owner, double x, double y, double a, double range,
      double dmg, WeaponKind w, Element el, Element el2,
      {double knock = 140, double width = 0.9, bool mark = true}) {
    if (mark) _mark(MarkKind.slash, x, y, a);
    for (final f in [...foes]) {
      if (f.hp <= 0) continue;
      final dx = f.x - x, dy = f.y - y;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d > range + f.radius) continue;
      if (d < 18 || _angleDiff(math.atan2(dy, dx), a).abs() < width) {
        _formHit(f, dmg, owner, dx, dy, w, el, el2, knock: knock);
      }
    }
  }

  /// Spin, Wave and Combo, after a cut toward (fx, fy).
  void _cutForm(SHero? hero, WeaponKind w, EvoForm? form, String owner,
      double x, double y, double fx, double fy, double range, double dmg,
      Element el, Element el2, bool echo) {
    final a0 = math.atan2(fy, fx);
    switch (form) {
      case EvoForm.spin:
        // The diagonals too: a full circle.
        for (var i = 0; i < 4; i++) {
          _formCut(owner, x, y, a0 + math.pi / 4 + i * math.pi / 2, range,
              dmg, w, el, el2,
              mark: false);
        }
        _mark(MarkKind.spin, x, y, el.index * 1000 + range);
      case EvoForm.wave:
        // The cut leaves the blade and flies on through the crowd.
        shots.add(SShot(ShotKind.wave, owner, x + fx * 20, y + fy * 20,
            fx * 430, fy * 430,
            damage: dmg * 0.8,
            life: 0.75,
            pierce: 999,
            radius: 28,
            el: el,
            el2: el2)
          ..wpn = w.index
          ..fromEcho = echo
          ..spin = a0);
      case EvoForm.combo:
        if (echo || hero == null) break;
        final n = (hero.swings[w] ?? 0) + 1;
        hero.swings[w] = n;
        if (n % 3 != 0) break;
        // Every third swing: a huge cut all around.
        final big = range * 1.7;
        _mark(MarkKind.bigCut, x, y, el.index * 1000 + big);
        for (var i = 0; i < 4; i++) {
          _formCut(owner, x, y, a0 + i * math.pi / 2, big, dmg * 2.5, w, el,
              el2,
              knock: 320, width: 0.8, mark: false);
        }
      default:
        break;
    }
  }

  /// Cluster, Crater and Quake, where a burst of radius [r] went off.
  void _blastForm(SShot s, double r) {
    final w = s.wpn >= 0 ? WeaponKind.values[s.wpn] : null;
    switch (s.form) {
      case EvoForm.cluster:
        // Four small bombs scatter and burst a moment later.
        for (var i = 0; i < 4; i++) {
          final a = i * math.pi / 2 + _rng.nextDouble() * 0.8;
          final d = r * (0.8 + _rng.nextDouble() * 0.5);
          const t = 0.4, g = 900.0;
          shots.add(SShot(ShotKind.lob, s.owner, s.x, s.y,
              math.cos(a) * d / t, math.sin(a) * d / t - 0.5 * g * t,
              damage: s.damage * 0.45,
              life: t,
              gravity: g,
              el: s.el,
              el2: s.el2)
            ..wpn = s.wpn
            ..blast = r * 0.55
            ..fromEcho = s.fromEcho
            ..leech = s.leech
            ..rank = s.rank);
        }
      case EvoForm.crater:
        // The ground keeps burning (or freezing) where it fell; four
        // pools at most per hero, the oldest goes.
        final pools = shots
            .where((o) => o.form == EvoForm.crater && o.kind == ShotKind.zone &&
                o.owner == s.owner && o.life > 0)
            .toList();
        if (pools.length >= 4) pools.first.life = 0;
        shots.add(SShot(ShotKind.zone, s.owner, s.x, s.y, 0, 0,
            damage: s.damage * 0.3, life: 2.0, radius: 0, el: s.el, el2: s.el2)
          ..wpn = s.wpn
          ..form = EvoForm.crater
          ..blast = r * 0.65
          ..fromEcho = s.fromEcho);
      case EvoForm.quake:
        // A second, wider shake throws everyone out.
        final x = s.x, y = s.y, owner = s.owner, dmg = s.damage * 0.5;
        final el = s.el, el2 = s.el2;
        _later(0.3, () {
          final big = r * 1.6;
          _mark(MarkKind.slam, x, y, big);
          for (final f in [...foes]) {
            if (f.hp <= 0) continue;
            final dx = f.x - x, dy = f.y - y;
            if (dx * dx + dy * dy < (big + f.radius) * (big + f.radius)) {
              _formHit(f, dmg, owner, dx, dy, w, el, el2, knock: 420);
            }
          }
        });
      default:
        break;
    }
  }

  /// Follow and Whirl, every step of a patch; Detonate when it ends.
  void _zoneForm(SShot s, double dt) {
    switch (s.form) {
      case EvoForm.follow:
        // It keeps its place around the hero, as an escort: the first
        // step notes where it stands (kept in vx, vy; patches don't fly).
        if (_ownerPos(s.owner) case final pos?) {
          if (!s.turned) {
            s.turned = true;
            var ox = s.x - pos.$1, oy = s.y - pos.$2;
            final d = math.sqrt(ox * ox + oy * oy);
            if (d > 110) {
              ox *= 110 / d;
              oy *= 110 / d;
            }
            s.vx = ox;
            s.vy = oy;
          }
          final k = math.min(1.0, dt * 3);
          s.x += (pos.$1 + s.vx - s.x) * k;
          s.y += (pos.$2 + s.vy - s.y) * k;
        }
      case EvoForm.whirl:
        for (final f in foes) {
          if (f.def.boss || f.hp <= 0) continue;
          final dx = s.x - f.x, dy = s.y - f.y;
          final d2 = dx * dx + dy * dy;
          final reach = s.blast * 1.3;
          if (d2 > reach * reach || d2 < 64) continue;
          final d = math.sqrt(d2);
          f.x += dx / d * 140 * dt;
          f.y += dy / d * 140 * dt;
        }
      case EvoForm.detonate:
        if (s.life > 0) break;
        final r = s.blast * 1.3;
        _mark(MarkKind.mineBlast, s.x, s.y, r);
        _specArea(s, r, knock: 260, mul: 3.5);
      default:
        break;
    }
  }

  /// Split and Bounce, when a shot hits [f]. True if the shot goes on.
  bool _hitForm(SShot s, SFoe f) {
    switch (s.form) {
      case EvoForm.split:
        // Breaks in three behind the foe, once.
        s.form = null;
        final a = math.atan2(s.vy, s.vx);
        final sp = math.max(260.0, math.sqrt(s.vx * s.vx + s.vy * s.vy));
        for (final da in const [-0.7, 0.0, 0.7]) {
          // Weapons that swing back become plain shots.
          final k = const {ShotKind.pendulum, ShotKind.anchor, ShotKind.axe}
                  .contains(s.kind)
              ? ShotKind.missile
              : s.kind;
          shots.add(SShot(k, s.owner, f.x, f.y, math.cos(a + da) * sp,
              math.sin(a + da) * sp,
              damage: s.damage * 0.45,
              life: 0.5,
              radius: s.radius * 0.75,
              el: s.el,
              el2: s.el2)
            ..wpn = s.wpn
            ..fromEcho = s.fromEcho
            ..leech = s.leech
            ..rank = s.rank
            ..hit.add(f.uid));
        }
        return false;
      case EvoForm.bounce:
        if (s.bounces >= 3) return false;
        SFoe? next;
        var best = 230.0 * 230;
        for (final o in foes) {
          if (o.hp <= 0 || s.hit.contains(o.uid)) continue;
          final d2 = (o.x - f.x) * (o.x - f.x) + (o.y - f.y) * (o.y - f.y);
          if (d2 < best) {
            best = d2;
            next = o;
          }
        }
        if (next == null) return false;
        s.bounces++;
        final (ux, uy) = _dir(f.x, f.y, next.x, next.y);
        final sp = math.max(300.0, math.sqrt(s.vx * s.vx + s.vy * s.vy));
        s.x = f.x;
        s.y = f.y;
        s.vx = ux * sp;
        s.vy = uy * sp;
        s.life = math.max(s.life, 0.6);
        _mark(MarkKind.hop, f.x, f.y, s.el2.index.toDouble());
        return true;
      default:
        return false;
    }
  }

  /// A blow of a table-built weapon, with its synergy (§ 13.30).
  void _specHit(SFoe f, double damage, String owner, double dx, double dy,
      WeaponKind w, Element el, Element el2,
      {double knock = 140, bool leech = false, int rank = 0}) {
    final sp = w.spec!;
    var d = damage;
    switch (sp.synergy) {
      case WeaponSynergy.vs:
        if (f.has(sp.synEl)) d *= 1.35;
      case WeaponSynergy.execute:
        if (f.hp < f.maxHp * 0.3) d *= 1.5;
      case WeaponSynergy.marked:
        if (f.marked) d *= 1.25;
      default:
        break;
    }
    _hit(f, d, owner, dx, dy,
        knock: knock, el: el, el2: el2, leech: leech, rank: rank);
    switch (sp.synergy) {
      case WeaponSynergy.spread:
        if (el == Element.none) break;
        for (final o in foes) {
          if (o == f || o.hp <= 0) continue;
          final ox = o.x - f.x, oy = o.y - f.y;
          if (ox * ox + oy * oy < 60 * 60) {
            o.status[el] = math.max(
                o.status[el] ?? 0, SurvivorCatalog.statusSeconds * 0.6);
          }
        }
      case WeaponSynergy.sand:
        f.sand = 3;
      case WeaponSynergy.heal:
        if (_heroOf(owner) case final h? when !h.downed) {
          h.hp = math.min(h.maxHp, h.hp + 0.4);
        }
      default:
        break;
    }
  }

  /// Everyone inside [r] of a table-built shot gets its blow.
  /// Forms (§ 13.37) use it for hand-made weapons too: without a table
  /// it is a plain blow; [mul] scales the damage.
  void _specArea(SShot s, double r, {double knock = 200, double mul = 1}) {
    final w = s.wpn >= 0 ? WeaponKind.values[s.wpn] : null;
    for (final f in [...foes]) {
      final dx = f.x - s.x, dy = f.y - s.y;
      if (dx * dx + dy * dy < (r + f.radius) * (r + f.radius)) {
        _formHit(f, s.damage * mul, s.owner, dx, dy, w, s.el, s.el2,
            knock: knock, leech: s.leech, rank: s.rank);
      }
    }
  }

  void _later(double seconds, void Function() f) =>
      _delayed.add((time + seconds, f));

  void _runDelayed() {
    if (_delayed.isEmpty) return;
    final due = _delayed.where((d) => d.$1 <= time).toList();
    _delayed.removeWhere((d) => d.$1 <= time);
    for (final d in due) {
      d.$2();
    }
  }

  void _slash(String owner, double x, double y, double fx, double fy,
      double range, double damage, Element el, Element el2) {
    final ang = math.atan2(fy, fx);
    _mark(MarkKind.slash, x, y, ang);
    for (final f in [...foes]) {
      final dx = f.x - x, dy = f.y - y;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d > range + f.radius) continue;
      final da = _angleDiff(math.atan2(dy, dx), ang).abs();
      if (d < 18 || da < 1.05) _hit(f, damage, owner, dx, dy, el: el, el2: el2);
    }
  }

  static double _angleDiff(double a, double b) {
    var d = a - b;
    while (d > math.pi) {
      d -= math.pi * 2;
    }
    while (d < -math.pi) {
      d += math.pi * 2;
    }
    return d;
  }

  /// Tome orbs follow their owner (hero or echo) and are rebuilt when the
  /// count changes.
  void _keepOrbs(String owner, int lv, double reach, double might,
      {required bool fromEcho, double echoMul = 1}) {
    final l = math.min(lv, SurvivorCatalog.maxWeaponLevel);
    final evo = lv >= SurvivorCatalog.evoLevel;
    final n = 1 + l ~/ 2 + (evo ? 2 : 0);
    final mine =
        shots.where((s) => s.kind == ShotKind.orb && s.owner == owner).length;
    if (mine == n) return;
    shots.removeWhere((s) => s.kind == ShotKind.orb && s.owner == owner);
    for (var i = 0; i < n; i++) {
      shots.add(SShot(ShotKind.orb, owner, 0, 0, 0, 0,
          damage: (8 + 4 * l) * might * (fromEcho ? echoMul : 1) * (evo ? 1.5 : 1),
          life: double.infinity,
          pierce: 999,
          radius: 10,
          el: WeaponKind.tome.element,
          el2: evo ? WeaponKind.tome.evoElement : Element.none)
        ..slot = i
        ..slots = n
        ..orbitR = (68 + 6 * l) * reach * (evo && i.isOdd ? 1.6 : 1)
        ..fromEcho = fromEcho);
    }
  }

  (double, double)? _ownerPos(String owner) {
    final p = players[owner];
    if (p != null) return p.downed ? null : (p.x, p.y);
    for (final e in echoes) {
      if (e.tag == owner) return (e.x, e.y);
    }
    return null;
  }

  List<SFoe> _nearestFoes(double x, double y, int n) {
    if (foes.isEmpty) return const [];
    final near = foes
        .where((f) => (f.x - x).abs() < 380 && (f.y - y).abs() < 260)
        .toList()
      ..sort((a, b) => ((a.x - x) * (a.x - x) + (a.y - y) * (a.y - y))
          .compareTo((b.x - x) * (b.x - x) + (b.y - y) * (b.y - y)));
    return near.take(n).toList();
  }

  static (double, double) _dir(double x, double y, double tx, double ty) {
    final dx = tx - x, dy = ty - y;
    final d = math.sqrt(dx * dx + dy * dy);
    return d < 0.001 ? (1, 0) : (dx / d, dy / d);
  }

  // ------------------------------------------------------------------
  // Damage, elements and combos (§ 4.4)
  // ------------------------------------------------------------------

  /// A plain blow from outside the simulation (tests and tools).
  void debugHit(SFoe f, double damage, String owner, double dx, double dy,
          {Element el = Element.none}) =>
      _hit(f, damage, owner, dx, dy, el: el, knock: 0, quiet: true);

  /// A blow from a weapon whose affinity is rank [rank] (tests).
  void debugRankedHit(SFoe f, double damage, String owner, int rank,
          {Element el = Element.none}) =>
      _hit(f, damage, owner, 0, 0, el: el, knock: 0, quiet: true, rank: rank);

  /// Ticks the foes' statuses for [dt] seconds (tests).
  void debugStatus(double dt) => _statuses(dt);

  /// Hurts hero [id] as a blow would (tests).
  void debugHurt(String id, double dmg) => _damageHero(players[id]!, dmg);

  /// A fresh offer for [p] (tests).
  List<String> debugRollOffer(SHero p) => _rollOffer(p);

  /// Sets off a combo on [f] as [hero]'s hit would (tests).
  void debugCombo(SFoe f, Element a, Element b, SHero hero) =>
      _combo(f, a, b, hero);

  /// Vanguard and Distance (§ 13.28): damage by how far the foe is.
  static double _reachMul(SHero h, SFoe f) {
    final van = h.tree(TreeNode.vanguard), far = h.tree(TreeNode.distance);
    if (!van && !far) return 1;
    final dx = f.x - h.x, dy = f.y - h.y;
    final d2 = dx * dx + dy * dy;
    if (van && d2 < 140 * 140) return 1.25;
    if (far && d2 > 220 * 220) return 1.25;
    return 1;
  }

  /// The tree on how fast the first weapon strikes (§ 13.28).
  static double _treeHaste(SHero h, WeaponKind w) => w != h.mainWeapon
      ? 1
      : (h.tree(TreeNode.heavy) ? 1.3 : 1) *
          (h.tree(TreeNode.swift) ? 0.75 : 1) *
          (1 - 0.03 * h.nodeRank(TreeNode.tempo));

  void _hit(SFoe f, double damage, String owner, double dx, double dy,
      {double knock = 140,
      Element el = Element.none,
      Element el2 = Element.none,
      bool quiet = false,
      bool leech = false,
      int rank = 0}) {
    if (f.hp <= 0) return;
    final r = rank > 0 ? rank : _rankNow;
    final steals = leech || _leeching;
    final striker = _heroOf(owner);
    var dmg = damage *
        (striker != null &&
                (f.def.boss || f.elite) &&
                striker.cap(Capstone.hunter)
            ? 1.3
            : 1) *
        (f.has(Element.shock) ? 1 + SurvivorCatalog.ampPct(0) + f.amp : 1) *
        _guard(f, el, el2) *
        (striker == null ? 1 : _reachMul(striker, f)) *
        (f.sand > 0 ? 1.2 : 1);
    if (striker != null && !f.struck) {
      // First strike (§ 13.28): the opening blow on each foe.
      f.struck = true;
      dmg *= 1 + 0.25 * striker.metaLevel(MetaPerk.firstStrike);
    }
    if (f.def.role == FoeRole.armored) {
      // Hard in front, soft behind (§ 13.21). [dx, dy] points from the
      // blow into the foe; facing the blow means looking against it.
      final d = math.sqrt(dx * dx + dy * dy);
      if (d > 0.01) {
        final dot = (dx * f.fx + dy * f.fy) / d;
        dmg *= dot < -0.3 ? 0.35 : (dot > 0.3 ? 1.5 : 1);
      }
    }
    if (f.shield > 0 && dmg > 0) {
      final soak = math.min(f.shield, dmg);
      f.shield -= soak;
      dmg -= soak;
      f.shieldWait = 4;
    }
    if (dmg <= 0) {
      f.flash = 0.05;
      return;
    }
    f.hp -= dmg;
    f.lastDamage = dmg;
    if (owner.isNotEmpty) f.lastHit = owner;
    f.flash = 0.12;
    if (!quiet || dmg >= 20) _mark(MarkKind.damage, f.x, f.y - f.radius, dmg);
    if (!f.def.boss && knock > 0) {
      final d = math.sqrt(dx * dx + dy * dy);
      if (d > 0.01) {
        f.kx += dx / d * knock * (f.elite ? 0.4 : 1);
        f.ky += dy / d * knock * (f.elite ? 0.4 : 1);
      }
    }
    final hero = _heroOf(owner);
    final thirst = hero != null && hero.cap(Capstone.thirst);
    if ((steals || thirst) &&
        hero != null &&
        !hero.downed &&
        hero.leechBudget > 0) {
      // Thirst (§ 13.27): every blow steals a little.
      final rate = steals
          ? SurvivorCatalog.leechPct(r)
          : SurvivorCatalog.thirstPct;
      final heal = math.min(hero.leechBudget, dmg * rate);
      hero.leechBudget -= heal;
      hero.hp = math.min(hero.maxHp, hero.hp + heal);
    }
    if (f.hp > 0) {
      // A two-element weapon marks its statuses as its own: they never
      // set each other off (§ 4.4), only another weapon's or ally's do.
      final src = el2 == Element.none
          ? null
          : '$owner/${el.index}/${el2.index}';
      _applyElement(f, el, hero, src: src);
      if (r > 0 && !steals) _ranked(f, el, r, dmg, owner);
      _applyElement(f, el2, hero, src: src);
      // An evolved weapon fuses its two elements (§ 13.23).
      if (el2 != Element.none &&
          el != Element.none &&
          owner.isNotEmpty &&
          f.fuseCd <= 0) {
        f.fuseCd = 0.4;
        _fuse(f, el, el2, owner, dmg);
      }
    }
    if (f.hp <= 0) _credit(f);
  }

  /// What an evolved weapon's two elements do together (§ 13.23). The
  /// same element twice is "pure": its own effect, doubled. Follow-up
  /// blows carry no second element, so they never fuse again.
  void _fuse(SFoe f, Element a, Element b, String owner, double dmg) {
    void show(Combo c) => _mark(MarkKind.combo, f.x, f.y, c.index.toDouble());
    void chain(int n, double k, {Element el = Element.none}) {
      final x = f.x, y = f.y;
      _later(0, () {
        for (final o in _nearestFoes(x, y, n + 1)) {
          if (identical(o, f)) continue;
          final dx = o.x - x, dy = o.y - y;
          if (dx * dx + dy * dy > 110 * 110) continue;
          _mark(MarkKind.zap, x, y, math.atan2(dy, dx));
          _hit(o, dmg * k, owner, dx, dy, knock: 0, el: el, quiet: true);
        }
      });
    }

    void again(double after, double k, {Element el = Element.none}) =>
        _later(after, () {
          if (f.hp > 0) _hit(f, dmg * k, owner, 0, 0, knock: 0, el: el, quiet: true);
        });

    final pair = {a, b};
    if (a == b) {
      switch (a) {
        case Element.fire:
          show(Combo.overload);
          f.status[Element.fire] = SurvivorCatalog.statusSeconds * 2;
          again(0, 0.5, el: Element.fire);
        case Element.frost:
          show(Combo.shatter);
          _freeze(f, 0.8);
        case Element.shock:
          show(Combo.overload);
          chain(3, 0.6, el: Element.shock);
        case Element.echo:
          show(Combo.resonance);
          again(0.5, 1);
        // § 13.39: the new elements, pure.
        case Element.poison:
          f.poison = math.min(SurvivorCatalog.poisonCap, f.poison + 1);
        case Element.water:
          f.soak = SurvivorCatalog.wetSlowPure;
        case Element.holy:
          f.status[Element.holy] = SurvivorCatalog.statusSeconds * 2;
        case Element.none:
          break;
      }
    } else if (!pair.contains(Element.echo) &&
        pair.any((e) => !Element.base.contains(e))) {
      // § 13.39: a fused element with its evolution's second one.
      _newReaction(f, a, b, dmg, owner);
    } else if (pair.containsAll([Element.fire, Element.frost])) {
      // Steam: a cloud that slows and burns whoever is in it.
      show(Combo.steam);
      final x = f.x, y = f.y;
      _later(0, () {
        for (final o in [...foes]) {
          final dx = o.x - x, dy = o.y - y;
          if (dx * dx + dy * dy > 48 * 48) continue;
          o.status[Element.frost] = 1.5;
          o.status[Element.fire] = 1.5;
          _hit(o, dmg * 0.3, owner, dx, dy, knock: 0, quiet: true);
        }
      });
    } else if (pair.containsAll([Element.fire, Element.shock])) {
      // Plasma: jumps to two foes nearby and sets them on fire.
      show(Combo.overload);
      chain(2, 0.6, el: Element.fire);
    } else if (pair.containsAll([Element.frost, Element.shock])) {
      // Crystal: freezes; hitting it frozen bursts it in shards.
      show(Combo.shatter);
      if (f.frozen > 0) {
        f.frozen = 0;
        final x = f.x, y = f.y;
        _later(0, () => _burst(x, y, 55, dmg * 0.8, owner));
      } else {
        _freeze(f, 0.6);
      }
    } else if (pair.containsAll([Element.echo, Element.fire])) {
      // Ember echo: the blow comes again a second later.
      show(Combo.resonance);
      again(1, 0.7, el: Element.fire);
    } else if (pair.containsAll([Element.echo, Element.frost])) {
      // Pause: the foe's time stops for a moment.
      show(Combo.resonance);
      _freeze(f, f.def.boss ? 0.3 : 0.7);
    } else if (pair.containsAll([Element.echo, Element.shock])) {
      // Resonance: bounces on, harder each time.
      show(Combo.resonance);
      chain(1, 1.3, el: Element.shock);
    }
  }

  void _credit(SFoe f) {
    if (f.has(Element.holy)) _holyDeath(f);
    final hero = _heroOf(f.lastHit);
    if (hero == null) return;
    hero.kills++;
    // Spark (§ 13.23): every few kills, a burst where the foe fell.
    final sp = hero.passive(PassiveKind.spark);
    if (sp > 0 && ++hero.sparkKills >= 12 - 2 * sp) {
      hero.sparkKills = 0;
      final x = f.x, y = f.y, id = hero.id;
      final dmg = (18 + time / 8) * hero.might;
      _later(0, () {
        _mark(MarkKind.combo, x, y, Combo.overload.index.toDouble());
        _burst(x, y, 70, dmg, id, spread: Element.shock);
      });
    }
    if (hero.trait == HeroTrait.bloodthirst && !hero.downed) {
      hero.hp = math.min(hero.maxHp, hero.hp + (hero.traitI ? 2.5 : 1.5));
    }
  }

  /// Holy (§ 13.39): a consecrated foe heals the heroes around it.
  void _holyDeath(SFoe f) {
    f.status.remove(Element.holy);
    const r = SurvivorCatalog.holyReach;
    for (final p in _standing) {
      final dx = p.x - f.x, dy = p.y - f.y;
      if (dx * dx + dy * dy > r * r || p.holyCd > 0) continue;
      p.holyCd = SurvivorCatalog.holyEvery;
      p.hp = math.min(p.maxHp, p.hp + SurvivorCatalog.holyHeal);
    }
  }

  /// Reaction (§ 13.34): the Elementalist's combos leave a field that
  /// bites three times and bring her ability closer.
  void _reaction(SFoe f, SHero h, double base) {
    h.activeCd = math.max(0, h.activeCd - (h.traitI ? 1.5 : 1.0));
    if (h.fieldCd > 0) return;
    h.fieldCd = 0.5;
    final x = f.x, y = f.y, id = h.id;
    final r = SurvivorCatalog.fieldRadius * h.reach;
    for (var i = 0; i < 3; i++) {
      _later(0.5 * i, () {
        _mark(MarkKind.nova, x, y, r);
        _burst(x, y, r, base * 0.3, id);
      });
    }
  }

  /// A ranked affinity (§ 13.26) on top of its plain status: stronger
  /// burn, slow and shock, frost that freezes and bites, echo that
  /// resounds. Each foe keeps the strongest one it suffered.
  void _ranked(SFoe f, Element e, int r, double dmg, String owner) {
    switch (e) {
      case Element.fire when f.has(Element.fire):
        f.burn = math.max(f.burn, dmg * SurvivorCatalog.burnPct(r));
      case Element.frost when f.has(Element.frost):
        f.slow = math.max(
            f.slow, SurvivorCatalog.slowPct(r) - SurvivorCatalog.slowPct(0));
        f.bite = math.max(f.bite, dmg * SurvivorCatalog.bitePct(r));
        if (f.frozen <= 0 && _rng.nextDouble() < SurvivorCatalog.freezePct(r)) {
          _freeze(f, SurvivorCatalog.rankFreeze);
        }
      case Element.shock when f.has(Element.shock):
        f.amp = math.max(
            f.amp, SurvivorCatalog.ampPct(r) - SurvivorCatalog.ampPct(0));
      case Element.echo:
        final more = dmg * SurvivorCatalog.resonPct(r);
        if (more <= 0 || f.hp <= 0) return;
        f.hp -= more;
        f.lastDamage = more;
        if (owner.isNotEmpty) f.lastHit = owner;
        if (more >= 20) _mark(MarkKind.damage, f.x, f.y - f.radius, more);
      default:
    }
  }

  /// Forgets what a ranked status added once that status wears off.
  static void _clearRank(SFoe f, Element e) {
    switch (e) {
      case Element.poison:
        f.poison = 0;
      case Element.water:
        f.soak = 0;
      case Element.fire:
        f.burn = 0;
      case Element.frost:
        f.slow = 0;
        f.bite = 0;
      case Element.shock:
        f.amp = 0;
      default:
    }
  }

  void _applyElement(SFoe f, Element e, SHero? hero, {String? src}) {
    if (e == Element.none || f.hp <= 0) return;
    if (f.comboCd <= 0) {
      for (final other in f.status.keys.toList()) {
        if (other == e || !f.has(other)) continue;
        if (src != null && f.statusSrc[other] == src) continue;
        // § 13.39: some pairs just live together.
        if (!reacts(e, other)) continue;
        _poisonNow = f.poison;
        f.status.remove(other);
        f.statusSrc.remove(other);
        _clearRank(f, other);
        f.comboCd = SurvivorCatalog.comboCooldown;
        _combo(f, e, other, hero);
        return;
      }
    }
    f.status[e] = SurvivorCatalog.statusSeconds * (hero?.statusMul ?? 1);
    if (e == Element.poison) {
      f.poison = math.min(SurvivorCatalog.poisonCap, f.poison + 1);
    }
    if (e == Element.water) f.soak = math.max(f.soak, SurvivorCatalog.wetSlow);
    if (src == null) {
      f.statusSrc.remove(e);
    } else {
      f.statusSrc[e] = src;
    }
  }

  /// Freezes [f] for [secs]. Bosses only slow down, and each freeze in a
  /// row lasts half the one before (§ 4.4): no boss is held forever.
  void _freeze(SFoe f, double secs) {
    if (f.def.boss) {
      secs *= math.pow(0.5, f.freezes).toDouble();
      f.freezes++;
      f.chillTimer = SurvivorCatalog.bossFreezeDecay;
      if (secs < 0.1) return;
    }
    f.frozen = math.max(f.frozen, secs);
  }

  /// Poison stacks a reaction found before it cleared them.
  int _poisonNow = 0;

  /// Whether two statuses set each other off (§ 4.4, § 13.39).
  static bool reacts(Element a, Element b) {
    if (a == b || a == Element.none || b == Element.none) return false;
    if (a == Element.echo || b == Element.echo) return true;
    final pair = {a, b};
    if (pair.containsAll([Element.water, Element.shock]) ||
        pair.containsAll([Element.water, Element.frost]) ||
        pair.containsAll([Element.poison, Element.fire])) {
      return true;
    }
    // The four first elements all react with each other.
    return Element.base.contains(a) && Element.base.contains(b);
  }

  /// The reactions of the elements a fusion brings (§ 13.39). [stacks]:
  /// the poison the foe carried before the blow. True when it was one.
  bool _newReaction(SFoe f, Element a, Element b, double base, String owner,
      {int stacks = 0}) {
    final pair = {a, b};
    if (pair.containsAll([Element.water, Element.shock])) {
      _mark(MarkKind.combo, f.x, f.y, Combo.electrocute.index.toDouble());
      _freeze(f, 0.6);
      _hit(f, base * 1.5, owner, 0, 0, knock: 0);
      return true;
    }
    if (pair.containsAll([Element.water, Element.frost])) {
      _mark(MarkKind.combo, f.x, f.y, Combo.flashFreeze.index.toDouble());
      _freeze(f, 1.5);
      return true;
    }
    if (pair.containsAll([Element.poison, Element.fire])) {
      _mark(MarkKind.combo, f.x, f.y, Combo.toxic.index.toDouble());
      final n = math.max(1, stacks);
      _burst(f.x, f.y, 70, base * (1 + 0.25 * n), owner);
      return true;
    }
    return false;
  }

  void _combo(SFoe f, Element a, Element b, SHero? hero) {
    combos++;
    if (hero != null) hero.combos++;
    final owner = hero?.id ?? '';
    final base = (24 + time / 5) * (hero?.comboMul ?? 1) * (hero?.might ?? 1);
    if (hero != null && hero.trait == HeroTrait.elemental) _reaction(f, hero, base);
    final pair = {a, b};
    final stacks = math.max(f.poison, _poisonNow);
    _poisonNow = 0;
    if (!pair.contains(Element.echo) &&
        _newReaction(f, a, b, base, owner, stacks: stacks)) {
      if (pair.contains(Element.poison)) f.poison = 0;
      return;
    }
    if (pair.contains(Element.echo)) {
      // Resonance: the hit comes back half a second later.
      _mark(MarkKind.combo, f.x, f.y, Combo.resonance.index.toDouble());
      final again = base + f.lastDamage;
      _later(0.5, () {
        if (f.hp > 0) _hit(f, again, owner, 0, 0, knock: 0);
        _mark(MarkKind.combo, f.x, f.y, Combo.resonance.index.toDouble());
      });
    } else if (pair.containsAll([Element.fire, Element.frost])) {
      _mark(MarkKind.combo, f.x, f.y, Combo.steam.index.toDouble());
      _burst(f.x, f.y, 70, base * 1.2, owner);
    } else if (pair.containsAll([Element.fire, Element.shock])) {
      _mark(MarkKind.combo, f.x, f.y, Combo.overload.index.toDouble());
      _burst(f.x, f.y, 60, base * 1.5, owner, spread: Element.fire);
    } else {
      _mark(MarkKind.combo, f.x, f.y, Combo.shatter.index.toDouble());
      // Bosses take a flat blow, not a share of their life.
      _hit(f, f.def.boss ? base * 3 : base + f.maxHp * 0.25, owner, 0, 0,
          knock: 0);
      if (!f.def.boss) _freeze(f, 1.5);
    }
  }

  void _burst(double x, double y, double r, double dmg, String owner,
      {Element spread = Element.none}) {
    for (final o in [...foes]) {
      final dx = o.x - x, dy = o.y - y;
      if (dx * dx + dy * dy > (r + o.radius) * (r + o.radius)) continue;
      // Splash never chains into new combos.
      _hit(o, dmg, owner, dx, dy, knock: 200);
      if (spread != Element.none && o.hp > 0) o.status[spread] = SurvivorCatalog.statusSeconds;
    }
  }

  void _stepShots(double dt) {
    final grid = _foeGrid();
    for (final s in [...shots]) {
      if (s.life <= 0) continue;
      s.age += dt;
      switch (s.kind) {
        case ShotKind.orb:
          final pos = _ownerPos(s.owner);
          if (pos == null) {
            s.life = 0;
            continue;
          }
          final a = time * 3 + s.slot * math.pi * 2 / s.slots;
          s.x = pos.$1 + math.cos(a) * s.orbitR;
          s.y = pos.$2 + math.sin(a) * s.orbitR;
          s.spin = a;
        case ShotKind.mine:
          s.life -= dt;
          final near = foes.any((f) =>
              (f.x - s.x) * (f.x - s.x) + (f.y - s.y) * (f.y - s.y) <
              (s.radius + f.radius) * (s.radius + f.radius));
          if (near && s.age > 0.3) {
            s.life = 0;
            _mark(MarkKind.mineBlast, s.x, s.y, s.blast);
            for (final f in [...foes]) {
              final dx = f.x - s.x, dy = f.y - s.y;
              if (dx * dx + dy * dy < (s.blast + f.radius) * (s.blast + f.radius)) {
                _hit(f, s.damage, s.owner, dx, dy,
                    knock: 220, el: s.el, el2: s.el2, leech: s.leech, rank: s.rank);
              }
            }
            _blastForm(s, s.blast);
          }
          continue;
        case ShotKind.bomb:
          s.vy += s.gravity * dt;
          s.x += s.vx * dt;
          s.y += s.vy * dt;
          s.spin += dt * 8;
          s.life -= dt;
          if (s.life <= 0) {
            _mark(MarkKind.mineBlast, s.x, s.y, s.blast);
            for (final f in [...foes]) {
              final dx = f.x - s.x, dy = f.y - s.y;
              if (dx * dx + dy * dy <
                  (s.blast + f.radius) * (s.blast + f.radius)) {
                _hit(f, s.damage, s.owner, dx, dy,
                    knock: 240, el: s.el, el2: s.el2, leech: s.leech, rank: s.rank);
              }
            }
            _blastForm(s, s.blast);
          }
          continue;
        case ShotKind.rod:
          s.life -= dt;
          _zoneForm(s, dt);
          s.tick -= dt;
          if (s.tick <= 0) {
            s.tick = 0.5;
            final near = _nearestFoes(s.x, s.y, s.pierce)
                .where((f) =>
                    (f.x - s.x) * (f.x - s.x) + (f.y - s.y) * (f.y - s.y) <
                    s.blast * s.blast)
                .toList();
            for (final f in near) {
              final id = (_zap++ % 997) + 1.0;
              _mark(MarkKind.zap, s.x, s.y - 12, id);
              _mark(MarkKind.zap, f.x, f.y, id);
              _hit(f, s.damage, s.owner, f.x - s.x, f.y - s.y,
                  knock: 30, el: s.el, el2: s.el2, leech: s.leech, rank: s.rank);
            }
          }
          continue;
        case ShotKind.vortex:
          s.life -= dt;
          _zoneForm(s, dt);
          s.spin += dt * 6;
          s.tick -= dt;
          final hitNow = s.tick <= 0;
          if (hitNow) s.tick = 0.4;
          for (final f in [...foes]) {
            final dx = s.x - f.x, dy = s.y - f.y;
            final d2 = dx * dx + dy * dy;
            if (d2 > s.blast * s.blast) continue;
            if (!f.def.boss && d2 > 64) {
              final d = math.sqrt(d2);
              f.x += dx / d * 150 * dt;
              f.y += dy / d * 150 * dt;
            }
            if (hitNow) {
              _hit(f, s.damage, s.owner, 0, 0,
                  knock: 0, el: s.el, el2: s.el2, quiet: true, leech: s.leech, rank: s.rank);
            }
          }
          continue;
        case ShotKind.anchor:
          s.life -= dt;
          s.spin += dt * 12;
          if (s.age > 0.45) {
            final pos = _ownerPos(s.owner);
            if (pos == null) {
              s.life = 0;
              continue;
            }
            if (!s.turned) {
              s.turned = true;
              s.hit.clear();
            }
            final (dx, dy) = _dir(s.x, s.y, pos.$1, pos.$2);
            s.vx += (dx * 460 - s.vx) * math.min(1, dt * 6);
            s.vy += (dy * 460 - s.vy) * math.min(1, dt * 6);
            if ((pos.$1 - s.x).abs() < 16 && (pos.$2 - s.y).abs() < 16) s.life = 0;
          }
          s.x += s.vx * dt;
          s.y += s.vy * dt;
        case ShotKind.lob:
          s.vy += s.gravity * dt;
          s.x += s.vx * dt;
          s.y += s.vy * dt;
          s.spin += dt * 8;
          s.life -= dt;
          if (s.life <= 0) {
            _mark(MarkKind.mineBlast, s.x, s.y, s.blast);
            _specArea(s, s.blast, knock: 220);
            _blastForm(s, s.blast);
          }
          continue;
        case ShotKind.zone:
          s.life -= dt;
          _zoneForm(s, dt);
          s.tick -= dt;
          s.spin += dt * 2;
          if (s.tick <= 0) {
            s.tick = 0.5;
            _specArea(s, s.blast, knock: 0);
          }
          continue;
        case ShotKind.pendulum:
          s.life -= dt;
          final pos = _ownerPos(s.owner);
          if (pos == null) {
            s.life = 0;
            continue;
          }
          if (!s.turned && s.age > s.tick / 2) {
            // On the way back it can hit the same foes again.
            s.turned = true;
            s.hit.clear();
          }
          final k = math.sin(math.pi * math.min(1, s.age / s.tick));
          s.x = pos.$1 + s.vx * s.blast * k;
          s.y = pos.$2 + s.vy * s.blast * k;
          s.spin += dt * 10;
        default:
          s.vy += s.gravity * dt;
          s.x += s.vx * dt;
          s.y += s.vy * dt;
          s.life -= dt;
          s.spin += dt * 10;
          if (s.kind == ShotKind.bolt ||
              (s.kind == ShotKind.missile &&
                  (WeaponKind.values[s.wpn].spec?.homing ?? false))) {
            _home(s, dt);
          }
      }
      final cx = (s.x / 32).floor(), cy = (s.y / 32).floor();
      outer:
      for (var ox = -1; ox <= 1; ox++) {
        for (var oy = -1; oy <= 1; oy++) {
          for (final f in grid[_key(cx + ox, cy + oy)] ?? const <SFoe>[]) {
            if (f.hp <= 0) continue;
            final r = s.radius + f.radius;
            final dx = f.x - s.x, dy = f.y - s.y;
            if (dx * dx + dy * dy > r * r) continue;
            if (s.kind == ShotKind.orb) {
              final last = s.rehit[f.uid];
              if (last != null && time - last < 0.5) continue;
              s.rehit[f.uid] = time;
            } else {
              if (s.hit.contains(f.uid)) continue;
              s.hit.add(f.uid);
            }
            if (s.wpn >= 0 && WeaponKind.values[s.wpn].spec != null) {
              _specHit(f, s.damage, s.owner, s.vx == 0 ? dx : s.vx,
                  s.vy == 0 ? dy : s.vy, WeaponKind.values[s.wpn], s.el, s.el2,
                  leech: s.leech, rank: s.rank);
            } else {
            _hit(f, s.damage, s.owner, s.vx == 0 ? dx : s.vx,
                s.vy == 0 ? dy : s.vy,
                el: s.el,
                el2: s.el2,
                // Orbs outlive the pick, so they ask the hero (§ 13.25).
                leech: s.leech ||
                    (s.kind == ShotKind.orb &&
                        !s.fromEcho &&
                        (players[s.owner]?.leech.contains(WeaponKind.tome) ?? false)),
                rank: s.rank > 0 || s.kind != ShotKind.orb || s.fromEcho
                    ? s.rank
                    : players[s.owner]?.rank(WeaponKind.tome) ?? 0);
            }
            if (s.kind == ShotKind.pendulum && f.marked) {
              // Sets off the status: a burst around the foe.
              _mark(MarkKind.shardPop, f.x, f.y, 40);
              _burst(f.x, f.y, 40, s.damage * 0.5, s.owner);
            }
            if (s.kind == ShotKind.shard) {
              // The echo of the hit bursts 1.2 s later.
              final owner = s.owner, dmg = s.damage * 1.5;
              _later(1.2, () {
                if (f.hp <= 0) return;
                _mark(MarkKind.shardPop, f.x, f.y, 34);
                _burst(f.x, f.y, 34, dmg, owner);
              });
            }
            if (s.form != null && _hitForm(s, f)) break outer;
            if (s.kind != ShotKind.orb) {
              if (s.pierce <= 0) {
                s.life = 0;
                break outer;
              }
              s.pierce--;
            }
          }
        }
      }
    }
    shots.removeWhere((s) => s.life <= 0);
  }

  void _home(SShot s, double dt) {
    final t = _nearestFoes(s.x, s.y, 1);
    if (t.isEmpty) return;
    final (dx, dy) = _dir(s.x, s.y, t[0].x, t[0].y);
    final sp = math.sqrt(s.vx * s.vx + s.vy * s.vy);
    s.vx += (dx * sp - s.vx) * math.min(1, dt * 4);
    s.vy += (dy * sp - s.vy) * math.min(1, dt * 4);
  }

  /// What a hero's kill sets off (§ 13.28).
  void _onKill(SHero k, SFoe f) {
    if (k.trait == HeroTrait.fury) {
      k.streak = math.min(SurvivorCatalog.streakMax, k.streak + 1);
      k.streakIdle = 0;
    }
    if (k.trait == HeroTrait.bloodthirst) k.bloodIdle = 0;
    if (k.trait == HeroTrait.necromancy) {
      k.souls = math.min(SurvivorCatalog.soulsMax(k.traitI), k.souls + 1);
    }
    // Repetition (Altar, § 13.33): every so many kills the main weapon
    // fires once more.
    final rep = k.metaLevel(MetaPerk.echoes);
    if (rep > 0 && !k.downed && ++k.repeatKills >= 50 - 10 * rep) {
      k.repeatKills = 0;
      final w = k.weapons.containsKey(k.primary) ? k.primary : k.weapons.keys.first;
      _mark(MarkKind.shardPop, k.x, k.y, 30);
      _fire(w, k.weapons[w] ?? 1, k.id, k.x, k.y, k.fx, k.fy, k.might, k.reach);
    }
    if (k.tree(TreeNode.bloodCharge)) k.activeCd = math.max(0, k.activeCd - 0.25);
    final bounty = k.metaLevel(MetaPerk.bounty);
    if ((f.elite || f.def.boss) &&
        bounty > 0 &&
        k.potions < SurvivorCatalog.maxPotions &&
        _rng.nextDouble() < 0.25 * bounty) {
      k.potions++;
      _mark(MarkKind.potion, f.x, f.y, 0);
    }
    final burst = k.metaLevel(MetaPerk.burst);
    if (burst > 0 && _rng.nextDouble() < 0.06 * burst) {
      // Echo burst: the foe blows up and hurts those around it.
      _mark(MarkKind.mineBlast, f.x, f.y, 60);
      for (final o in foes) {
        if (o == f || o.hp <= 0) continue;
        final dx = o.x - f.x, dy = o.y - f.y;
        if (dx * dx + dy * dy < 60 * 60) {
          _hit(o, (20 + 4.0 * level) * k.might, k.id, dx, dy,
              el: Element.echo, quiet: true);
        }
      }
    }
  }

  void _reap() {
    final splits = <(int, double, double)>[];
    for (final f in foes) {
      if (f.hp > 0 || f.vanished) continue;
      _mark(MarkKind.death, f.x, f.y, f.def.boss ? 1 : (f.elite ? 0.5 : 0));
      if (_heroOf(f.lastHit) case final k?) _onKill(k, f);
      if (f.def.boss) {
        if (f.brain?.lane case final l?) lanes.remove(l);
        bossesKilled++;
        for (var i = 0; i < 12; i++) {
          final a = i * math.pi / 6;
          gems.add((f.x + math.cos(a) * 30, f.y + math.sin(a) * 30, f.def.xp ~/ 12));
        }
        if (finalSpawned && f.def.id == mapDef.finalBoss) {
          status = RunStatus.victory;
        } else {
          // Boss chest (§ 3.4): every hero gets two upgrades at once.
          _openChest(f.x, f.y, 1, MarkKind.bossChest);
        }
      } else if (f.runner) {
        for (var i = 0; i < 16; i++) {
          final a = i * math.pi / 8;
          gems.add((f.x + math.cos(a) * 26, f.y + math.sin(a) * 26, 6 + level));
        }
        chests.add((f.x, f.y));
        if (event == RunEvent.runner) _endEvent(true, f.x, f.y);
      } else {
        gems.add((f.x, f.y, f.def.xp * (f.elite ? 5 : 1)));
        if (f.elite && chests.isEmpty && _rng.nextBool()) chests.add((f.x, f.y));
        if (f.def.role == FoeRole.bomber) {
          rifts.add(SRift(f.x, f.y, 52, 1.0,
              damage: _foeBlow(f.def, 1.4), hurtsFoes: false));
        }
        if (f.hasTrait(EliteTrait.splitter)) splits.add((f.kind, f.x, f.y));
        if (tier >= SurvivorCatalog.tierDeathPools && _rng.nextDouble() < 0.08) {
          pools.add(SPool(f.x, f.y, 24, 4, _foeBlow(f.def, 0.5)));
        }
      }
    }
    foes.removeWhere((f) => f.hp <= 0);
    bossAltars.removeWhere((a) => !foes.any((f) => f.uid == a.boss));
    // A splitter breaks into three smaller foes of its kind.
    for (final (kind, x, y) in splits) {
      for (var k = 0; k < 3; k++) {
        final a = k * math.pi * 2 / 3;
        _spawnFoe(kind, at: (x + math.cos(a) * 18, y + math.sin(a) * 18));
      }
    }
    if (gems.length > 400) gems.removeRange(0, gems.length - 400);
  }

  void _stepGems(double dt) {
    var gained = 0;
    gemsFlying = false;
    for (var i = gems.length - 1; i >= 0; i--) {
      final (gx, gy, v) = gems[i];
      final p = _nearestHero(gx, gy);
      if (p == null) break;
      final dx = p.x - gx, dy = p.y - gy;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d < 12) {
        gems.removeAt(i);
        gained += v;
        final harvest = p.metaLevel(MetaPerk.harvest);
        if (harvest > 0 && !p.downed) {
          p.hp = math.min(p.maxHp, p.hp + 0.25 * harvest);
        }
      } else if (d < p.pickup) {
        gems[i] = (gx + dx / d * 300 * dt, gy + dy / d * 300 * dt, v);
        gemsFlying = true;
      }
    }
    if (gained == 0) return;
    _xpAcc += gained * _xpMul;
    xp += _xpAcc.floor();
    _xpAcc -= _xpAcc.floor();
    while (xp >= xpToNext) {
      xp -= xpToNext;
      level++;
      for (final p in players.values) {
        p.pendingPicks++;
        if (p.offer.isEmpty) _nextOffer(p);
      }
    }
  }

  /// Potions (§ 13.31): more often with more heroes, a few at most; a
  /// hero with full life walks over them, so they stay for whoever
  /// needs one.
  void _stepPotions(double dt) {
    final alive = _standing.toList();
    if (alive.isEmpty) return;
    _potionClock -= dt * players.length;
    if (_potionClock <= 0) {
      _potionClock = SurvivorCatalog.potionEvery;
      if (potions.length < 1 + players.length) {
        final p = alive[_rng.nextInt(alive.length)];
        for (var k = 0; k < 8; k++) {
          final a = _rng.nextDouble() * math.pi * 2;
          final d = 220 + _rng.nextDouble() * 220;
          final (x, y) = (p.x + math.cos(a) * d, p.y + math.sin(a) * d);
          if (layout.blocked(x, y, 8)) continue;
          potions.add((x, y));
          break;
        }
      }
    }
    for (var i = potions.length - 1; i >= 0; i--) {
      final (x, y) = potions[i];
      for (final p in alive) {
        if (p.hp >= p.maxHp) continue;
        final dx = p.x - x, dy = p.y - y;
        if (dx * dx + dy * dy < 18 * 18) {
          p.hp = math.min(p.maxHp, p.hp + p.maxHp * SurvivorCatalog.potionHeal);
          _mark(MarkKind.potion, p.x, p.y, 0);
          potions.removeAt(i);
          break;
        }
      }
    }
  }

  // ------------------------------------------------------------------
  // Echoes (§ 5)
  // ------------------------------------------------------------------

  void _stepEchoes(double dt) {
    for (final p in _standing) {
      // Only the Chronomancer leaves echoes (§ 13.33).
      if (p.trait != HeroTrait.chrono) continue;
      p.echoClock += dt;
      if (p.echoClock < p.echoPeriod) continue;
      p.echoClock = 0;
      if (p.trail.length < 10) continue;
      final mine = echoes.where((e) => e.owner == p.id).toList();
      if (mine.length >= p.maxEchoes) {
        shots.removeWhere((s) => s.owner == mine.first.tag);
        echoes.remove(mine.first);
      }
      final window = (p.echoPeriod / SurvivorCatalog.echoSample).round();
      final path = p.trail.length > window
          ? p.trail.sublist(p.trail.length - window)
          : List.of(p.trail);
      echoes.add(SEcho(p.id, p.heroId, p.primary, p.weapons[p.primary] ?? 1,
          path, p.echoMul));
    }
    for (final e in echoes) {
      e.t += dt;
      final f = e.t / SurvivorCatalog.echoSample;
      final i = f.floor().clamp(0, e.path.length - 1);
      final j = (i + 1).clamp(0, e.path.length - 1);
      final k = f - f.floor();
      final nx = e.path[i].$1 + (e.path[j].$1 - e.path[i].$1) * k;
      final ny = e.path[i].$2 + (e.path[j].$2 - e.path[i].$2) * k;
      final mx = nx - e.x, my = ny - e.y;
      final ml = math.sqrt(mx * mx + my * my);
      if (ml > 0.5) {
        e.fx = mx / ml;
        e.fy = my / ml;
      }
      e.x = nx;
      e.y = ny;
      if (e.weapon == WeaponKind.tome) {
        _keepOrbs(e.tag, e.level, 1, 1, fromEcho: true, echoMul: e.mul);
        continue;
      }
      e.cooldown -= dt;
      if (e.cooldown <= 0) {
        e.cooldown = _cooldown(e.weapon, e.level);
        _fire(e.weapon, e.level, e.tag, e.x, e.y, e.fx, e.fy, 1, 1,
            echo: true, echoMul: e.mul);
      }
    }
    for (final e in echoes.where((e) => e.done).toList()) {
      shots.removeWhere((s) => s.owner == e.tag);
    }
    echoes.removeWhere((e) => e.done);
  }

  // ------------------------------------------------------------------
  // Level-up offers (§ 4.3)
  // ------------------------------------------------------------------

  /// The next level-up offer (§ 13.23):
  /// - a weapon that reached [SurvivorCatalog.affinityLevel] first picks
  ///   its element (four cards);
  /// - a maxed weapon with its partner passive picks its evolution axis
  ///   (three cards);
  /// - else three draws by weight: what the hero has comes three times as
  ///   often as something new; rare and epic passives less; never what it
  ///   threw out, what is locked, or another hero's signature weapon.
  /// Whether [w], at level [lv], still has its affinity to pick (§ 13.23).
  static bool _affinityDue(SHero p, WeaponKind w, int lv) =>
      lv >= SurvivorCatalog.affinityLevel &&
      lv < SurvivorCatalog.evoLevel &&
      w != WeaponKind.prism &&
      !p.affinity.containsKey(w) &&
      !p.leech.contains(w);

  List<String> _rollOffer(SHero p) {
    for (final e in p.weapons.entries) {
      if (_affinityDue(p, e.key, e.value)) {
        return [
          for (final el in const [
            Element.fire,
            Element.frost,
            Element.shock,
            Element.echo
          ])
            'a:${e.key.name}:${el.name}',
          // § 13.25: or keep its element and steal life.
          'a:${e.key.name}:leech',
        ];
      }
    }
    // Before evolutions (§ 13.40): an evolved weapon can't fuse any more.
    if (p.fusionReady && !p.fusionLater) {
      final pairs = fusionPairs(p);
      if (pairs.isNotEmpty) {
        return [
          for (final (a, b) in pairs.take(3)) 'f:${a.name}:${b.name}',
          fusionLater,
        ];
      }
    }
    for (final e in p.weapons.entries) {
      if (e.value == SurvivorCatalog.maxWeaponLevel &&
          !p.evoLater.contains(e.key) &&
          (p.passive(e.key.partner) >= SurvivorCatalog.maxLevel ||
              (e.key == p.mainWeapon && p.tree(TreeNode.freeEvo)))) {
        return [
          for (final c in e.key.evoChoices) 'e:${e.key.name}:$c',
          evolveLater,
        ];
      }
    }
    final cands = <(String, double)>[];
    // New weapons share a fixed weight (§ 13.30), so fifty of them don't
    // drown the upgrades of what the hero carries.
    final unseen = <String>[];
    for (final w in WeaponKind.values) {
      final key = 'w:${w.name}';
      if (p.banished.contains(key) || p.rides(w)) continue;
      final lv = p.weapons[w];
      if (lv == null) {
        if (!SurvivorCatalog.othersSignature(w, p.mainWeapon, p.def.weapon) &&
            p.weapons.length < p.maxWeapons &&
            !p.locked.contains(w.name)) {
          unseen.add(key);
        }
      } else if (lv < SurvivorCatalog.maxWeaponLevel) {
        cands.add((key, 3));
      }
    }
    for (final k in unseen) {
      cands.add((k, math.min(1.0, 6 / unseen.length)));
    }
    // The partners of carried weapons that still need levels (§ 13.30).
    final need = _partnersNeeded(p);
    for (final k in PassiveKind.values) {
      final key = 'p:${k.name}';
      if (p.banished.contains(key) || p.locked.contains(k.name)) continue;
      final lv = p.passive(k);
      final boost = need.contains(k) ? 2.0 : 1.0;
      if (lv == 0) {
        if (p.passives.length < p.maxPassives) {
          cands.add((key, boost * switch (k.rarity) {
            Rarity.common => 1.0,
            Rarity.rare => 0.45,
            Rarity.epic => 0.2,
          }));
        }
      } else if (lv < SurvivorCatalog.maxLevel) {
        cands.add((key, 3 * boost));
      }
    }
    final offer = <String>[];
    while (offer.length < p.offerSize && cands.isNotEmpty) {
      final total = cands.fold(0.0, (a, c) => a + c.$2);
      var r = _rng.nextDouble() * total;
      var i = 0;
      while (i < cands.length - 1 && r >= cands[i].$2) {
        r -= cands[i].$2;
        i++;
      }
      offer.add(cands.removeAt(i).$1);
    }
    // Swapping (§ 13.27): with full slots, something new still shows up
    // now and then, to replace what the hero has.
    final fresh = [
      if (p.weapons.length >= p.maxWeapons)
        for (final w in WeaponKind.values)
          if (!p.weapons.containsKey(w) &&
              !SurvivorCatalog.othersSignature(w, p.mainWeapon, p.def.weapon) &&
              !p.locked.contains(w.name) &&
              !p.banished.contains('w:${w.name}'))
            'x:w:${w.name}',
      if (p.passives.length >= p.maxPassives)
        for (final k in PassiveKind.values)
          if (!p.passives.containsKey(k) &&
              !p.locked.contains(k.name) &&
              !p.banished.contains('p:${k.name}'))
            'x:p:${k.name}',
    ];
    if (fresh.isNotEmpty) {
      final card = fresh[_rng.nextInt(fresh.length)];
      if (offer.isEmpty) return [..._overflow(p), card];
      if (offer.length < p.offerSize) {
        offer.add(card);
      } else if (_rng.nextDouble() < SurvivorCatalog.swapChance) {
        offer[offer.length - 1] = card;
      }
    }
    if (offer.isNotEmpty && need.isNotEmpty) {
      // A partner never goes missing for long: past two offers without
      // it, the third brings it (as a swap if the passive slots are full).
      final has = offer.any((o) => need.any((k) => o == 'p:${k.name}' || o == 'x:p:${k.name}'));
      if (has) {
        p.partnerDry = 0;
      } else if (++p.partnerDry >= SurvivorCatalog.partnerPity) {
        p.partnerDry = 0;
        final k = need.first;
        final card = p.passives.containsKey(k) || p.passives.length < p.maxPassives
            ? 'p:${k.name}'
            : 'x:p:${k.name}';
        offer[offer.length - 1] = card;
      }
    }
    return offer.isEmpty ? _overflow(p) : offer;
  }

  /// Partner passives the hero's unevolved weapons still need, the most
  /// advanced weapon first; not banished nor locked (§ 13.30).
  static List<PassiveKind> _partnersNeeded(SHero p) {
    final ws = p.weapons.entries
        .where((e) => e.value < SurvivorCatalog.evoLevel)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return <PassiveKind>{
      for (final e in ws)
        if (p.passive(e.key.partner) < SurvivorCatalog.maxLevel &&
            !p.banished.contains('p:${e.key.partner.name}') &&
            !p.locked.contains(e.key.partner.name))
          e.key.partner,
    }.toList();
  }

  /// What a hero with everything maxed gets (§ 13.24): keep a potion
  /// for later (while it holds fewer than [SurvivorCatalog.maxPotions]),
  /// a few more percent of damage for the rest of the run, or heal now.
  static List<String> _overflow(SHero p) => [
        if (p.potions < SurvivorCatalog.maxPotions) 'potion',
        'surge',
        'heal',
      ];

  /// What "always pick this" can hold (§ 13.41); sent by index + 1.
  static const alwaysOptions = ['potion', 'surge', 'heal'];

  /// Makes [option] the pick of every maxed-out offer of [id] from now
  /// on, the one on screen included; null asks again.
  void setAlways(String id, String? option) {
    final p = players[id];
    if (p == null || (option != null && !alwaysOptions.contains(option))) return;
    p.always = option;
    _autoPick(p);
  }

  /// The next offer of [p], if it still has upgrades to pick.
  void _nextOffer(SHero p) {
    p.offer = p.pendingPicks > 0 ? _rollOffer(p) : const [];
    _autoPick(p);
  }

  /// Takes [SHero.always] while the offer is a maxed-out one. Fusions,
  /// evolutions and levels left still ask. With no room for another
  /// potion it takes the damage.
  void _autoPick(SHero p) {
    final always = p.always;
    if (always == null) return;
    while (p.pendingPicks > 0 && p.offer.contains('surge')) {
      _apply(p, p.offer.contains(always) ? always : 'surge');
      p.pendingPicks--;
      p.offer = p.pendingPicks > 0 ? _rollOffer(p) : const [];
    }
  }

  /// Drinks a kept potion (§ 13.24): heals [SurvivorCatalog.potionHeal]
  /// of the hero's life. Not when downed or already full.
  void drinkPotion(String id) {
    final p = players[id];
    if (p == null || p.downed || p.potions <= 0 || p.hp >= p.maxHp) return;
    if (status != RunStatus.running) return;
    p.potions--;
    p.hp = math.min(p.maxHp, p.hp + p.maxHp * SurvivorCatalog.potionHeal);
    _mark(MarkKind.potion, p.x, p.y, 0);
  }

  /// Throws option [index] out for the rest of the run and puts a fresh
  /// one in its place (§ 13.23).
  void banish(String id, int index) {
    final p = players[id];
    if (p == null || p.pendingPicks <= 0 || p.banishes <= 0) return;
    if (index < 0 || index >= p.offer.length) return;
    final o = p.offer[index];
    if (!o.startsWith('w:') && !o.startsWith('p:')) return;
    p.banishes--;
    p.banished.add(o);
    final fresh = [for (final x in _rollOffer(p)) if (!p.offer.contains(x)) x];
    final next = [...p.offer]..removeAt(index);
    if (fresh.isNotEmpty && fresh.first.length > 1 && !fresh.first.startsWith('a:') &&
        !fresh.first.startsWith('e:')) {
      next.insert(index, fresh.first);
    }
    p.offer = next.isEmpty ? _overflow(p) : next;
    _autoPick(p);
  }

  void _apply(SHero p, String id) {
    if (id == 'heal') {
      p.hp = math.min(p.maxHp, p.hp + p.maxHp * 0.3);
      return;
    }
    if (id == 'potion') {
      p.potions = math.min(SurvivorCatalog.maxPotions, p.potions + 1);
      return;
    }
    if (id == 'surge') {
      p.surge++;
      return;
    }
    final parts = id.split(':');
    if (parts.length < 2) return;
    final name = parts[1];
    switch (parts[0]) {
      case 'a' when parts.length > 2 && parts[2] == 'leech':
        final w = WeaponKind.byName(name);
        if (w != null) p.leech.add(w);
      case 'a':
        final w = WeaponKind.byName(name);
        final el = Element.values
            .where((e) => parts.length > 2 && e.name == parts[2])
            .firstOrNull;
        if (w != null && el != null && el != Element.none) p.affinity[w] = el;
      case 'e':
        final w = WeaponKind.byName(name);
        if (w != null && p.weapons[w] == SurvivorCatalog.maxWeaponLevel) {
          p.weapons[w] = SurvivorCatalog.evoLevel;
          if (parts.length > 2) p.evoAxis[w] = parts[2];
          _mark(MarkKind.evolve, p.x, p.y, w.index.toDouble());
        }
      case 'f' when parts.length > 2:
        final a = WeaponKind.byName(name), b = WeaponKind.byName(parts[2]);
        if (a != null && b != null) fuse(p, a, b);
      case 'w':
        final w = WeaponKind.byName(name);
        if (w == null) return;
        p.weapons[w] =
            math.min(SurvivorCatalog.maxWeaponLevel, (p.weapons[w] ?? 0) + 1);
      default:
        final k = PassiveKind.byName(name);
        if (k == null) return;
        p.passives[k] = math.min(SurvivorCatalog.maxLevel, p.passive(k) + 1);
        if (k == PassiveKind.vitality) p.hp = math.min(p.maxHp, p.hp + 20);
    }
  }

  // ------------------------------------------------------------------
  // Snapshot (§ 8.3)
  // ------------------------------------------------------------------

  /// Half-size of the box around a reader's hero that its snapshot
  /// covers: a widest screen shows about 500 x 210 world units each way,
  /// plus a margin so nothing pops in at the edge.
  static const snapshotReachX = 640.0, snapshotReachY = 340.0;

  static int _statusBits(SFoe f) =>
      (f.has(Element.fire) ? 1 : 0) |
      (f.has(Element.frost) ? 2 : 0) |
      (f.has(Element.shock) ? 4 : 0) |
      (f.has(Element.echo) ? 8 : 0) |
      (f.frozen > 0 ? 16 : 0) |
      (f.runner ? 32 : 0) |
      (f.faceLeft ? 64 : 0) |
      // Elite traits (4 bits) and a shooter's aim (§ 13.21).
      f.traits << 7 |
      (f.aim > 0 ? 1 << 11 : 0) |
      (f.shield > 0 ? 1 << 12 : 0) |
      // § 13.39: the new statuses.
      (f.has(Element.water) ? 1 << 13 : 0) |
      (f.has(Element.poison) ? 1 << 14 : 0) |
      (f.has(Element.holy) ? 1 << 15 : 0);

  /// [sinceMark]: the reader's cursor; only newer marks are sent.
  ///
  /// [viewX]/[viewY]: the reader's hero. Foes, weapons, gems and rifts
  /// far off its screen are left out (§ 13.19): they are most of the
  /// bytes and nobody there can see them.
  Map<String, Object?> toSnapshot(
      {int sinceMark = 0,
      double? viewX,
      double? viewY,
      bool withGems = true}) {
    bool near(double x, double y) =>
        viewX == null ||
        viewY == null ||
        ((x - viewX).abs() < snapshotReachX &&
            (y - viewY).abs() < snapshotReachY);
    final firstMark = (sinceMark - _marksDropped).clamp(0, marks.length);
    return {
        't': 's',
        'mc': markCount,
        'm0': _marksDropped + firstMark,
        'tm': (time * 10).round(),
        'lv': level,
        'xp': xp,
        'xn': xpToNext,
        'st': status.index,
        'bk': bossesKilled,
        'mp': map,
        'sd': seed,
        'fb': finalSpawned ? 1 : 0,
        'tr': tier,
        'ew': eventsWon,
        'pz': pausedBy ?? '',
        'pw': waitingPicks ? (pickTimeout - pickWait).ceil() : 0,
        'p': [
          for (final p in players.values)
            [
              p.id,
              p.heroId,
              p.x.round(),
              p.y.round(),
              p.hp.ceil(),
              p.maxHp.round(),
              p.downed ? 1 : 0,
              (p.revive / SurvivorCatalog.reviveSeconds * 100).round(),
              p.pendingPicks,
              p.offer.join(','),
              [for (final w in p.weapons.entries) '${w.key.name}:${w.value}']
                  .join(','),
              [for (final k in p.passives.entries) '${k.key.name}:${k.value}']
                  .join(','),
              p.kills,
              p.fx < 0 ? -1 : 1,
              p.hurt > 0 ? 1 : 0,
              p.spare ? 0 : (p.activeCd / p.activeCooldown * 100).ceil(),
              p.rerolls,
              p.revives,
              p.invuln > 0 ? 1 : 0,
              p.frenzy > 0 ? 1 : 0,
              p.blessing.ceil(),
              p.combos,
              p.revivesGiven,
              p.dashLeft > 0 ? 1 : 0,
              // § 13.23: affinities (weapon:element index), banishes
              // left, evolution axes (weapon:axis).
              [
                for (final a in p.affinity.entries) '${a.key.name}:${a.value.index}',
                for (final w in p.leech)
                  '${w.name}:${SurvivorCatalog.leechAffinity}',
              ].join(','),
              p.banishes,
              [for (final a in p.evoAxis.entries) '${a.key.name}:${a.value}']
                  .join(','),
              // § 13.24: kept potions and overflow damage stacks.
              p.potions,
              p.surge,
              // § 13.27: the ability on SPACE and the ranks the Altar and
              // the tree add to each weapon's affinity.
              p.active.name,
              [
                for (final w in p.weapons.keys)
                  if (p.rankBonus(w) > 0) '${w.name}:${p.rankBonus(w)}',
              ].join(','),
              p.cap(Capstone.aegis) ? 1 : 0,
              // § 13.31: tree nodes on its start weapon, Soloist's bonus.
              [
                for (final n in SurvivorCatalog.weaponNodes)
                  if (p.tree(n)) n.name,
              ].join(','),
              (loneBonus(p) * 100).round(),
              // § 13.33: the hero's own rule.
              p.ruleValue,
              p.mainWeapon.name,
              // § 13.40: fusions (base:partner:element:element) and
              // fusions made × 2 + one waiting.
              [
                for (final f in p.fused.entries)
                  '${f.key.name}:${f.value.name}:'
                      '${p.fusedEl[f.key]!.$1.index}:${p.fusedEl[f.key]!.$2.index}',
              ].join(','),
              // Waiting only counts when the next level-up will offer it.
              p.fusions * 2 +
                  (p.fusionReady &&
                          !p.fusionLater &&
                          !p.weapons.entries
                              .any((w) => _affinityDue(p, w.key, w.value)) &&
                          fusionPairs(p).isNotEmpty
                      ? 1
                      : 0),
              // § 13.41: what it always picks, 0 = asks.
              p.always == null ? 0 : alwaysOptions.indexOf(p.always!) + 1,
              // § 13.40: evolutions put off.
              [for (final w in p.evoLater) w.name].join(','),
            ]
        ],
        // Flat rows of 6 (uid, kind, x, y, life %, flags): a third
        // fewer bytes than one list per foe (§ 13.19).
        'e2': [
          for (final f in foes)
            // Bosses go always, wherever they are: the HUD points at
            // them and shows their life (§ 13.31).
            if (near(f.x, f.y) || f.def.boss) ...[
              f.uid,
              f.kind,
              f.x.round(),
              f.y.round(),
              (f.hp / f.maxHp * 100).ceil(),
              (f.flash > 0 ? 1 : 0) | (f.elite ? 2 : 0) | _statusBits(f) << 2,
            ]
        ],
        'pr': [
          for (final s in shots)
            if (near(s.x, s.y))
            [
              s.kind.index,
              s.x.round(),
              s.y.round(),
              (s.kind == ShotKind.axe ||
                          s.kind == ShotKind.wave ||
                          s.kind == ShotKind.lob ||
                          s.kind == ShotKind.zone ||
                          s.kind == ShotKind.orb ||
                          s.kind == ShotKind.anchor ||
                          s.kind == ShotKind.bomb ||
                          s.kind == ShotKind.vortex
                      ? s.spin
                      : math.atan2(s.vy, s.vx))
                  .toStringAsFixed(2),
              s.fromEcho ? 1 : 0,
              s.el.index,
              s.el2.index,
              s.id == 0 ? (s.id = ++_shotUid) : s.id,
              if (s.wpn >= 0 || s.form != null) s.wpn,
              // § 13.37: the form, so clients draw its shape.
              if (s.form != null) s.form!.index,
            ],
          for (final m in pets)
            if (near(m.x, m.y))
              [
                (m.turret ? ShotKind.turret : ShotKind.minion).index,
                m.x.round(),
                m.y.round(),
                m.faceLeft ? '3.14' : '0.00',
                0,
                _element(players[m.owner],
                        m.turret ? WeaponKind.turret : WeaponKind.minions)
                    .index,
                0,
                m.id == 0 ? (m.id = ++_shotUid) : m.id,
              ],
          for (final s in foeShots)
            if (near(s.x, s.y))
              [
                ShotKind.spit.index,
                s.x.round(),
                s.y.round(),
                math.atan2(s.vy, s.vx).toStringAsFixed(2),
                0,
                s.el.index,
                0,
                s.id == 0 ? (s.id = ++_shotUid) : s.id,
              ]
        ],
        // Puddles (x, y, r, life %), ram lanes (x1, y1, x2, y2, width,
        // warning %), boss altars (x, y, progress %), flat (§ 13.21).
        'pl': [
          for (final p in pools)
            if (near(p.x, p.y)) ...[
              p.x.round(),
              p.y.round(),
              p.r.round(),
              (p.life / p.total * 100).ceil()
            ]
        ],
        'ln': [
          for (final l in lanes) ...[
            l.x1.round(),
            l.y1.round(),
            l.x2.round(),
            l.y2.round(),
            l.w.round(),
            ((1 - l.warn / l.total) * 100).round()
          ]
        ],
        'ba': [
          for (final a in bossAltars) ...[
            a.x.round(),
            a.y.round(),
            (a.progress * 100).round()
          ]
        ],
        // Bosses: uid, weak, resist, ward, phase, height, shielded by
        // altars.
        'bs': [
          for (final f in foes)
            if (f.brain case final b?)
              [
                f.uid,
                b.kit.weak.index,
                b.kit.resist.index,
                b.ward.index,
                b.phase,
                b.height.round(),
                bossAltars.any((a) => a.boss == f.uid) ? 1 : 0,
              ]
        ],
        // Gems lie still: flat (x, y, big) triples, and only when asked
        // ([withGems]); a snapshot without them keeps the last ones.
        if (withGems || gemsFlying)
          'g2': [
            for (final g in gems)
              if (near(g.$1, g.$2)) ...[
                g.$1.round(),
                g.$2.round(),
                g.$3 > 4 ? 1 : 0
              ]
          ],
        'ec': [
          for (final e in echoes)
            [e.heroId, e.x.round(), e.y.round(), e.fx < 0 ? -1 : 1]
        ],
        'hz': [
          for (final r in rifts)
            if (near(r.x, r.y))
            [r.x.round(), r.y.round(), r.r.round(), ((1 - r.fuse / r.total) * 100).round()]
        ],
        'po': [
          for (final q in potions) [q.$1.round(), q.$2.round()]
        ],
        'ch': [
          for (final c in chests) [c.$1.round(), c.$2.round()]
        ],
        'ev': [event, eventLeft.ceil()],
        'cc': [if (cursed case final c?) ...[c.$1.round(), c.$2.round()]],
        'al': [
          if (altar case final a?) ...[a.$1.round(), a.$2.round(), (a.$3 * 100).round()]
        ],
        'zn': [
          if (zone case final z?) ...[z.$1.round(), z.$2.round(), z.$3.round()]
        ],
        'm': [
          for (final m in marks.skip(firstMark))
            [
              m.$1,
              m.$2.round(),
              m.$3.round(),
              m.$1 == MarkKind.damage || m.$1 == MarkKind.zap
                  ? m.$4.round()
                  : double.parse(m.$4.toStringAsFixed(2)),
            ]
        ],
      };
  }
}
