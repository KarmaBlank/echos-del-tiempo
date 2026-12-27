/// Static data of Ecos del Tiempo: Vigilia (docs/specs/survivor.md § 3–5).
/// Every `sprite` is an id that already exists in
/// `assets/sprites/sprite_manifest.yaml`: this game draws no art of its own.
library;

/// Elements and their combos (§ 4.4).
enum Element {
  none,
  fire,
  frost,
  shock,
  echo,

  // § 13.39: only a fusion makes them (§ 13.40).
  water,
  poison,
  holy;

  /// The four every weapon is born with.
  static const base = [fire, frost, shock, echo];
}

/// Combos: two different elements on the same foe (§ 4.4).
enum Combo { steam, overload, shatter, resonance, electrocute, flashFreeze, toxic }

/// Hero passive that changes how it plays (§ 1.1).
enum HeroTrait {
  fury,
  affinity,
  bulwark,
  volley,
  bloodthirst,
  chrono,
  elemental,
  trapper,

  /// Necromancer: its minions get its damage, area and haste (§ 13.23).
  necromancy,

  /// Engineer: its turrets fire faster the closer it stands.
  engineering
}

/// Hero active ability, on Space (§ 1.1).
enum ActiveKind {
  dash(6),
  frostNova(10),
  aegis(14),
  roll(5),
  frenzy(15),
  rewind(12),
  storm(12),
  snare(10),

  /// Necromancer: three more minions for a while (§ 13.23).
  horde(14),

  /// Engineer: turrets fire twice as fast for a while.
  overclock(12);

  const ActiveKind(this.cooldown);
  final double cooldown;
}

/// A playable hero: the sprite of an existing class (or ascension), its
/// first weapon, its trait and its active ability.
class HeroDef {
  const HeroDef(this.id,
      {required this.maxHp,
      required this.speed,
      required this.weapon,
      required this.trait,
      required this.active,
      required this.cost});

  /// Id in the manifest's `characters:` section.
  final String id;
  final double maxHp;
  final double speed;
  final WeaponKind weapon;
  final HeroTrait trait;
  final ActiveKind active;

  /// Essence to unlock it (§ 9); 0 = from the start.
  final int cost;

  /// The two abilities its tree can unlock (§ 13.27) and its capstone.
  (ActiveKind, ActiveKind) get alternates => switch (id) {
        'guerrero' => (ActiveKind.frenzy, ActiveKind.aegis),
        'maga' => (ActiveKind.storm, ActiveKind.rewind),
        'paladin' => (ActiveKind.dash, ActiveKind.snare),
        'tirador' => (ActiveKind.snare, ActiveKind.dash),
        'guerrero_berserker' => (ActiveKind.dash, ActiveKind.storm),
        'maga_cronomante' => (ActiveKind.frostNova, ActiveKind.snare),
        'maga_elementalista' => (ActiveKind.frostNova, ActiveKind.frenzy),
        'tirador_trampero' => (ActiveKind.roll, ActiveKind.frostNova),
        'maga_nigromante' => (ActiveKind.rewind, ActiveKind.frostNova),
        _ => (ActiveKind.roll, ActiveKind.storm),
      };

  Capstone get capstone => switch (id) {
        'guerrero' || 'tirador_francotirador' => Capstone.hunter,
        'maga' || 'maga_elementalista' => Capstone.gauntlet,
        'paladin' => Capstone.aegis,
        'tirador' => Capstone.gear,
        'guerrero_berserker' || 'maga_nigromante' => Capstone.thirst,
        'maga_cronomante' => Capstone.stillness,
        _ => Capstone.hand,
      };
}

/// A node of a hero's skill tree (§ 13.27), bought with essence. Three
/// branches of three, each node needing the one above it: the weapon
/// the hero starts with, its ability (two other abilities to equip and a
/// mastery) and its essence (two steps of its own trait and a capstone
/// of its own): each hero's tree plays like that hero.
enum TreeNode {
  // Weapon branch: the hero's first weapon.
  edge(0, 0),
  drill(0, 1),
  heavy(0, 2),
  swift(0, 2),
  signature(0, 3),
  lone(0, 4),
  freeEvo(0, 4),

  // Ability branch.
  altA(1, 0),
  altB(1, 1),
  quick(1, 2),
  afterglow(1, 2),
  mastery(1, 3),
  bloodCharge(1, 4),
  twice(1, 4),

  // Essence branch: the hero's own trait.
  traitI(2, 0),
  traitII(2, 1),
  vanguard(2, 2),
  distance(2, 2),
  capstone(2, 3),
  glass(2, 4),
  stone(2, 4),

  // Minor nodes (§ 13.31): between the rows, bought up to five times.
  // Weapon branch.
  sharpen(0, 0, minor: true),
  tempo(0, 1, minor: true),
  fury(0, 2, minor: true),
  precision(0, 3, minor: true),
  // Ability branch.
  focus(1, 0, minor: true),
  recover(1, 1, minor: true),
  gather(1, 2, minor: true),
  zeal(1, 3, minor: true),
  // Essence branch.
  vigor(2, 0, minor: true),
  stride(2, 1, minor: true),
  hide(2, 2, minor: true),
  mend(2, 3, minor: true);

  const TreeNode(this.branch, this.tier, {this.minor = false});
  final int branch, tier;

  /// A minor node sits after row [tier] and has [maxRank] ranks.
  final bool minor;
  int get maxRank => minor ? 5 : 1;

  static const rows = 5;
  static const costs = [300, 700, 1500, 3000, 5000];
  static const minorCosts = [120, 260, 520, 1000];
  int get cost => costAt(0);

  /// Hero mastery a node asks for (§ 13.33): the higher rows open as
  /// the hero is played.
  int get needMastery => minor ? masteryMinor[tier] : masteryRow[tier];
  static const masteryRow = [0, 3, 6, 10, 15];
  static const masteryMinor = [1, 4, 8, 12];

  /// What the next rank costs when [owned] are bought.
  int costAt(int owned) => minor ? minorCosts[tier] * (owned + 1) : costs[tier];

  /// Rows 3 and 5 are a choice of two: both can be bought, one is on.
  bool get isChoice => !minor && (tier == 2 || tier == 4);

  /// The other option of a choice row.
  TreeNode? get rival => isChoice
      ? values.firstWhere((n) =>
          n != this && !n.minor && n.branch == branch && n.tier == tier)
      : null;

  /// What opens this node: a row's minor node needs the row (any of
  /// it); a row needs the minor node below it. Empty on the first row.
  List<TreeNode> get needs => minor
      ? at(branch, tier)
      : tier == 0
          ? const []
          : [minorAfter(branch, tier - 1)];

  /// The nodes of [branch] in [tier] (one, or two on a choice row).
  static List<TreeNode> at(int branch, int tier) => [
        for (final n in values)
          if (!n.minor && n.branch == branch && n.tier == tier) n
      ];

  /// The minor node after row [tier] of [branch].
  static TreeNode minorAfter(int branch, int tier) => values
      .firstWhere((n) => n.minor && n.branch == branch && n.tier == tier);

  static TreeNode? byName(String n) {
    for (final v in values) {
      if (v.name == n) return v;
    }
    return null;
  }
}

