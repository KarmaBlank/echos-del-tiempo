part of 'session_engine.dart';

// Cozy life (docs/specs/cozy_life.md): tree search in the biome
// exteriors, raft decorations and compost. Host-authoritative.

extension _CozyOp on _Op {
  /// [p] finds the town light [id] (cozy_life.md § 2.0), once.
  void _findLight(SessionPlayer p, String id) {
    if (p.isCompanion) return;
    if (_profileChange(p, CozyRules.findLight(p.profile, id))) {
      say('${p.name} descubrió una luz nueva para el pueblo.');
    }
  }

  /// What a mine holds is gone for everyone: all in the level find it.
  void _findLightAll(String id) {
    for (final p in humans.toList()) {
      _findLight(p, id);
    }
  }

  /// Glowing shore plants cannot be picked: seeing one is enough. Looks
  /// once a second.
  void glowSeeTick(double dt) {
    if (s.place == null || s.time.floor() == (s.time - dt).floor()) return;
    BiomeLayout? lay;
    for (final p in humans.toList()) {
      if (CozyRules.lightFound(p.profile, 'glow_plant')) continue;
      lay ??= biomeLayout(s.place);
      if (lay == null) return;
      if (CozyRules.seesGlowPlant(lay, p.x, p.y)) _findLight(p, 'glow_plant');
    }
  }

  bool cozyAction(SessionPlayer p, CozyAction a) {
    if (s.mode != SessionMode.lobby || p.isCompanion) return false;
    switch (a.op) {
      case CozyOp.search:
        final x = a.x, y = a.y;
        return x != null && y != null && _search(p, x, y);
      case CozyOp.chop:
        final x = a.x, y = a.y;
        return x != null && y != null && _chop(p, x, y);
      case CozyOp.aprGift:
        // Ilda's apprentice hands today's potion (apprentices.md § 7.2).
        if ((s.place ?? kPueblo) != kPueblo ||
            a.id != ApprenticeHelpRules.ilda) {
          return false;
        }
        final got =
            ApprenticeHelpRules.takeGift(s.town, p.profile.name, p.profile);
        if (got == null) return false;
        s.town = got.$1;
        _profileChange(p, got.$2);
        say('${p.name} recibió un Éter del aprendiz de Ilda.');
        return true;
      case CozyOp.aprRescue:
        // Accompany a researching neighbour home from its biome camp
        // (apprentices.md § 9).
        final lay = biomeLayout(s.place);
        if (lay == null || lay.npc.id != a.id) return false;
        final at = NpcCampRules.state(lay.npc, s.time);
        if (WorldRules.distance(p.x, p.y, at.x, at.y) > 48) return false;
        final next = ApprenticeRules.rescue(s.town, lay.npc.id);
        if (next == null) return false;
        s.town = next;
        say('${p.name} acompaña a ${lay.npc.name} de vuelta al pueblo.');
        return true;
      case CozyOp.tevReel ||
            CozyOp.tevSlip ||
            CozyOp.tevMine ||
            CozyOp.tevClear ||
            CozyOp.tevGeode ||
            CozyOp.tevClaim ||
            CozyOp.tevOrder ||
            CozyOp.tevBook:
        return tradeAction(p, a);
      case CozyOp.aprDrill:
        // Kael's daily drill (apprentices.md § 10): a hit on the dummy.
        return _drillHit(p);
      case CozyOp.buyAxe:
        if ((s.place ?? kPueblo) != kPueblo) return false;
        final next = TreeRules.buyAxe(p.profile);
        if (next == null) return false;
        _profileChange(p, next);
        say('${p.name} compró un hacha.');
        return true;
      case CozyOp.raftDeco:
        final id = a.id;
        if (id == null) return false;
        final next = CozyRules.raftDeco(p.profile, id);
        if (next == null) return false;
        _profileChange(p, next);
        return true;
      case CozyOp.compost:
        final id = a.id;
        if (id == null) return false;
        final farm = CozyRules.compost(p.profile.life.farm, id,
            bonus: LifeTreeRules.farm(p.profile, LifeFx.compost));
        if (farm == null) return false;
        _profileChange(
            p, p.profile.copyWith(life: p.profile.life.copyWith(farm: farm)));
        say('${p.name} preparó abono.');
        return true;
    }
  }

  /// [p] hits Kael's practice dummy for today's drill (apprentices.md
  /// § 10): the host checks the town, the reach and the rate, rolls the
  /// crit and, when the drill is done, grants its XP.
  bool _drillHit(SessionPlayer p) {
    if (s.place != null) return false;
    final who = p.profile.name;
    final key = '$who:${s.town.sky.day}';
    final got = ApprenticeHelpRules.drillHit(s.town, who,
        dummy: ApprenticeHelpRules.dummyAt(s.town, s.town.sky.day),
        px: p.x,
        py: p.y,
        now: s.time,
        lastHit: e.drillLastHit[key],
        critChance: rules.derivedStats(p.profile).critChance);
    if (got == null) return false;
    e.drillLastHit
      ..removeWhere((k, _) => !k.endsWith(':${s.town.sky.day}'))
      ..[key] = s.time;
    s.town = got.town;
    if (!got.done) return true;
    final prof = p.profile;
    final need = prof.level < ProgressionRules.maxLevel
        ? ProgressionRules.xpNeed(prof.level)
        : prof.mastery < PlayerProfile.maxMastery
            ? ProgressionRules.masteryNeed(prof.mastery)
            : 0;
    final all = humans.toList();
    final avg = all.isEmpty
        ? 0.0
        : all.fold<int>(0, (a, h) => a + h.profile.level) / all.length;
    final xp = ApprenticeHelpRules.drillXp(prof, need, avg);
    say('${p.name} completó el entrenamiento del aprendiz de Kael'
        '${got.crit ? ' con un golpe crítico' : ''}: +$xp de experiencia.');
    grantCharXp(p, xp);
    return true;
  }

