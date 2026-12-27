import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../engine/survivor_achievements.dart';
import '../engine/survivor_catalog.dart';

/// Meta progression kept between runs (§ 9): essence, permanent perks,
/// unlocked heroes, beaten maps and records. One JSON file in the game's
/// own data folder.
class SurvivorSave {
  SurvivorSave({
    this.essence = 0,
    Map<String, int>? perks,
    this.bestSeconds = 0,
    this.bestKills = 0,
    this.runs = 0,
    this.wins = 0,
    this.name = '',
    this.heroId = 'guerrero',
    this.mapId = 'forest',
    Set<String>? heroes,
    Set<String>? beaten,
    Map<String, int>? stats,
    Set<String>? done,
    Map<String, int>? tiers,
    this.tier = 0,
    Map<String, Set<String>>? tree,
    Map<String, String>? actives,
    Map<String, Set<String>>? off,
    Map<String, Map<String, int>>? ranks,
    Map<String, int>? mastery,
    Map<String, String>? startWeapon,
    Set<String>? recipes,
  })  : perks = perks ?? {},
        recipes = {...?recipes},
        startWeapon = startWeapon ?? {},
        mastery = mastery ?? {},
        ranks = ranks ?? {},
        tree = tree ?? {},
        actives = actives ?? {},
        off = off ?? {},
        heroes = {'guerrero', ...?heroes},
        beaten = {...?beaten},
        stats = stats ?? {},
        done = {...?done},
        tiers = tiers ?? {};

  int essence;
  final Map<String, int> perks;

  /// Skill tree nodes bought per hero, and the ability each one has on
  /// SPACE when it is not its own (§ 13.27).
  final Map<String, Set<String>> tree;
  final Map<String, String> actives;

  /// Bought options of a choice row that are switched off (§ 13.28).
  final Map<String, Set<String>> off;

  /// The weapon a hero that may choose starts with (Marksman, § 13.33).
  final Map<String, String> startWeapon;

  /// Weapon fusions made at least once (§ 13.40), `base+partner`.
  final Set<String> recipes;

  /// The key of a fusion in [recipes].
  static String recipeKey(WeaponKind a, WeaponKind b) {
    final (x, y) = SurvivorCatalog.fusionPair(a, b);
    return '${x.name}+${y.name}';
  }

  /// The weapon [hero] goes out with.
  WeaponKind weaponOf(String hero) {
    final h = SurvivorCatalog.hero(hero);
    if (h.trait != HeroTrait.volley) return h.weapon;
    return SurvivorCatalog.marksmanWeapons
            .where((w) => w.name == startWeapon[hero])
            .firstOrNull ??
        h.weapon;
  }

  /// Mastery experience per hero (§ 13.33).
  final Map<String, int> mastery;
  int masteryXp(String hero) => mastery[hero] ?? 0;
  int masteryLevel(String hero) =>
      SurvivorCatalog.masteryLevel(masteryXp(hero));

  /// Mastery the last run gave: hero, experience, level before.
  (String, int, int)? lastMastery;

  /// Ranks of minor tree nodes past the first, per hero (§ 13.31).
  final Map<String, Map<String, int>> ranks;

  /// Ranks [hero] has in [n]: 0 or 1 for a major node.
  int nodeRank(String hero, TreeNode n) => !hasNode(hero, n)
      ? 0
      : n.minor
          ? (ranks[hero]?[n.name] ?? 1).clamp(1, n.maxRank)
          : 1;
  double bestSeconds;
  int bestKills;
  int runs;
  int wins;
  String name;
  String heroId;
  String mapId;

  /// Unlocked heroes.
  final Set<String> heroes;

  /// Maps whose final boss fell.
  final Set<String> beaten;

  /// Lifetime counters (Stat.*) and achievements done (§ 13.13).
  final Map<String, int> stats;
  final Set<String> done;

  /// Achievements finished by the last recorded run.
  List<Achievement> lastAchieved = const [];

  /// Highest vigil level won per map id (§ 13.14).
  final Map<String, int> tiers;

  /// The vigil level picked for the next run.
  int tier;

  int stat(String k) => stats[k] ?? 0;

  bool achieved(Achievement a) => done.contains(a.id);

  /// Weapons this player can be offered: all but the ones whose
  /// achievement is still pending.
  Set<String> get lockedWeapons => {
        for (final a in Achievements.all)
          if ((a.reward == RewardKind.weapon || a.reward == RewardKind.passive) &&
              !achieved(a))
            a.value
      };

  /// A hero that needs an achievement can't be bought before it.
  bool heroGated(String hero) {
    final a = Achievements.forHero(hero);
    return a != null && !achieved(a);
  }