/// The capstone of a hero's essence branch (§ 13.27).
enum Capstone {
  /// +30% damage against bosses and elites.
  hunter('vida_arena_reloj'),

  /// +10% damage per other weapon sharing its element.
  gauntlet('vida_guante_helado'),

  /// Mirror and Guard: one more shield; sent-back shots hit twice as
  /// hard and the shove chills.
  aegis('martillo_escudo'),

  /// One more weapon slot.
  gear('vida_engranaje_oxidado'),

  /// Every weapon steals a little life; life steal is one rank higher.
  thirst('vida_hueso_chamuscado'),

  /// Under 30% life, the foes around stop for 3 s (once a minute).
  stillness('vida_estalactita_rota'),

  /// One more passive slot.
  hand('vida_manecilla_perdida');

  const Capstone(this.sprite);
  final String sprite;
}

/// How often an upgrade shows up (§ 13.23): rare and epic ones change
/// how the hero plays, not just a number.
enum Rarity { common, rare, epic }

/// Passive upgrades (§ 4.2). [sprite] is a `ui:` id.
enum PassiveKind {
  vitality('icon_attr_vit'),
  agility('icon_attr_agi'),
  might('icon_attr_fue'),
  spirit('icon_attr_esp'),
  reach('icon_attr_des'),
  magnet('icon_star'),
  armor('icon_defend'),
  growth('icon_up'),
  amount('icon_dual'),

  /// After the active ability, a few seconds of double damage.
  adrenaline('icon_attack', Rarity.rare),

  /// Every few kills a spark bursts where the foe fell.
  spark('icon_skill', Rarity.rare),

  /// Under half life: faster and harder hitting.
  lastStand('icon_heart', Rarity.epic),

  /// Shields that circle the hero and send foe shots back (§ 13.27).
  /// They never hit foes themselves.
  mirror('icon_diamond'),

  /// Shields that circle the hero and shove away whoever comes close
  /// (§ 13.27): melee foes can hardly reach it.
  guard('maza_escudo');

  const PassiveKind(this.sprite, [this.rarity = Rarity.common]);
  final String sprite;
  final Rarity rarity;

  static PassiveKind? byName(String n) {
    for (final p in values) {
      if (p.name == n) return p;
    }
    return null;
  }
}

/// Weapons fire on their own (§ 4.1). [sprite] is an `items:` id;
/// [partner] is the passive that, with the weapon at level 5, offers its
/// evolution; an evolved weapon also applies [evoElement] (§ 4.3).
enum WeaponKind {
  blade('espada', Element.fire, PassiveKind.might, Element.shock),
  staff('baculo', Element.frost, PassiveKind.spirit, Element.echo),
  axe('hacha', Element.shock, PassiveKind.reach, Element.fire),
  spear('lanza', Element.echo, PassiveKind.agility, Element.shock),
  tome('tomo', Element.echo, PassiveKind.magnet, Element.fire),
  daggers('dagas', Element.shock, PassiveKind.agility, Element.frost),
  hammer('martillo', Element.frost, PassiveKind.vitality, Element.shock),
  wand('varita', Element.shock, PassiveKind.spirit, Element.fire),
  shield('escudo', Element.fire, PassiveKind.vitality, Element.frost),
  anchor('ancla', Element.echo, PassiveKind.reach, Element.frost),
  crossbow('ballesta', Element.frost, PassiveKind.might, Element.echo),
  prism('prisma', Element.none, PassiveKind.magnet, Element.echo),
  mine('cristal', Element.fire, PassiveKind.reach, Element.shock),
  rifle('rifle', Element.shock, PassiveKind.reach, Element.fire),
  bomb('vida_mine_bomb', Element.fire, PassiveKind.amount, Element.shock),
  shard('fragmento', Element.echo, PassiveKind.growth, Element.frost),
  riposte('espada_escudo', Element.frost, PassiveKind.armor, Element.shock),
  rod('vida_decor_lightning_rod', Element.shock, PassiveKind.spirit,
      Element.echo),
  vortex('vida_camp_orb', Element.frost, PassiveKind.magnet, Element.echo),

  /// Signature of the necromancer: minions that fight for it.
  minions('esqueleto', Element.echo, PassiveKind.spirit,
      Element.frost),

  /// Signature of the engineer: turrets planted where it stands.
  turret('vida_gear_forja_martillo', Element.shock, PassiveKind.reach,
      Element.fire),

  // § 13.29: weapons made to work with the others.
  /// Slows every foe around; those it slows take +20% from everything.
  hourglass('vida_arena_reloj', Element.frost, PassiveKind.growth,
      Element.echo),

  /// Lashes both sides and pulls the foes in.
  whip('vida_mat_fibra', Element.shock, PassiveKind.agility, Element.fire),

  /// Sweeps around; grows with the run's kills, +30% on foes with a status.
  scythe('vida_azada_eco', Element.echo, PassiveKind.might, Element.fire),

  /// Swings out and back; sets off the statuses of the foes it hits.
  pendulum('vida_rare_amber', Element.fire, PassiveKind.amount, Element.frost),

