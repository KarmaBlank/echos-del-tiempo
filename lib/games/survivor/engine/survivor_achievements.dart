/// Achievements of Vigilia (survivor.md § 13.13): lifetime goals that
/// open weapons, heroes and essence. Pure data; [SurvivorSave] keeps the
/// counters and decides when one is done.
library;

/// Lifetime counters the achievements read. "best" ones keep the best
/// single run, the rest add up.
abstract final class Stat {
  static const kills = 'kills';
  static const bosses = 'bosses';
  static const combos = 'combos';
  static const revives = 'revives';
  static const events = 'events';
  static const wins = 'wins';
  static const runs = 'runs';
  static const evolutions = 'evolutions';
  static const bestLevel = 'best_level';
  static const bestKills = 'best_kills';

  /// Highest vigil level won (any map).
  static const bestTier = 'best_tier';

  /// Wins on the last map.
  static const lastMapWins = 'last_map_wins';

  static const best = {bestLevel, bestKills, bestTier};
}

/// What an achievement gives.
enum RewardKind { weapon, hero, essence, passive }

class Achievement {
  const Achievement(this.id, this.stat, this.target, this.reward, this.value,
      {this.sprite = 'icon_star'});
  final String id;
  final String stat;
  final int target;
  final RewardKind reward;

  /// Weapon name, hero id, essence amount or passive name.
  final String value;

  /// Icon of the goal.
  final String sprite;
}