  /// Highest level open on map [i]: one above the best won.
  int maxTierOpen(int i) {
    final id = SurvivorCatalog.maps[i.clamp(0, SurvivorCatalog.maps.length - 1)].id;
    final won = tiers[id] ?? (beaten.contains(id) ? 0 : -1);
    return math.min(SurvivorCatalog.maxTier, won + 1);
  }

  bool owns(String hero) => heroes.contains(hero);

  bool canUnlock(String hero) =>
      !owns(hero) &&
      !heroGated(hero) &&
      essence >= SurvivorCatalog.hero(hero).cost;

  bool unlock(String hero) {
    if (!canUnlock(hero)) return false;
    essence -= SurvivorCatalog.hero(hero).cost;
    heroes.add(hero);
    heroId = hero;
    return true;
  }

  /// Map [i] opens when the previous one's final boss fell (§ 3.0).
  bool mapOpen(int i) =>
      i == 0 || (i > 0 && beaten.contains(SurvivorCatalog.maps[i - 1].id));

  int perk(MetaPerk p) => (perks[p.name] ?? 0).clamp(0, p.maxLevel);

  /// Whether [hero] owns tree node [n] (§ 13.27).
  bool hasNode(String hero, TreeNode n) => tree[hero]?.contains(n.name) ?? false;

  /// Owned and, on a choice row, the option switched on (§ 13.28).
  bool nodeOn(String hero, TreeNode n) =>
      hasNode(hero, n) && !(off[hero]?.contains(n.name) ?? false);

  /// Whether the row above [n] has something bought.
  bool nodeOpen(String hero, TreeNode n) =>
      n.needs.isEmpty || n.needs.any((m) => hasNode(hero, m));

  bool canBuyNode(String hero, TreeNode n) =>
      owns(hero) &&
      nodeRank(hero, n) < n.maxRank &&
      nodeOpen(hero, n) &&
      masteryLevel(hero) >= n.needMastery &&
      essence >= n.costAt(nodeRank(hero, n));

  bool buyNode(String hero, TreeNode n) {
    if (!canBuyNode(hero, n)) return false;
    final r = nodeRank(hero, n);
    essence -= n.costAt(r);
    (tree[hero] ??= {}).add(n.name);
    if (n.minor) {
      (ranks[hero] ??= {})[n.name] = r + 1;
    } else {
      pickNode(hero, n);
    }
    return true;
  }

  /// Switches a choice row to [n] (bought), the other option off.
  void pickNode(String hero, TreeNode n) {
    if (!hasNode(hero, n)) return;
    final o = off[hero] ??= {};
    o.remove(n.name);
    if (n.rival case final r?) o.add(r.name);
  }

  /// The ability [hero] goes out with: its own or one its tree opened.
  ActiveKind activeOf(String hero) {
    final h = SurvivorCatalog.hero(hero);
    final (a, b) = h.alternates;
    final want = actives[hero];
    if (want == a.name && hasNode(hero, TreeNode.altA)) return a;
    if (want == b.name && hasNode(hero, TreeNode.altB)) return b;
    return h.active;
  }

  /// What a run takes from the save: perks, the chosen hero's tree and
  /// its ability (§ 13.27).
  Map<String, int> runMeta() => {
        ...perks,
        for (final n in tree[heroId] ?? const <String>{})
          if (!(off[heroId]?.contains(n) ?? false))
            't:$n': switch (TreeNode.byName(n)) {
              final node? => nodeRank(heroId, node),
              _ => 1,
            },
        'act:${activeOf(heroId).name}': 1,
        if (weaponOf(heroId) != SurvivorCatalog.hero(heroId).weapon)
          'sw:${weaponOf(heroId).name}': 1,
      };

  bool canBuy(MetaPerk p) =>
      perk(p) < p.maxLevel && essence >= p.cost(perk(p));

  bool buy(MetaPerk p) {
    if (!canBuy(p)) return false;
    essence -= p.cost(perk(p));
    perks[p.name] = perk(p) + 1;
    return true;
  }