  // § 13.30: twenty-five weapons built from one table, each with a
  // synergy (see [WeaponSpec]).
  sabre('vida_gear_hundido_sable', Element.frost, PassiveKind.might, Element.shock,
      spec: WeaponSpec(WeaponStyle.slash, WeaponSynergy.vs, synEl: Element.shock, cd0: 1.2, cdStep: 0.08, dmg0: 16.0, dmgStep: 6.0, nEvery: 4, size: 78.0)),
  longbow('vida_gear_vivo_arco', Element.fire, PassiveKind.agility, Element.echo,
      spec: WeaponSpec(WeaponStyle.missile, WeaponSynergy.execute, cd0: 1.5, cdStep: 0.09, dmg0: 15.0, dmgStep: 6.0, nEvery: 3, size: 8.0, speed: 520.0, life: 1.4, pierce: 3)),
  kunai('vida_gear_forja_dagas', Element.shock, PassiveKind.agility, Element.frost,
      spec: WeaponSpec(WeaponStyle.missile, WeaponSynergy.vs, synEl: Element.frost, cd0: 0.9, cdStep: 0.05, dmg0: 8.0, dmgStep: 3.5, n0: 2, nEvery: 2, size: 6.0, speed: 480.0, life: 0.9)),
  greataxe('vida_gear_forja_hacha', Element.fire, PassiveKind.might, Element.frost,
      spec: WeaponSpec(WeaponStyle.lob, WeaponSynergy.vs, synEl: Element.frost, cd0: 2.2, cdStep: 0.12, dmg0: 26.0, dmgStep: 10.0, nEvery: 3, size: 60.0, life: 1.0)),
  musket('vida_gear_forja_rifle', Element.shock, PassiveKind.adrenaline, Element.fire,
      spec: WeaponSpec(WeaponStyle.missile, WeaponSynergy.execute, cd0: 2.6, cdStep: 0.15, dmg0: 40.0, dmgStep: 14.0, nEvery: 5, size: 7.0, speed: 760.0, life: 1.2, pierce: 1)),
  repeater('vida_gear_hundido_ballesta', Element.frost, PassiveKind.amount, Element.echo,
      spec: WeaponSpec(WeaponStyle.missile, WeaponSynergy.marked, cd0: 1.4, cdStep: 0.08, dmg0: 9.0, dmgStep: 4.0, n0: 3, nEvery: 3, size: 6.0, speed: 560.0, life: 1.0)),
  grimoire('vida_gear_hundido_tomo', Element.echo, PassiveKind.spirit, Element.shock,
      spec: WeaponSpec(WeaponStyle.zone, WeaponSynergy.spread, cd0: 3.2, cdStep: 0.15, dmg0: 7.0, dmgStep: 3.0, nEvery: 4, size: 70.0, life: 3.0)),
  lifetome('vida_gear_vivo_tomo', Element.echo, PassiveKind.vitality, Element.frost,
      spec: WeaponSpec(WeaponStyle.pulse, WeaponSynergy.heal, cd0: 2.4, cdStep: 0.12, dmg0: 10.0, dmgStep: 4.0, size: 85.0)),
  thornstaff('vida_gear_vivo_baston', Element.frost, PassiveKind.growth, Element.echo,
      spec: WeaponSpec(WeaponStyle.zone, WeaponSynergy.sand, cd0: 3.0, cdStep: 0.15, dmg0: 5.0, dmgStep: 2.5, nEvery: 4, size: 75.0, life: 3.5)),
  lance('vida_gear_vivo_lanza', Element.echo, PassiveKind.reach, Element.fire,
      spec: WeaponSpec(WeaponStyle.slash, WeaponSynergy.vs, synEl: Element.fire, cd0: 1.5, cdStep: 0.09, dmg0: 18.0, dmgStep: 7.0, size: 110.0)),
  warhammer('vida_gear_vivo_martillo_escudo', Element.shock, PassiveKind.lastStand, Element.frost,
      spec: WeaponSpec(WeaponStyle.pulse, WeaponSynergy.vs, synEl: Element.frost, cd0: 2.6, cdStep: 0.14, dmg0: 28.0, dmgStep: 11.0, size: 70.0)),
  mace('vida_gear_vivo_maza_escudo', Element.fire, PassiveKind.guard, Element.shock,
      spec: WeaponSpec(WeaponStyle.slash, WeaponSynergy.execute, cd0: 1.6, cdStep: 0.1, dmg0: 20.0, dmgStep: 8.0, n0: 2, size: 70.0)),
  lamp('vida_decor_lamp', Element.fire, PassiveKind.spirit, Element.echo,
      spec: WeaponSpec(WeaponStyle.zone, WeaponSynergy.spread, cd0: 3.4, cdStep: 0.15, dmg0: 6.0, dmgStep: 3.0, nEvery: 4, size: 65.0, life: 3.0)),
  relic('vida_decor_relic_lamp', Element.echo, PassiveKind.mirror, Element.fire,
      spec: WeaponSpec(WeaponStyle.missile, WeaponSynergy.marked, cd0: 1.3, cdStep: 0.07, dmg0: 11.0, dmgStep: 4.5, nEvery: 3, size: 7.0, speed: 300.0, life: 1.8, homing: true)),
  lantern('vida_raft_lantern', Element.frost, PassiveKind.growth, Element.shock,
      spec: WeaponSpec(WeaponStyle.pulse, WeaponSynergy.sand, cd0: 3.0, cdStep: 0.14, dmg0: 6.0, dmgStep: 3.0, size: 100.0)),
  emberpick('vida_pick_ember', Element.fire, PassiveKind.might, Element.shock,
      spec: WeaponSpec(WeaponStyle.lob, WeaponSynergy.spread, cd0: 2.0, cdStep: 0.1, dmg0: 18.0, dmgStep: 7.0, nEvery: 3, size: 52.0, life: 0.9)),
  frostpick('vida_pick_frost', Element.frost, PassiveKind.vitality, Element.fire,
      spec: WeaponSpec(WeaponStyle.lob, WeaponSynergy.spread, cd0: 2.0, cdStep: 0.1, dmg0: 16.0, dmgStep: 6.0, nEvery: 3, size: 52.0, life: 0.9)),
  cog('vida_rare_cog', Element.shock, PassiveKind.reach, Element.echo,
      spec: WeaponSpec(WeaponStyle.missile, WeaponSynergy.vs, synEl: Element.echo, cd0: 1.6, cdStep: 0.08, dmg0: 12.0, dmgStep: 5.0, nEvery: 3, size: 9.0, speed: 360.0, life: 2.2, pierce: 6)),
  rime('vida_rare_rime', Element.frost, PassiveKind.spirit, Element.fire,
      spec: WeaponSpec(WeaponStyle.missile, WeaponSynergy.vs, synEl: Element.fire, cd0: 1.1, cdStep: 0.06, dmg0: 9.0, dmgStep: 4.0, n0: 3, nEvery: 3, size: 6.0, speed: 440.0, life: 0.8)),
  dawnsand('vida_rare_sand', Element.echo, PassiveKind.growth, Element.frost,
      spec: WeaponSpec(WeaponStyle.zone, WeaponSynergy.sand, cd0: 3.6, cdStep: 0.15, dmg0: 6.0, dmgStep: 3.0, nEvery: 4, size: 80.0, life: 3.5)),
  chili('vida_cosecha_chile_volcan', Element.fire, PassiveKind.amount, Element.shock,
      spec: WeaponSpec(WeaponStyle.lob, WeaponSynergy.vs, synEl: Element.shock, cd0: 2.4, cdStep: 0.12, dmg0: 24.0, dmgStep: 9.0, nEvery: 3, size: 70.0, life: 1.0)),
  echoflower('vida_cosecha_flor_eco', Element.echo, PassiveKind.magnet, Element.shock,
      spec: WeaponSpec(WeaponStyle.pulse, WeaponSynergy.spread, cd0: 2.8, cdStep: 0.13, dmg0: 9.0, dmgStep: 4.0, size: 90.0)),
  drill('vida_drill_echo', Element.echo, PassiveKind.might, Element.fire,
      spec: WeaponSpec(WeaponStyle.missile, WeaponSynergy.execute, cd0: 2.2, cdStep: 0.11, dmg0: 14.0, dmgStep: 6.0, nEvery: 4, size: 10.0, speed: 220.0, life: 2.4, pierce: 99)),
  oil('vida_vein_oil', Element.fire, PassiveKind.amount, Element.frost,
      spec: WeaponSpec(WeaponStyle.zone, WeaponSynergy.vs, synEl: Element.fire, cd0: 3.4, cdStep: 0.15, dmg0: 8.0, dmgStep: 3.5, nEvery: 4, size: 72.0, life: 3.0)),
  schematic('vida_schematic', Element.shock, PassiveKind.spark, Element.echo,
      spec: WeaponSpec(WeaponStyle.pulse, WeaponSynergy.spread, cd0: 2.6, cdStep: 0.12, dmg0: 10.0, dmgStep: 4.0, size: 85.0));

  /// Signature weapons (§ 13.23): only their hero has them, they are
  /// never offered to anyone else.
  bool get signature => this == minions || this == turret;