  /// Search the tree at ([x], [y]) of the exterior (cozy_life.md § 3):
  /// in reach, once per player per tree per day.
  bool _search(SessionPlayer p, int x, int y) {
    final lay = biomeLayout(s.place);
    if (lay == null) return false;
    final map = e.mapFor(s);
    if (x < 0 || y < 0 || x >= map.width || y >= map.height) return false;
    if (!CozyRules.searchable(map, lay.id, s.town.sky.day, x, y)) return false;
    if (WorldRules.distance(p.x, p.y, (x + 0.5) * 16, (y + 0.5) * 16) >
        _BiomeOp.forageReach + 4) {
      return false;
    }
    final who = p.profile.name;
    final key = CozyRules.searchKey(who, lay.id, x, y, s.town.sky.day);
    if (s.town.daily.containsKey(key)) return false;
    s.town = s.town.copyWith(daily: {...s.town.daily, key: 1});
    final lvl0 = FarmingRules.level(p.profile);
    final life = p.profile.life;
    var farm = life.farm;
    // What falls from the branches pops out as ground loot with the
    // short magnet (cozy_life.md § 3, loot.md § 4c).
    final found = <LootDrop>[];
    // profession_gear.md § 3.1: a rare weapon seed in the branches.
    if (_rand() < GearRules.t.d('seedSearchChance')) {
      final ws = GearRules.rollSeed(_rand);
      found.add(GoodsRules.wseed(ws));
      say('${p.name} encontró ${kWeaponSeedNames[ws]} en un árbol.');
    }
    switch (CozyRules.searchRoll(_rand())) {
      case SearchFind.nothing:
        say('${p.name} buscó en un árbol: nada esta vez.');
      case SearchFind.seed:
        final seed = _pickSeed(lay.seeds);
        if (seed != null) {
          found.add(GoodsRules.seed(seed, 1));
          say('${p.name} encontró ${kCrops[seed]!.seedName}.');
        }
      case SearchFind.mushroom:
        found.add(GoodsRules.crop(
            cropKey(CozyRules.mushroom, CropQuality.normal), 1));
        say('${p.name} encontró un hongo.');
      case SearchFind.nest:
        found.add(GoodsRules.bait(CozyRules.nestBait, CozyRules.nestBaits));
        say('${p.name} encontró un nido con lombrices.');
      case SearchFind.recipe:
        final r = CozyRules.newRecipe(farm.recipes, _rand());
        if (r == null) {
          found.add(GoodsRules.fert('abono', 1));
          say('${p.name} encontró una bolsa de abono.');
        } else {
          farm = farm.copyWith(recipes: {...farm.recipes, r});
          say('${p.name} encontró una receta de abono.');
        }
    }
    farm = farm.copyWith(xp: farm.xp + CozyRules.t.i('searchXp'));
    _profileChange(p, p.profile.copyWith(life: life.copyWith(farm: farm)),
        gain: true);
    _spill(p, found, (x + 0.5) * 16, (y + 0.5) * 16 + 8);
    final lvl1 = FarmingRules.level(p.profile);
    if (lvl1 > lvl0) say('${p.name} subió Granjero a nivel $lvl1.');
    return true;
  }

  /// Cut the loose tree or bush at ([x], [y]) (cozy_life.md § 3.1): gone
  /// for everyone, for good.
  bool _chop(SessionPlayer p, int x, int y) {
    final lay = biomeLayout(s.place);
    if (lay == null || !p.profile.life.farm.axe) return false;
    final what = TreeRules.choppable(s.town, lay, x, y);
    if (what == null) return false;
    final cx = (x + 0.5) * 16, cy = (y + 0.5) * 16;
    if (WorldRules.distance(p.x, p.y, cx, cy) > _BiomeOp.forageReach + 4) {
      return false;
    }
    s.town = TreeRules.fell(s.town, lay.id, x, y);
    final lvl0 = FarmingRules.level(p.profile);
    final life = p.profile.life;
    final farm =
        life.farm.copyWith(xp: life.farm.xp + TreeRules.t.i('chopXp'));
    _profileChange(p, p.profile.copyWith(life: life.copyWith(farm: farm)),
        gain: true);
    final n = TreeRules.seedsOf(what, _rand());
    if (n > 0) _spill(p, [GoodsRules.tseed(lay.id, n)], cx, cy);
    final lvl1 = FarmingRules.level(p.profile);
    if (lvl1 > lvl0) say('${p.name} subió Granjero a nivel $lvl1.');
    return true;
  }

  /// A solid town tree of [next] would stand on a player.
  bool _onTree(TownState next) {
    final solid = MapGenerator.fenceSolids(next)
        .difference(MapGenerator.fenceSolids(s.town));
    final (ox, oy) = next.origin;
    return (s.place ?? kPueblo) == kPueblo &&
        players.any((q) => solid.any((c) =>
            (q.x - (c.$1 + ox + 0.5) * 16).abs() < 16 &&
            (q.y - (c.$2 + oy + 0.5) * 16).abs() < 16 &&
            next.decor.any((d) =>
                (d.$2, d.$3) == c && TreeRules.treeBiome(d.$1) != null)));
  }

  String? _pickSeed(Map<String, double> pool) {
    if (pool.isEmpty) return null;
    final total = pool.values.fold(0.0, (a, b) => a + b);
    var r = _rand() * total;
    for (final e in pool.entries) {
      r -= e.value;
      if (r < 0) return e.key;
    }
    return pool.keys.first;
  }
}