  /// Adds a finished run; returns the essence it gave.
  int recordRun(
      {required int kills,
      required double seconds,
      required int bosses,
      required bool victory,
      int map = 0,
      int tier = 0,
      int level = 0,
      int combos = 0,
      int revives = 0,
      int events = 0,
      int evolutions = 0}) {
    final base = SurvivorCatalog.essenceFor(
        kills: kills,
        seconds: seconds,
        bosses: bosses,
        victory: victory,
        map: map);
    var gain =
        (base * (1 + 0.15 * perk(MetaPerk.greed)) * (1 + 0.3 * tier)).round();
    runs++;
    // Mastery of the hero played (§ 13.33).
    final mx = SurvivorCatalog.masteryXp(
        kills: kills, seconds: seconds, bosses: bosses, victory: victory);
    lastMastery = (heroId, mx, masteryLevel(heroId));
    mastery[heroId] = masteryXp(heroId) + mx;
    final mi = map.clamp(0, SurvivorCatalog.maps.length - 1);
    final id = SurvivorCatalog.maps[mi].id;
    if (victory) {
      wins++;
      beaten.add(id);
      tiers[id] = math.max(tiers[id] ?? 0, tier);
    }
    bestSeconds = math.max(bestSeconds, seconds);
    bestKills = math.max(bestKills, kills);
    void add(String k, int n) => stats[k] = stat(k) + n;
    void best(String k, int n) => stats[k] = math.max(stat(k), n);
    add(Stat.kills, kills);
    add(Stat.bosses, bosses);
    add(Stat.combos, combos);
    add(Stat.revives, revives);
    add(Stat.events, events);
    add(Stat.evolutions, evolutions);
    add(Stat.runs, 1);
    if (victory) {
      add(Stat.wins, 1);
      best(Stat.bestTier, tier);
      if (mi == SurvivorCatalog.maps.length - 1) add(Stat.lastMapWins, 1);
    }
    best(Stat.bestLevel, level);
    best(Stat.bestKills, kills);
    final now = checkAchievements();
    for (final a in now) {
      if (a.reward == RewardKind.essence) gain += int.tryParse(a.value) ?? 0;
    }
    lastAchieved = now;
    essence += gain;
    return gain;
  }

  /// Marks every achievement whose counter got there; returns the new
  /// ones (their essence is added by the caller).
  List<Achievement> checkAchievements() {
    final now = <Achievement>[];
    for (final a in Achievements.all) {
      if (achieved(a) || stat(a.stat) < a.target) continue;
      done.add(a.id);
      now.add(a);
    }
    return now;
  }

  Map<String, Object?> toJson() => {
        'v': 2,
        'essence': essence,
        'perks': perks,
        'bestSeconds': bestSeconds,
        'bestKills': bestKills,
        'runs': runs,
        'wins': wins,
        'name': name,
        'hero': heroId,
        'map': mapId,
        'heroes': heroes.toList(),
        'beaten': beaten.toList(),
        'stats': stats,
        'done': done.toList(),
        'tiers': tiers,
        'tier': tier,
        'tree': {for (final e in tree.entries) e.key: e.value.toList()},
        'actives': actives,
        'off': {for (final e in off.entries) e.key: e.value.toList()},
        'ranks': ranks,
        'mastery': mastery,
        'startWeapon': startWeapon,
        'recipes': recipes.toList()..sort(),
      };