  /// How it fights, for its evolution forms (§ 13.37).
  WeaponFamily get family => switch (spec?.style) {
        WeaponStyle.missile => WeaponFamily.missile,
        WeaponStyle.lob => WeaponFamily.lob,
        WeaponStyle.zone => WeaponFamily.zone,
        WeaponStyle.pulse => WeaponFamily.pulse,
        WeaponStyle.slash => WeaponFamily.slash,
        null => switch (this) {
            staff || axe || spear || daggers || anchor || crossbow || shard ||
            pendulum =>
              WeaponFamily.missile,
            bomb || mine => WeaponFamily.lob,
            rod || vortex => WeaponFamily.zone,
            hammer || shield || hourglass || scythe => WeaponFamily.pulse,
            blade || whip => WeaponFamily.slash,
            _ => WeaponFamily.none,
          },
      };

  /// The cards its evolution offers (§ 13.37): its family's three forms,
  /// or the old axes for the weapons with no family.
  List<String> get evoChoices => family == WeaponFamily.none
      ? const ['dmg', 'spd', 'area']
      : [
          for (final f in EvoForm.values)
            if (f.family == family) f.name
        ];

  const WeaponKind(this.sprite, this.element, this.partner, this.evoElement,
      {this.spec});
  final String sprite;

  /// How a table-built weapon fires (§ 13.30); null for the hand-made.
  final WeaponSpec? spec;

  /// `none` = the prism, which cycles fire → frost → shock.
  final Element element;
  final PassiveKind partner;
  final Element evoElement;

  /// Weapons that fire projectiles (the Volley trait adds one more).
  bool get projectile => const {
        WeaponKind.staff,
        WeaponKind.axe,
        WeaponKind.spear,
        WeaponKind.daggers,
        WeaponKind.anchor,
        WeaponKind.crossbow,
        WeaponKind.bomb,
        WeaponKind.shard,
        WeaponKind.pendulum,
      }.contains(this) ||
      spec?.style == WeaponStyle.missile ||
      spec?.style == WeaponStyle.lob;

  static WeaponKind? byName(String n) {
    for (final w in values) {
      if (w.name == n) return w;
    }
    return null;
  }
}

/// How a table-built weapon fires (§ 13.30).
enum WeaponStyle {
  /// Shots at the nearest foes (or a fan ahead).
  missile,

  /// Thrown in an arc; bursts where it lands.
  lob,

  /// A patch on the ground that hurts whoever stands in it.
  zone,

  /// A ring around the hero.
  pulse,

  /// A cut ahead (and behind, with two or more).
  slash,
}

/// What a table-built weapon does with the others (§ 13.30).
enum WeaponSynergy {
  /// +35% to foes carrying [WeaponSpec.synEl].
  vs,

  /// +50% to foes under 30% of their life.
  execute,

  /// +25% to foes carrying any status.
  marked,

  /// Its element spreads to the foes around the one it hits.
  spread,

  /// Leaves sand: the foe takes +20% from everything for 3 s.
  sand,

  /// Every hit heals its hero a little.
  heal,
}

/// The numbers of a table-built weapon (§ 13.30), by level `l` (1..8).
class WeaponSpec {
  const WeaponSpec(this.style, this.synergy,
      {this.synEl = Element.none,
      required this.cd0,
      required this.cdStep,
      required this.dmg0,
      required this.dmgStep,
      this.n0 = 1,
      this.nEvery = 9,
      this.size = 8,
      this.speed = 0,
      this.life = 0,
      this.pierce = 0,
      this.homing = false});
  final WeaponStyle style;
  final WeaponSynergy synergy;
  final Element synEl;
  final double cd0, cdStep, dmg0, dmgStep;

  /// Shots (or cuts, zones) at level 1, and one more every [nEvery].
  final int n0, nEvery;

  /// Shot radius, burst/zone/pulse radius or cut reach, in px.
  final double size;
  final double speed, life;
  final int pierce;
  final bool homing;

  double cooldown(int l) {
    final c = cd0 - cdStep * l;
    return c < 0.25 ? 0.25 : c;
  }

  double damage(int l) => dmg0 + dmgStep * l;
  int count(int l) => n0 + (l - 1) ~/ nEvery;
}

/// The way a weapon fights, which decides the forms it can evolve into
/// (§ 13.37). [none] = weapons too much their own (orbs, chains, beams,
/// rails, the riposte and the signature ones): they keep the old axes.
enum WeaponFamily { missile, lob, zone, pulse, slash, none }

/// What an evolution turns a weapon into (§ 13.37): three per family,
/// each one a way of fighting, not a bigger number.
enum EvoForm {
  /// Shots: break in three on the first hit / go through everything,
  /// faster / jump from foe to foe.
  split(WeaponFamily.missile),
  lance(WeaponFamily.missile),
  bounce(WeaponFamily.missile),

  /// Bursts: scatter small bombs / leave a burning patch / shake the
  /// ground twice and throw the foes away.
  cluster(WeaponFamily.lob),
  crater(WeaponFamily.lob),
  quake(WeaponFamily.lob),

  /// Patches: walk with the hero / drag the foes to the middle / blow up
  /// when they end.
  follow(WeaponFamily.zone),
  whirl(WeaponFamily.zone),
  detonate(WeaponFamily.zone),

  /// Rings: shove everyone away / a second ring that pulls them back in /
  /// smaller and twice as often.
  push(WeaponFamily.pulse),
  implode(WeaponFamily.pulse),
  beat(WeaponFamily.pulse),

  /// Cuts: all around / the cut flies ahead / every third one is huge.
  spin(WeaponFamily.slash),
  wave(WeaponFamily.slash),
  combo(WeaponFamily.slash);

  const EvoForm(this.family);
  final WeaponFamily family;

  static EvoForm? byName(String? n) {
    for (final f in values) {
      if (f.name == n) return f;
    }
    return null;
  }
}

/// Permanent perks bought with essence between runs (§ 9). [sprite] is an
/// `items:` or `ui:` id.
enum MetaPerk {
  might('icon_attack', 5, 20),
  vitality('icon_heart', 5, 20),
  agility('icon_attr_agi', 5, 20),
  spirit('icon_attr_esp', 5, 25),
  magnet('icon_star', 3, 15),
  wisdom('tomo', 5, 30),
  greed('esencia', 5, 30),
  reroll('icon_skill', 3, 40),
  revival('pocion', 2, 120),
  arsenal('cofre', 1, 220),
  echoes('eco', 3, 60),
  elements('prisma', 4, 40),

  // § 13.27
  armor('icon_defend', 5, 25),
  reach('icon_attr_des', 5, 25),
  roots('cristal', 2, 300),
  linger('icon_delay', 3, 60),
  reserve('chest_gold', 2, 150),
  exile('icon_close', 2, 80),

  // § 13.28: ten in each subtab, most of them change how a run plays.
  burst('vida_mine_bomb', 3, 120),
  firstStrike('icon_instant', 3, 90),
  stance('vida_camp_dummy', 3, 90),
  barrier('vida_guardian_core', 3, 150),
  harvest('vida_cosecha_trigo_dorado', 3, 80),
  thorns('vida_cuerno_risco', 3, 70),
  secondWind('vida_comida_caldo_invierno', 3, 90),
  grace('vida_botas_viejas', 2, 120),
  kinship('vida_corazon', 2, 100),
  headstart('vida_mine_torch', 2, 200),
  insight('vida_camp_scrolls', 1, 900),
  bounty('vida_huevo_dorado', 2, 150);

