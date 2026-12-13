import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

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
  })  : perks = perks ?? {},
        heroes = {'guerrero', ...?heroes},
        beaten = {...?beaten};

  int essence;
  final Map<String, int> perks;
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

  bool owns(String hero) => heroes.contains(hero);

  bool canUnlock(String hero) =>
      !owns(hero) && essence >= SurvivorCatalog.hero(hero).cost;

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
      int map = 0}) {
    final base = SurvivorCatalog.essenceFor(
        kills: kills,
        seconds: seconds,
        bosses: bosses,
        victory: victory,
        map: map);
    final gain = (base * (1 + 0.15 * perk(MetaPerk.greed))).round();
    essence += gain;
    runs++;
    if (victory) {
      wins++;
      beaten.add(SurvivorCatalog.maps[map.clamp(0, SurvivorCatalog.maps.length - 1)].id);
    }
    bestSeconds = math.max(bestSeconds, seconds);
    bestKills = math.max(bestKills, kills);
    return gain;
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
    );
    save.heroId = save.owns(hero) ? hero : 'guerrero';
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