abstract final class Achievements {
  static const all = [
    Achievement('slayer', Stat.kills, 1000, RewardKind.weapon, 'rifle',
        sprite: 'icon_attack'),
    Achievement('hunter', Stat.bosses, 8, RewardKind.weapon, 'bomb',
        sprite: 'icon_diamond'),
    Achievement('alchemist', Stat.combos, 150, RewardKind.weapon, 'shard',
        sprite: 'prisma'),
    Achievement('guardian', Stat.revives, 3, RewardKind.weapon, 'riposte',
        sprite: 'pocion'),
    Achievement('watcher', Stat.events, 5, RewardKind.weapon, 'rod',
        sprite: 'cristal'),
    Achievement('dawn', Stat.wins, 1, RewardKind.weapon, 'vortex',
        sprite: 'eco'),
    // § 13.29: four more weapons for those who opened the first six.
    Achievement('timekeeper', Stat.evolutions, 10, RewardKind.weapon,
        'hourglass', sprite: 'icon_delay'),
    Achievement('lasher', Stat.kills, 5000, RewardKind.weapon, 'whip',
        sprite: 'icon_attack'),
    Achievement('reaper', Stat.bestKills, 2500, RewardKind.weapon, 'scythe',
        sprite: 'icon_dual'),
    Achievement('tireless', Stat.runs, 25, RewardKind.weapon, 'pendulum',
        sprite: 'icon_heart'),
    // § 13.30: one seal for each table-built weapon, further along.
    Achievement('seal_sabre', Stat.kills, 2500, RewardKind.weapon, 'sabre',
        sprite: 'vida_gear_hundido_sable'),
    Achievement('seal_longbow', Stat.kills, 10000, RewardKind.weapon, 'longbow',
        sprite: 'vida_gear_vivo_arco'),
    Achievement('seal_kunai', Stat.kills, 20000, RewardKind.weapon, 'kunai',
        sprite: 'vida_gear_forja_dagas'),
    Achievement('seal_greataxe', Stat.kills, 40000, RewardKind.weapon, 'greataxe',
        sprite: 'vida_gear_forja_hacha'),
    Achievement('seal_musket', Stat.bosses, 20, RewardKind.weapon, 'musket',
        sprite: 'vida_gear_forja_rifle'),
    Achievement('seal_repeater', Stat.bosses, 40, RewardKind.weapon, 'repeater',
        sprite: 'vida_gear_hundido_ballesta'),
    Achievement('seal_grimoire', Stat.bosses, 80, RewardKind.weapon, 'grimoire',
        sprite: 'vida_gear_hundido_tomo'),
    Achievement('seal_lifetome', Stat.combos, 400, RewardKind.weapon, 'lifetome',
        sprite: 'vida_gear_vivo_tomo'),
    Achievement('seal_thornstaff', Stat.combos, 1000, RewardKind.weapon, 'thornstaff',
        sprite: 'vida_gear_vivo_baston'),
    Achievement('seal_lance', Stat.revives, 10, RewardKind.weapon, 'lance',
        sprite: 'vida_gear_vivo_lanza'),
    Achievement('seal_warhammer', Stat.revives, 25, RewardKind.weapon, 'warhammer',
        sprite: 'vida_gear_vivo_martillo_escudo'),
    Achievement('seal_mace', Stat.events, 15, RewardKind.weapon, 'mace',
        sprite: 'vida_gear_vivo_maza_escudo'),
    Achievement('seal_lamp', Stat.events, 30, RewardKind.weapon, 'lamp',
        sprite: 'vida_decor_lamp'),
    Achievement('seal_relic', Stat.wins, 6, RewardKind.weapon, 'relic',
        sprite: 'vida_decor_relic_lamp'),
    Achievement('seal_lantern', Stat.wins, 10, RewardKind.weapon, 'lantern',
        sprite: 'vida_raft_lantern'),
    Achievement('seal_emberpick', Stat.runs, 40, RewardKind.weapon, 'emberpick',
        sprite: 'vida_pick_ember'),
    Achievement('seal_frostpick', Stat.runs, 60, RewardKind.weapon, 'frostpick',
        sprite: 'vida_pick_frost'),
    Achievement('seal_cog', Stat.evolutions, 20, RewardKind.weapon, 'cog',
        sprite: 'vida_rare_cog'),
    Achievement('seal_rime', Stat.evolutions, 35, RewardKind.weapon, 'rime',
        sprite: 'vida_rare_rime'),
    Achievement('seal_dawnsand', Stat.bestLevel, 40, RewardKind.weapon, 'dawnsand',
        sprite: 'vida_rare_sand'),
    Achievement('seal_chili', Stat.bestLevel, 50, RewardKind.weapon, 'chili',
        sprite: 'vida_cosecha_chile_volcan'),
    Achievement('seal_echoflower', Stat.bestKills, 3500, RewardKind.weapon, 'echoflower',
        sprite: 'vida_cosecha_flor_eco'),
    Achievement('seal_drill', Stat.bestTier, 3, RewardKind.weapon, 'drill',
        sprite: 'vida_drill_echo'),
    Achievement('seal_oil', Stat.bestTier, 4, RewardKind.weapon, 'oil',
        sprite: 'vida_vein_oil'),
    Achievement('seal_schematic', Stat.lastMapWins, 3, RewardKind.weapon, 'schematic',
        sprite: 'vida_schematic'),
    Achievement('ascendant', Stat.bestLevel, 30, RewardKind.hero,
        'maga_cronomante', sprite: 'icon_up'),
    Achievement('forger', Stat.evolutions, 3, RewardKind.hero,
        'maga_elementalista', sprite: 'icon_skill'),
    Achievement('veteran', Stat.bestTier, 2, RewardKind.hero,
        'tirador_trampero', sprite: 'icon_defend'),
    // Winning opens new things for the draw (§ 13.23).
    Achievement('dawn_rush', Stat.wins, 1, RewardKind.passive, 'adrenaline',
        sprite: 'icon_attack'),
    Achievement('necromancy', Stat.wins, 2, RewardKind.hero,
        'maga_nigromante', sprite: 'eco'),
    Achievement('spark_win', Stat.wins, 3, RewardKind.passive, 'spark',
        sprite: 'icon_skill'),
    Achievement('engineer', Stat.wins, 4, RewardKind.hero,
        'tirador_francotirador', sprite: 'cofre'),
    Achievement('last_stand', Stat.bestTier, 1, RewardKind.passive,
        'lastStand', sprite: 'icon_heart'),
    Achievement('regular', Stat.runs, 10, RewardKind.essence, '300',
        sprite: 'icon_heart'),
    Achievement('massacre', Stat.bestKills, 1500, RewardKind.essence, '400',
        sprite: 'icon_dual'),
    Achievement('abyss', Stat.lastMapWins, 1, RewardKind.essence, '800',
        sprite: 'icon_star'),
  ];

  /// Weapons that start locked: the reward of some achievement.
  static final lockedWeapons = {
    for (final a in all)
      if (a.reward == RewardKind.weapon || a.reward == RewardKind.passive)
        a.value
  };

  /// Heroes that need their achievement before they can be bought.
  static final lockedHeroes = {
    for (final a in all)
      if (a.reward == RewardKind.hero) a.value
  };

  static Achievement? forHero(String heroId) {
    for (final a in all) {
      if (a.reward == RewardKind.hero && a.value == heroId) return a;
    }
    return null;
  }

  static Achievement? forWeapon(String weapon) {
    for (final a in all) {
      if (a.reward == RewardKind.weapon && a.value == weapon) return a;
    }
    return null;
  }
}