  const MetaPerk(this.sprite, this.maxLevel, this.baseCost);
  final String sprite;
  final int maxLevel;
  final int baseCost;

  /// Altar subtab (§ 13.27): 0 power, 1 survival, 2 the run.
  int get tab => switch (this) {
        might ||
        agility ||
        spirit ||
        elements ||
        reach ||
        roots ||
        linger ||
        burst ||
        firstStrike ||
        stance =>
          0,
        vitality ||
        revival ||
        armor ||
        reserve ||
        barrier ||
        harvest ||
        thorns ||
        secondWind ||
        grace ||
        kinship =>
          1,
        _ => 2,
      };

  /// Essence the next level costs, from [current].
  int cost(int current) => baseCost * (current + 1) * (current + 1);

  static MetaPerk? byName(String n) {
    for (final p in values) {
      if (p.name == n) return p;
    }
    return null;
  }
}

/// An enemy: an existing `enemies:` sprite with survivor stats.
/// How a common foe fights (§ 13.21). Same sprites, new behaviour.
enum FoeRole {
  /// Walks straight at the nearest hero.
  walker,

  /// Fast, comes in groups that cut the way.
  pack,

  /// Keeps its distance and spits a slow, warned shot.
  shooter,

  /// Tough from the front, weak from behind.
  armored,

  /// Leaves a red circle that blows up a second after it dies.
  bomber,

  /// Calls minions and runs away.
  summoner,
}

/// What an elite brings besides more life (§ 13.21), shown by its aura.
enum EliteTrait { swift, shield, vampire, splitter }

/// A boss attack (§ 13.21). Every one is warned before it lands.
enum BossMove {
  /// Jumps; the landing spot glows red, then it falls on it.
  leap,

  /// Altars far apart: while one stands, the boss takes no damage.
  altars,

  /// Puddles that slowly chase the nearest hero and burn.
  pools,

  /// Marks a lane, waits, then rams along it.
  charge,

  /// A turning ring of shots with gaps to slip through.
  ring,

  /// A wave of elites around it.
  summon,

  /// For a while only one element hurts it.
  ward,
}

/// A boss's attacks (the third one comes at half life, or from the start
/// on Vigil II and up), the element it fears and the one it shrugs off.
class BossKit {
  const BossKit(this.moves, {required this.weak, required this.resist});
  final List<BossMove> moves;
  final Element weak, resist;
}

class FoeDef {
  const FoeDef(this.id,
      {required this.hp,
      required this.speed,
      required this.damage,
      required this.radius,
      required this.xp,
      this.boss = false,
      this.role = FoeRole.walker});
  final String id;

  /// How it fights (§ 13.21). Bosses use [SurvivorCatalog.bossKit].
  final FoeRole role;
  final double hp;
  final double speed;

  /// Contact damage per second.
  final double damage;
  final double radius;
  final int xp;
  final bool boss;
}

/// A map (§ 3.0): its vegetation theme, foes, bosses and final boss.
class MapDef {
  const MapDef(this.id,
      {required this.biome,
      required this.ground,
      required this.speck,
      required this.difficulty,
      required this.waves,
      required this.bosses,
      required this.finalBoss,
      this.treeClusters = 60});
  final String id;

  /// Theme id of `assets/sprites/vegetation_presets.yaml`.
  final String biome;
  final int ground;
  final int speck;
  final double difficulty;

  /// Minute → foes that start to appear.
  final Map<int, List<String>> waves;

  /// Second → boss.
  final Map<int, String> bosses;
  final String finalBoss;
  final int treeClusters;
}

/// The fusion of an evolved weapon's two elements (§ 13.23), as an id
/// for its text: steam, plasma, crystal, ember, pause, resonance, or
/// `pure_<element>` when both are the same.
String fusionId(Element a, Element b) {
  if (a == b) return 'pure_${a.name}';
  final p = {a, b};
  bool has(Element x, Element y) => p.contains(x) && p.contains(y);
  // § 13.39: the elements a fusion makes.
  if (has(Element.water, Element.shock)) return 'electrocute';
  if (has(Element.water, Element.frost)) return 'flash_freeze';
  if (has(Element.poison, Element.fire)) return 'toxic';
  if (!p.contains(Element.echo) && p.any((e) => !Element.base.contains(e))) {
    return 'coexist';
  }
  if (has(Element.fire, Element.frost)) return 'steam';
  if (has(Element.fire, Element.shock)) return 'plasma';
  if (has(Element.frost, Element.shock)) return 'crystal';
  if (has(Element.echo, Element.fire)) return 'ember';
  if (has(Element.echo, Element.frost)) return 'pause';
  return 'resonance';
}

abstract final class SurvivorCatalog {
  /// The final boss appears at this second; killing it wins (§ 2).
  static const runSeconds = 600.0;

  static const maxPlayers = 4;

  /// Every foe's life, bosses included, on top of time, party and level
  /// (raised to 2× after the first runs with friends: they fell too fast).
  static const foeLife = 2.0;

  /// Vigil levels above the normal one (§ 13.14): each adds +40% foe
  /// life, +20% contact damage, +12% spawns and +30% essence.
  static const maxTier = 5;

  /// Weapons go to [maxWeaponLevel], passives to [maxLevel] (§ 4.3).
  static const maxLevel = 5;
  static const maxWeaponLevel = 8;
  static const evoLevel = 9;
  /// Five weapons and four passives (§ 13.23): what is left out is what
  /// makes two builds different.
  static const maxWeapons = 5;

  // § 13.40: weapon fusion.
  /// Seconds between fusion offers.
  static const fusionEvery = 120.0;

  /// Lowest level a weapon must have to fuse.
  static const fusionLevel = 2;

  /// How much slower the partner fires inside a fused weapon.
  static const riderSlow = 1.6;

  /// Weapons that never fuse: they don't fire by themselves.
  static const unfusable = {WeaponKind.minions, WeaponKind.turret, WeaponKind.riposte};

  /// The element pair a fusion of [a] and [b] hits with (§ 13.40).
  /// The second is [Element.none] for a single element.
  static (Element, Element) fusedElements(Element a, Element b) {
    if (a == b) return (a, a);
    if (a == Element.none) return (b, Element.none);
    if (b == Element.none) return (a, Element.none);
    final pair = {a, b};
    bool both(Element x, Element y) => pair.containsAll([x, y]);
    if (both(Element.fire, Element.frost)) return (Element.water, Element.none);
    if (both(Element.fire, Element.echo)) return (Element.poison, Element.none);
    if (both(Element.shock, Element.echo)) return (Element.holy, Element.none);
    return (a, b);
  }

  /// The name of a fusion's mix, by its elements (`fusion.mix.<key>`).
  static String mixKey((Element, Element) e) => e.$2 == Element.none
      ? e.$1.name
      : e.$1 == e.$2
          ? 'pure_${e.$1.name}'
          : ([e.$1.name, e.$2.name]..sort()).join('_');