  factory SurvivorSave.fromJson(Map<String, Object?> j) {
    int i(Object? o) => o is num ? o.toInt() : 0;
    final perks = <String, int>{};
    final raw = j['perks'];
    if (raw is Map) {
      for (final e in raw.entries) {
        final p = MetaPerk.byName('${e.key}');
        if (p != null) perks[p.name] = i(e.value).clamp(0, p.maxLevel);
      }
    }
    Set<String> ids(Object? o, Iterable<String> valid) => {
          if (o is List)
            for (final h in o)
              if (valid.contains(h)) '$h',
        };
    final heroes =
        ids(j['heroes'], SurvivorCatalog.heroes.map((h) => h.id));
    final beaten = ids(j['beaten'], SurvivorCatalog.maps.map((m) => m.id));
    final hero = SurvivorCatalog.hero('${j['hero']}').id;
    Map<String, int> counts(Object? o) => {
          if (o is Map)
            for (final e in o.entries) '${e.key}': math.max(0, i(e.value)),
        };
    final stats = counts(j['stats']);
    // Saves from before the achievements: what the records already say.
    stats.putIfAbsent(Stat.runs, () => i(j['runs']));
    stats.putIfAbsent(Stat.wins, () => i(j['wins']));
    stats.putIfAbsent(Stat.bestKills, () => i(j['bestKills']));
    final save = SurvivorSave(
      heroes: heroes,
      beaten: beaten,
      essence: math.max(0, i(j['essence'])),
      perks: perks,
      bestSeconds: (j['bestSeconds'] as num?)?.toDouble() ?? 0,
      bestKills: i(j['bestKills']),
      runs: i(j['runs']),
      wins: i(j['wins']),
      name: j['name'] is String ? j['name'] as String : '',
      stats: stats,
      done: ids(j['done'], Achievements.all.map((a) => a.id)),
      tiers: {
        for (final e in counts(j['tiers']).entries)
          if (SurvivorCatalog.maps.any((m) => m.id == e.key))
            e.key: e.value.clamp(0, SurvivorCatalog.maxTier),
      },
      tier: i(j['tier']).clamp(0, SurvivorCatalog.maxTier),
      tree: {
        if (j['tree'] case final Map t)
          for (final e in t.entries)
            if (heroes.contains('${e.key}') || e.key == 'guerrero')
              '${e.key}': ids(e.value, TreeNode.values.map((n) => n.name)),
      },
      recipes: {
        if (j['recipes'] case final List l)
          for (final r in l)
            if ('$r'.split('+') case [final a, final b]
                when WeaponKind.byName(a) != null && WeaponKind.byName(b) != null)
              recipeKey(WeaponKind.byName(a)!, WeaponKind.byName(b)!),
      },
      startWeapon: {
        if (j['startWeapon'] case final Map m)
          for (final e in m.entries)
            if (SurvivorCatalog.marksmanWeapons.any((w) => w.name == '${e.value}'))
              '${e.key}': '${e.value}',
      },
      mastery: {
        if (j['mastery'] case final Map m)
          for (final e in m.entries)
            if (e.value is num) '${e.key}': (e.value as num).toInt(),
      },
      ranks: {
        if (j['ranks'] case final Map r)
          for (final e in r.entries)
            if (e.value is Map)
              '${e.key}': {
                for (final k in (e.value as Map).entries)
                  if (k.value is num && TreeNode.byName('${k.key}') != null)
                    '${k.key}': (k.value as num).toInt(),
              },
      },
      actives: {
        if (j['actives'] case final Map a)
          for (final e in a.entries)
            if (e.value is String &&
                ActiveKind.values.any((k) => k.name == e.value))
              '${e.key}': e.value as String,
      },
      off: {
        if (j['off'] case final Map t)
          for (final e in t.entries)
            '${e.key}': ids(e.value, TreeNode.values.map((n) => n.name)),
      },
    );
    // Saves from before mastery (§ 13.33): each hero gets the mastery
    // its bought nodes ask for, so nothing it owns stays out of reach.
    for (final e in save.tree.entries) {
      if (save.mastery.containsKey(e.key)) continue;
      var need = 0;
      for (final n in e.value) {
        need = math.max(need, TreeNode.byName(n)?.needMastery ?? 0);
      }
      if (need > 0) save.mastery[e.key] = SurvivorCatalog.masteryTotal(need);
    }
    save.heroId = save.owns(hero) ? hero : 'guerrero';
    // Goals reached before the achievements existed count at once.
    for (final a in save.checkAchievements()) {
      if (a.reward == RewardKind.essence) {
        save.essence += int.tryParse(a.value) ?? 0;
      }
    }
    final map = SurvivorCatalog.mapIndex('${j['map']}');
    save.mapId = save.mapOpen(map) ? SurvivorCatalog.maps[map].id : 'forest';
    return save;
  }
}

/// Reads and writes [SurvivorSave] in `%APPDATA%\EcosDelTiempo-Vigilia`
/// (or `$HOME/.ecos-vigilia`). A broken file starts a fresh save.
class SurvivorSaveStore {
  SurvivorSaveStore([Directory? dir]) : _dir = dir ?? _defaultDir();

  final Directory? _dir;

  /// The save folder (`null` = nowhere to write).
  Directory? get dir => _dir;

  static Directory? _defaultDir() {
    final env = Platform.environment;
    final appData = env['APPDATA'];
    if (appData != null) {
      return Directory('$appData${Platform.pathSeparator}EcosDelTiempo-Vigilia');
    }
    final home = env['HOME'];
    return home == null ? null : Directory('$home/.ecos-vigilia');
  }

  File? get _file => _dir == null
      ? null
      : File('${_dir.path}${Platform.pathSeparator}vigil_save.json');

  SurvivorSave load() {
    final f = _file;
    if (f == null || !f.existsSync()) return SurvivorSave();
    try {
      final j = jsonDecode(f.readAsStringSync());
      return j is Map<String, Object?> ? SurvivorSave.fromJson(j) : SurvivorSave();
    } on Object {
      return SurvivorSave();
    }
  }

  void save(SurvivorSave s) {
    final f = _file;
    if (f == null) return;
    try {
      f.parent.createSync(recursive: true);
      final tmp = File('${f.path}.tmp')..writeAsStringSync(jsonEncode(s.toJson()));
      tmp.renameSync(f.path);
    } on Object {
      // Can't write: the run still counts for this session.
    }
  }
}