  /// Pair key of a fusion, base first (the lower catalog index).
  static (WeaponKind, WeaponKind) fusionPair(WeaponKind a, WeaponKind b) =>
      a.index <= b.index ? (a, b) : (b, a);

  /// Poison (§ 13.39): most stacks a foe carries.
  static const poisonCap = 5;

  /// Water (§ 13.39): how much soaked foes slow down (pure: more).
  static const wetSlow = 0.2, wetSlowPure = 0.35;

  /// Holy (§ 13.39): heal of a consecrated foe's death, its reach and how
  /// often each hero takes it.
  static const holyHeal = 1.0, holyReach = 140.0, holyEvery = 0.3;
  static const maxPassives = 4;

  /// Mirror and Guard (§ 13.27): shields per level, their orbits, how
  /// fast they turn (radians per second) and how hard the Guard shoves.
  static int shieldCount(int lv) => lv <= 0 ? 0 : 1 + (lv - 1) ~/ 2;
  static const mirrorOrbit = 46.0, guardOrbit = 32.0, shieldSpin = 2.6;
  static const guardShove = 300.0;

  /// How often a full hero's offer shows something new to swap in.
  static const swapChance = 0.35;

  /// Level where a weapon picks its element (§ 13.23).
  static const affinityLevel = 5;

  /// Options a hero can throw out for the rest of the run.
  static const banishes = 2;

  /// With everything maxed (§ 13.24): potions a hero can keep, how much
  /// of its life one heals, and the damage each overflow stack adds.
  static const maxPotions = 3;
  static const potionHeal = 0.4;
  static const surgeStep = 0.05;

  /// Life steal (§ 13.25), the fifth affinity: the weapon keeps its own
  /// element and each blow heals [leechPct] of the damage it dealt, at
  /// most [leechCapPct] of the hero's life per second. On the wire it is
  /// affinity index [leechAffinity], past every element.
  static const leechAffinity = 9;

  /// Thirst capstone (§ 13.27): what every blow steals, and how often
  /// Stillness can stop time.
  static const thirstPct = 0.02;
  /// Barrier (§ 13.28): seconds between blocked blows, by level.
  static double barrierEvery(int lv) => const [30.0, 30.0, 22.0, 15.0][lv.clamp(0, 3)];

  /// Seconds between life potions on the ground for one hero (more
  /// heroes, sooner); they heal like a kept one (§ 13.31).
  static const potionEvery = 50.0;

  /// Hero mastery (§ 13.33): experience a run gives the hero played,
  /// and the experience each level needs (level n: 100 × n more).
  static const maxMastery = 20;
  static int masteryXp(
          {required int kills,
          required double seconds,
          required int bosses,
          required bool victory}) =>
      kills ~/ 10 + seconds ~/ 10 + bosses * 20 + (victory ? 150 : 0);
  static int masteryLevel(int xp) {
    var lv = 0;
    while (lv < maxMastery && xp >= masteryTotal(lv + 1)) {
      lv++;
    }
    return lv;
  }

  /// Experience from zero to reach [lv].
  static int masteryTotal(int lv) => 50 * lv * (lv + 1);

  /// What the Marksman can start with; it aims it by hand (§ 13.33).
  static const marksmanWeapons = [
    WeaponKind.daggers,
    WeaponKind.longbow,
    WeaponKind.rifle,
  ];

  /// Hero rules (§ 13.33): Streak's stacks, Oath's reach (allies) and
  /// pull (foes).
  static const streakMax = 25;
  static const oathReach = 160.0;
  static const oathTaunt = 220.0;

  /// Part 2 (§ 13.34): Blood's grace and drain (of max life per
  /// second), Reaction's field, hand-placed mines and turrets, Souls.
  static const bloodGrace = 2.0;
  static const bloodDrain = 0.02;
  static const fieldRadius = 60.0;
  static const chargeCap = 3;
  static const placeReach = 320.0;
  static int soulsMax(bool more) => more ? 40 : 30;

  /// Soloist (§ 13.31): start weapon damage per empty weapon slot.
  static const loneEach = 0.15;

  /// Tree nodes that change the start weapon (§ 13.31).
  static const weaponNodes = [
    TreeNode.edge,
    TreeNode.sharpen,
    TreeNode.drill,
    TreeNode.tempo,
    TreeNode.heavy,
    TreeNode.swift,
    TreeNode.signature,
    TreeNode.lone,
    TreeNode.freeEvo,
  ];

  /// How far from their hero the minions go after a foe (§ 13.30).
  static const minionLeash = 140.0;

  /// Offers in a row without a needed partner passive before the next
  /// one brings it (§ 13.30).
  static const partnerPity = 3;

  static const stillEvery = 60.0;

  /// Affinity ranks (§ 13.26): an affinity is rank 1 when it is picked
  /// (weapon level 5) and gains one per weapon level up to the evolution
  /// (rank 5). Two weapons with the same affinity give both +1 rank,
  /// three or more +2, up to [maxRank].
  static const baseRanks = 5;
  static const maxRank = 7;
  static int affinityRank(int weaponLevel, int sameAffinity) {
    if (weaponLevel < affinityLevel) return 0;
    final base = (weaponLevel - affinityLevel + 1).clamp(1, baseRanks);
    final bonus = sameAffinity >= 3 ? 2 : (sameAffinity == 2 ? 1 : 0);
    return (base + bonus).clamp(1, maxRank);
  }

  /// Fire: burn per second, as a share of the blow that lit it.
  static double burnPct(int r) => 0.15 + 0.08 * (r - 1);

  /// Frost: how much it slows (0.45 without rank), the chance a blow
  /// freezes for [rankFreeze] s, and the cold per second (share of the
  /// blow, doubled while frozen).
  static double slowPct(int r) => r <= 0 ? 0.45 : 0.45 + 0.05 * (r - 1);
  static double freezePct(int r) => r <= 0 ? 0 : 0.10 * r;
  static double bitePct(int r) => 0.06 * r;
  static const rankFreeze = 1.0;

  /// Shock: extra damage the shocked foe takes (0.25 without rank).
  static double ampPct(int r) => r <= 0 ? 0.25 : 0.25 + 0.05 * (r - 1);

  /// Echo: the blow resounds at once for this share of its damage.
  static double resonPct(int r) => r <= 0 ? 0 : 0.10 + 0.08 * (r - 1);

  /// Life steal: heal per blow and the cap per second, by rank.
  static double leechPct(int r) => 0.03 + 0.0175 * (r.clamp(1, maxRank) - 1);
  static double leechCapPct(int r) =>
      0.015 + 0.00875 * (r.clamp(1, maxRank) - 1);

  /// Bounded square arena, in world pixels.
  static const arenaHalf = 1400.0;

  /// Every hero's own weapon (§ 13.35): it never shows up for another
  /// hero. The Marksman's choices (§ 13.33) stay open to all.
  static final signatureWeapons = {for (final h in heroes) h.weapon};

  /// Whether [w] belongs to another hero: not the one it starts with
  /// ([own]) nor its hero's ([base]).
  static bool othersSignature(WeaponKind w, WeaponKind own, WeaponKind base) =>
      w != own && w != base && (w.signature || signatureWeapons.contains(w));

  static const heroes = <HeroDef>[
    HeroDef('guerrero',
        maxHp: 130,
        speed: 105,
        weapon: WeaponKind.blade,
        trait: HeroTrait.fury,
        active: ActiveKind.dash,
        cost: 0),
    HeroDef('maga',
        maxHp: 90,
        speed: 112,
        weapon: WeaponKind.staff,
        trait: HeroTrait.affinity,
        active: ActiveKind.frostNova,
        cost: 60),
    HeroDef('paladin',
        maxHp: 150,
        speed: 98,
        weapon: WeaponKind.hammer,
        trait: HeroTrait.bulwark,
        active: ActiveKind.aegis,
        cost: 150),
    HeroDef('tirador',
        maxHp: 100,
        speed: 118,
        weapon: WeaponKind.daggers,
        trait: HeroTrait.volley,
        active: ActiveKind.roll,
        cost: 260),
    HeroDef('guerrero_berserker',
        maxHp: 140,
        speed: 108,
        weapon: WeaponKind.axe,
        trait: HeroTrait.bloodthirst,
        active: ActiveKind.frenzy,
        cost: 400),
    HeroDef('maga_cronomante',
        maxHp: 95,
        speed: 110,
        weapon: WeaponKind.tome,
        trait: HeroTrait.chrono,
        active: ActiveKind.rewind,
        cost: 550),
    HeroDef('maga_elementalista',
        maxHp: 90,
        speed: 112,
        weapon: WeaponKind.prism,
        trait: HeroTrait.elemental,
        active: ActiveKind.storm,
        cost: 700),
    HeroDef('tirador_trampero',
        maxHp: 105,
        speed: 114,
        weapon: WeaponKind.mine,
        trait: HeroTrait.trapper,
        active: ActiveKind.snare,
        cost: 850),
    HeroDef('maga_nigromante',
        maxHp: 115,
        speed: 108,
        weapon: WeaponKind.minions,
        trait: HeroTrait.necromancy,
        active: ActiveKind.horde,
        cost: 900),
    HeroDef('tirador_francotirador',
        maxHp: 125,
        speed: 104,
        weapon: WeaponKind.turret,
        trait: HeroTrait.engineering,
        active: ActiveKind.overclock,
        cost: 900),
  ];

  static HeroDef hero(String id) =>
      heroes.firstWhere((h) => h.id == id, orElse: () => heroes.first);

  /// Index = wire id of the foe (`e` of the snapshot).
  static const foes = <FoeDef>[
    FoeDef('slime', hp: 12, speed: 40, damage: 6, radius: 9, xp: 1),
    FoeDef('bat', hp: 8, speed: 72, damage: 5, radius: 8, xp: 1),
    FoeDef('lobo', hp: 22, speed: 76, damage: 8, radius: 10, xp: 2, role: FoeRole.pack),
    FoeDef('esqueleto', hp: 36, speed: 46, damage: 10, radius: 10, xp: 2, role: FoeRole.shooter),
    FoeDef('arana', hp: 18, speed: 92, damage: 7, radius: 9, xp: 2, role: FoeRole.pack),
    FoeDef('ghost', hp: 30, speed: 56, damage: 9, radius: 10, xp: 2),
    FoeDef('necrofago', hp: 60, speed: 50, damage: 12, radius: 11, xp: 3, role: FoeRole.summoner),
    FoeDef('almaErrante', hp: 26, speed: 96, damage: 8, radius: 9, xp: 3, role: FoeRole.bomber),
    FoeDef('caballeroCaido', hp: 110, speed: 42, damage: 16, radius: 12, xp: 5, role: FoeRole.armored),
    FoeDef('salamandra', hp: 50, speed: 86, damage: 12, radius: 10, xp: 4, role: FoeRole.bomber),
    FoeDef('ecoSombra', hp: 70, speed: 80, damage: 14, radius: 10, xp: 5, role: FoeRole.summoner),
    FoeDef('golemMagma', hp: 180, speed: 38, damage: 20, radius: 14, xp: 8, role: FoeRole.armored),
    FoeDef('ojoAbismo', hp: 90, speed: 70, damage: 16, radius: 11, xp: 6, role: FoeRole.shooter),
    FoeDef('guardianReloj', hp: 55, speed: 52, damage: 12, radius: 11, xp: 3, role: FoeRole.armored),
    FoeDef('murcielagoHielo', hp: 16, speed: 90, damage: 7, radius: 8, xp: 2, role: FoeRole.pack),
    FoeDef('elementalEscarcha', hp: 45, speed: 50, damage: 11, radius: 11, xp: 3, role: FoeRole.shooter),
    FoeDef('cristalHielo', hp: 80, speed: 30, damage: 14, radius: 12, xp: 4, role: FoeRole.armored),
    FoeDef('vigilanteVacio', hp: 85, speed: 60, damage: 15, radius: 11, xp: 5, role: FoeRole.shooter),
    FoeDef('siervoEspectral', hp: 35, speed: 88, damage: 10, radius: 9, xp: 3, role: FoeRole.pack),
    // Bosses.
    FoeDef('reyLimo', hp: 1400, speed: 40, damage: 20, radius: 26, xp: 40, boss: true),
    FoeDef('matriarca', hp: 1900, speed: 50, damage: 22, radius: 24, xp: 50, boss: true),
    FoeDef('sierpe', hp: 2400, speed: 60, damage: 24, radius: 24, xp: 60, boss: true),
    FoeDef('golemReloj', hp: 2600, speed: 46, damage: 26, radius: 26, xp: 60, boss: true),
    FoeDef('caballeroHueco', hp: 2300, speed: 55, damage: 24, radius: 22, xp: 60, boss: true),
    FoeDef('hechicera', hp: 2800, speed: 50, damage: 26, radius: 22, xp: 70, boss: true),
    FoeDef('bestiaMagma', hp: 3200, speed: 52, damage: 28, radius: 26, xp: 80, boss: true),
    FoeDef('centinela', hp: 3600, speed: 44, damage: 30, radius: 28, xp: 80, boss: true),
    FoeDef('espectroCoronado', hp: 3400, speed: 60, damage: 28, radius: 24, xp: 80, boss: true),
    FoeDef('devorador', hp: 7000, speed: 54, damage: 32, radius: 30, xp: 150, boss: true),
    FoeDef('heraldoEras', hp: 9500, speed: 58, damage: 36, radius: 32, xp: 200, boss: true),
  ];

  /// Every boss's attacks and elements (§ 13.21).
  static const bossKits = <String, BossKit>{
    'reyLimo': BossKit([BossMove.leap, BossMove.pools, BossMove.summon],
        weak: Element.fire, resist: Element.frost),
    'matriarca': BossKit([BossMove.summon, BossMove.charge, BossMove.pools],
        weak: Element.fire, resist: Element.shock),
    'golemReloj': BossKit([BossMove.ring, BossMove.charge, BossMove.ward],
        weak: Element.shock, resist: Element.fire),
    'sierpe': BossKit([BossMove.charge, BossMove.pools, BossMove.ring],
        weak: Element.frost, resist: Element.fire),
    'caballeroHueco': BossKit([BossMove.charge, BossMove.leap, BossMove.summon],
        weak: Element.shock, resist: Element.frost),
    'hechicera': BossKit([BossMove.ring, BossMove.pools, BossMove.ward],
        weak: Element.echo, resist: Element.fire),
    'bestiaMagma': BossKit([BossMove.leap, BossMove.pools, BossMove.charge],
        weak: Element.frost, resist: Element.fire),
    'centinela': BossKit([BossMove.ring, BossMove.leap, BossMove.altars],
        weak: Element.shock, resist: Element.frost),
    'espectroCoronado': BossKit([BossMove.summon, BossMove.ring, BossMove.altars],
        weak: Element.fire, resist: Element.echo),
    'devorador': BossKit([BossMove.leap, BossMove.pools, BossMove.altars],
        weak: Element.echo, resist: Element.shock),
    'heraldoEras': BossKit([BossMove.ring, BossMove.ward, BossMove.altars],
        weak: Element.echo, resist: Element.frost),
  };

  static BossKit bossKit(String id) =>
      bossKits[id] ??
      const BossKit([BossMove.leap, BossMove.ring],
          weak: Element.none, resist: Element.none);

  /// Rules each Vigil level adds on top of the ones before (§ 13.21):
  /// I shooters come early, II bosses use their third attack at once,
  /// III elites bring two traits, IV boss puddles last twice as long,
  /// V every foe may leave a puddle when it dies.
  static const tierShootersEarly = 1,
      tierThirdMove = 2,
      tierTwoTraits = 3,
      tierLongPools = 4,
      tierDeathPools = 5;

  static int foeIndex(String id) => foes.indexWhere((f) => f.id == id);

  /// The five maps, unlocked in order by beating the previous final boss
  /// (§ 3.0).
  static const maps = <MapDef>[
    MapDef('forest',
        biome: 'bosque',
        ground: 0xFF1B2A22,
        speck: 0xFF2E4A36,
        difficulty: 1.0,
        waves: {
          0: ['slime', 'bat'],
          1: ['lobo'],
          2: ['arana', 'esqueleto'],
          3: ['ghost'],
          5: ['necrofago', 'almaErrante'],
          7: ['caballeroCaido'],
          8: ['ecoSombra'],
        },
        bosses: {120: 'reyLimo', 240: 'matriarca', 360: 'golemReloj', 480: 'sierpe'},
        finalBoss: 'devorador'),
    MapDef('ruins',
        biome: 'ruinas_ext',
        ground: 0xFF2A2620,
        speck: 0xFF4A4236,
        difficulty: 1.3,
        treeClusters: 45,
        waves: {
          0: ['esqueleto', 'bat'],
          1: ['ghost'],
          2: ['guardianReloj'],
          3: ['caballeroCaido'],
          4: ['necrofago'],
          6: ['ecoSombra'],
          8: ['vigilanteVacio'],
        },
        bosses: {120: 'caballeroHueco', 240: 'golemReloj', 360: 'hechicera', 480: 'centinela'},
        finalBoss: 'espectroCoronado'),
    MapDef('frost',
        biome: 'cavernas_ext',
        ground: 0xFF1E2A33,
        speck: 0xFF3A4E5E,
        difficulty: 1.6,
        waves: {
          0: ['murcielagoHielo', 'slime'],
          1: ['lobo'],
          2: ['elementalEscarcha'],
          3: ['arana'],
          4: ['cristalHielo'],
          6: ['ghost'],
          8: ['caballeroCaido'],
        },
        bosses: {120: 'matriarca', 240: 'sierpe', 360: 'caballeroHueco', 480: 'golemReloj'},
        finalBoss: 'centinela'),
    MapDef('ash',
        biome: 'grieta_ext',
        ground: 0xFF2E1D18,
        speck: 0xFF5A3424,
        difficulty: 1.9,
        treeClusters: 40,
        waves: {
          0: ['salamandra', 'bat'],
          1: ['necrofago'],
          2: ['golemMagma'],
          3: ['almaErrante'],
          5: ['caballeroCaido'],
          7: ['ecoSombra'],
        },
        bosses: {120: 'reyLimo', 240: 'bestiaMagma', 360: 'hechicera', 480: 'sierpe'},
        finalBoss: 'devorador'),
    MapDef('void',
        biome: 'abismo_ext',
        ground: 0xFF16121F,
        speck: 0xFF2E2440,
        difficulty: 2.3,
        waves: {
          0: ['almaErrante', 'siervoEspectral'],
          1: ['ecoSombra'],
          2: ['vigilanteVacio'],
          4: ['ojoAbismo'],
          6: ['caballeroCaido'],
          8: ['golemMagma'],
        },
        bosses: {120: 'espectroCoronado', 240: 'centinela', 360: 'hechicera', 480: 'devorador'},
        finalBoss: 'heraldoEras'),
  ];

  static int mapIndex(String id) {
    final i = maps.indexWhere((m) => m.id == id);
    return i < 0 ? 0 : i;
  }

  /// Foes alive at the same time, at most.
  static const maxFoes = 320;

  /// Echoes (§ 5): every [echoEvery] s (minus the Altar's perk) each
  /// standing hero leaves one that replays its last [echoWindow] s.
  static const echoEvery = 60.0;
  static const echoWindow = 60.0;
  static const echoDamage = 0.5;
  static const echoSample = 0.2;
  static const maxEchoesPerPlayer = 3;

  /// Standing next to a fallen ally this long revives it (§ 6).
  static const reviveSeconds = 3.0;

  /// A foe suffers at most one combo in this many seconds (§ 4.4).
  static const comboCooldown = 0.5;

  /// Seconds after which a boss forgets one of its recent freezes.
  static const bossFreezeDecay = 4.0;

  /// Distance and seconds of a dash or a roll (§ 1.1). Same reach as the
  /// old instant jump, but crossed in a blink the eye can follow.
  static (double, double) dashTravel(ActiveKind kind) =>
      kind == ActiveKind.roll ? (150, 0.2) : (130, 0.16);
  static const reviveRange = 42.0;

  /// Elemental status length, in seconds (§ 4.4).
  static const statusSeconds = 3.0;

  /// Sieges: a ring of foes closes in at these seconds (§ 3.5).
  static const sieges = [180, 300, 420, 540];

  /// When the run events start (§ 13.10), between bosses and sieges.
  static const eventTimes = [90.0, 150, 270, 330, 450, 510, 570];

  /// XP needed to go from [level] to the next one, for [players] heroes.
  static int xpToNext(int level, int players) =>
      ((5 + level * 7 + level * level * 0.35) * (1 + 0.5 * (players - 1)))
          .round();

  /// Essence earned by one run (§ 9), before the Greed perk.
  static int essenceFor(
          {required int kills,
          required double seconds,
          required int bosses,
          required bool victory,
          int map = 0}) =>
      ((kills ~/ 4 +
                  (seconds / 60 * 10).floor() +
                  bosses * 50 +
                  (victory ? 200 : 0)) *
              (1 + 0.25 * map))
          .round();
}
