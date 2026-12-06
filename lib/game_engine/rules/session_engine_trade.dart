part of 'session_engine.dart';

// Trade events (docs/specs/trade_events.md): the daily roll, the
// announcements and the cozy ops that hit, reel and claim them.
// Host-authoritative; the rules live in TradeEventRules.

extension _TradeOp on _Op {
  TradeEventsState get _tev => s.town.trade;
  set _tev(TradeEventsState v) => s.town = s.town.copyWith(trade: v);

  static const _biomes = [kBosque, kRuinas, kCavernas, kGrieta, kAbismo];

  /// Biomes the world opened (by ore tier ≤ the open zone, at least one).
  List<String> get _openBiomes {
    final z = math.max(1, s.town.openZone);
    return [
      for (final b in _biomes)
        if ((kBiomeOres[b]?.tier ?? 99) <= z) b
    ];
  }

  int _best(int Function(PlayerProfile) f) =>
      humans.fold<int>(0, (a, p) => math.max(a, f(p.profile)));

  /// Rolls the new world day once (§ 1). Settles yesterday's contests.
  void tradeTick() {
    final sky = s.town.sky;
    if (!sky.started || sky.day == _tev.day || humans.isEmpty) return;
    _settleContests();
    _spoilPests();
    final raft = <String, (int, int)>{};
    final lakes = <String, (int, int)>{};
    for (final b in _openBiomes) {
      final lay = biomeLayout(b);
      if (lay == null || lay.lakes.isEmpty) continue;
      final (cx, cy, _, _) = lay.lakes.first.ellipse;
      lakes[b] = (cx.round(), cy.round());
      final docks = RaftRules.placeDocks(lay);
      if (docks.isNotEmpty) {
        final (lx, ly, _, _) = lay.lakes[docks.first.lake].ellipse;
        raft[b] = (lx.round(), ly.round());
      }
    }
    final top = _openBiomes.last;
    (String, String, int, int)? vein;
    final place = MiningRules.placeOf(top, 0);
    final lvl = MiningRules.level(place);
    if (lvl != null) {
      vein = (place, top, lvl.spawn.$1 + 2, lvl.spawn.$2);
    }
    final plots = s.town.plots;
    final before = _tev;
    _tev = TradeEventRules.rollDay(
        before,
        TradeRollContext(
            seed: sky.seed,
            day: sky.day,
            players: humans.length,
            fishLevel: _best(FishingRules.level),
            smithLevel: _best(SmithRules.level),
            farmLevel: _best(FarmingRules.level),
            raftLakes: raft,
            lakes: lakes,
            weather: (b) => WeatherRules.dayWeather(sky.seed, sky.day, b),
            vein: vein,
            readyPlots: [
              for (final e in plots.entries)
                if (FarmingRules.ripe(e.value)) e.key
            ],
            hasCrops: plots.values.any((p) => p.seed != null),
            cropPlots: [
              for (final e in plots.entries)
                if (e.value.seed != null) e.key
            ],
            animals: [
              for (final b in s.town.builds)
                for (final a in b.animals) a.species
            ]));
    for (final e in _tev.active) {
      _announce(e);
    }
  }

  void _announce(TradeEvent e) {
    final where = e.place.isEmpty ? 'el pueblo' : MiningRules.placeName(e.place);
    final text = switch (e.kind) {
      TradeEventKind.legend =>
        'Un eco legendario nada en el lago de $where: '
            '${kTradeLegends[e.id]?.name ?? e.id}. Hace falta una balsa.',
      TradeEventKind.vein =>
        'Una veta madre late en $where. ¡Todos a picar!',
      TradeEventKind.shoal => 'Un cardumen se arremolina en el lago de $where.',
      TradeEventKind.collapse =>
        'Se derrumbó una galería en $where: despejen el escombro antes '
            'de que termine el día.',
      TradeEventKind.giant => 'Una parcela de la huerta creció gigante.',
      TradeEventKind.pest => 'Una plaga del pasado ataca la huerta.',
      TradeEventKind.fair => 'Hoy es día de feria en el pueblo: concursos y '
          'encargos mejor pagados.',
      TradeEventKind.cross => 'Dos cultivos se cruzaron: hay una semilla '
          'híbrida para cada uno.',
      TradeEventKind.offspring => 'Nació una cría rara en la granja.',
    };
    say(text);
  }

  /// An uncleared pest at the end of its day spoils `pestLossFrac` of the
  /// yield of the plots around it (§ 9).
  void _spoilPests() {
    final e = _tev.of(TradeEventKind.pest);
    if (e == null || e.hp <= 0) return;
    final plots = s.town.plots;
    final hit = TradeEventRules.pestPlots(
        e, [for (final p in plots.entries) if (p.value.planted) p.key]);
    if (hit.isEmpty) return;
    final loss = TradeEventRules.t.d('pestLossFrac');
    s.town = s.town.copyWith(plots: {
      ...plots,
      for (final k in hit)
        k: plots[k]!.copyWith(
            blight: math.min(1.0, plots[k]!.blight + loss)),
    });
    say('La plaga no se limpió: ${hit.length} parcela(s) perdieron parte '
        'de su cosecha.');
  }

  /// Fair contests (§ 13): the winners of the day that ends.
  void _settleContests() {
    final prize = TradeEventRules.t.i('contestPrize');
    for (final c in _tev.contests.entries) {
      for (final p in humans.toList()) {
        if (p.profile.name != c.value.$1) continue;
        _profileChange(
            p,
            p.profile.copyWith(
                credits: p.profile.credits + prize,
                life: p.profile.life.addTrophy('contest:${c.key}')));
        say('${p.name} ganó el concurso de la feria (${c.key}): '
            '+$prize créditos.');
      }
    }
  }

  // ---------------- cozy ops ----------------

  bool tradeAction(SessionPlayer p, CozyAction a) {
    switch (a.op) {
      case CozyOp.tevReel:
        return _legendRound(p, true);
      case CozyOp.tevSlip:
        return _legendRound(p, false);
      case CozyOp.tevMine:
        return _poolHit(p, TradeEventKind.vein);
      case CozyOp.tevClear:
        return _poolHit(
            p,
            MiningRules.isMine(s.place)
                ? TradeEventKind.collapse
                : TradeEventKind.pest);
      case CozyOp.tevGeode:
        return _openGeode(p);
      case CozyOp.tevClaim:
        return _claim(p, TradeEventKind.values.asNameMap()[a.id]);
      case CozyOp.tevOrder:
        final i = int.tryParse(a.id ?? '');
        return i != null && _order(p, i);
      case CozyOp.tevBook:
        return _book(p, a.id);
      default:
        return false;
    }
  }

  /// Rate limit of the pooled hits: one per `minSwing` seconds.
  bool _rate(SessionPlayer p, String what) {
    final k = '${p.id}|$what';
    final last = e.tradeLastHit[k];
    if (last != null && s.time - last >= 0 && s.time - last < 0.25) {
      return false;
    }
    e.tradeLastHit[k] = s.time;
    return true;
  }

  /// A reel round of the legendary minigame (§ 2).
  bool _legendRound(SessionPlayer p, bool won) {
    final ev = _tev.of(TradeEventKind.legend);
    if (ev == null || ev.hp <= 0 || s.place != ev.place || !p.rafting) {
      return false;
    }
    final t = TradeEventRules.t;
    final cx = (ev.x + 0.5) * 16, cy = (ev.y + 0.5) * 16;
    if (WorldRules.distance(p.x, p.y, cx, cy) > t.d('legendReachTiles') * 16) {
      return false;
    }
    final frac = SkyRules.phase(s.town.sky);
    if (!TradeEventRules.legendBites(ev, frac)) return false;
    if (!_rate(p, 'legend')) return false;
    if (!won) {
      final (next, escaped) = TradeEventRules.slip(ev);
      if (escaped) {
        _tev = _tev.without(TradeEventKind.legend);
        say('${kTradeLegends[ev.id]?.name ?? 'El legendario'} se soltó y '
            'volvió a su era.');
      } else {
        _tev = _tev.withEvent(next);
      }
      return true;
    }
    final helpers = [
      for (final h in humans)
        if (h.id != p.id &&
            WorldRules.distance(h.x, h.y, cx, cy) <=
                t.d('legendHelpTiles') * 16)
          h.profile.name
    ]..sort();
    final (next, caught) = TradeEventRules.reel(
        ev, p.profile.name, FishingRules.level(p.profile), helpers);
    if (!caught) {
      _tev = _tev.withEvent(next);
      return true;
    }
    _tev = _tev.without(TradeEventKind.legend);
    final l = kTradeLegends[ev.id]!;
    final rewards = TradeEventRules.legendRewards(next, p.profile.name);
    for (final h in humans.toList()) {
      final r = rewards[h.profile.name];
      if (r == null) continue;
      var life = h.profile.life.copyWith(fishXp: h.profile.life.fishXp + r.$2);
      if (h.id == p.id) life = life.addTrophy(l.trophy);
      _profileChange(
          h, h.profile.copyWith(credits: h.profile.credits + r.$1, life: life),
          gain: true);
    }
    say('${p.name} pescó ${l.name}. Trofeo único y +${l.credits} créditos; '
        'los que ayudaron también cobran.');
    return true;
  }

  /// A hit on the mother vein, the rubble or the pests (§ 3, 6, 9).
  bool _poolHit(SessionPlayer p, TradeEventKind k) {
    final ev = _tev.of(k);
    if (ev == null || ev.hp <= 0) return false;
    final t = TradeEventRules.t;
    if (s.place != (k == TradeEventKind.pest ? null : ev.place)) return false;
    final cx = (ev.x + 0.5) * 16, cy = (ev.y + 0.5) * 16;
    if (WorldRules.distance(p.x, p.y, cx, cy) > 40) return false;
    if (!_rate(p, k.name)) return false;
    // Pests: the farm tool (hoe) and Farming; vein / rubble: the pick
    // and Smithing.
    final dmg = k == TradeEventKind.pest
        ? TradeEventRules.pestDamage(
            FarmingRules.hoeOf(p.profile).rarity.index,
            FarmingRules.level(p.profile))
        : TradeEventRules.veinDamage(
            10 * (MiningRules.tool(p.profile).tier + 1),
            SmithRules.level(p.profile));
    final (next, phases) = TradeEventRules.hit(ev, p.profile.name, dmg);
    _tev = _tev.withEvent(next);
    if (k == TradeEventKind.vein) {
      _tev = TradeEventRules.contest(
          _tev, 'vein', p.profile.name, next.contrib[p.profile.name] ?? 0);
    }
    if (phases > 0 && k == TradeEventKind.vein) {
      say(next.phase == 1
          ? 'La veta madre se agrieta: suelta gemas crónicas.'
          : 'El núcleo de la veta madre queda al descubierto.');
      _giveAll(next.contrib.keys, {kGemChrono: phases});
    }
    if (next.hp > 0) return true;
    switch (k) {
      case TradeEventKind.vein:
        final loot = TradeEventRules.veinLoot(next, s.town.sky.seed);
        for (final h in humans.toList()) {
          final l = loot[h.profile.name];
          if (l == null) continue;
          _give(h, l.$1, credits: l.$2);
        }
        say('¡La veta madre se partió! El botín se repartió por aporte.');
      case TradeEventKind.collapse:
        _giveAll(next.contrib.keys, TradeEventRules.collapseLoot(next));
        say('La galería quedó despejada: había rarezas en el escombro.');
      case TradeEventKind.pest:
        for (final h in humans.toList()) {
          if (!next.contrib.containsKey(h.profile.name)) continue;
          _give(h, const {}, credits: t.i('pestReward'));
        }
        say('La plaga se fue de la huerta.');
      default:
    }
    _tev = _tev.without(k);
    return true;
  }

  void _giveAll(Iterable<String> names, Map<String, int> items) {
    final set = names.toSet();
    for (final h in humans.toList()) {
      if (set.contains(h.profile.name)) _give(h, items);
    }
  }

  /// [items] (smithing materials) and [credits] for [p]; new event
  /// materials mark their collection page.
  void _give(SessionPlayer p, Map<String, int> items, {int credits = 0}) {
    var life = p.profile.life
        .addOres(items)
        .logOres(items, s.place ?? kPueblo, s.town.sky.day);
    for (final id in items.keys) {
      if (id == kGemChrono || id == kGeodeCore || id == kHybridSeed) {
        life = life.addTrophy('item:$id');
      }
    }
    _profileChange(
        p, p.profile.copyWith(credits: p.profile.credits + credits, life: life),
        gain: true);
  }

  /// Opens one geode (§ 7).
  bool _openGeode(SessionPlayer p) {
    if (p.profile.life.ore(kGeode) <= 0) return false;
    final n = _tev.geodes;
    final got = TradeEventRules.openGeode(s.town.sky.seed, n, _openBiomes.last);
    _tev = _tev.copyWith(geodes: n + 1);
    _give(p, {kGeode: -1, ...got});
    say('${p.name} abrió una geoda del eco.');
    return true;
  }

  /// Giant crop, crossbreed or rare offspring (§ 8, 11, 12).
  bool _claim(SessionPlayer p, TradeEventKind? k) {
    if (k == null || s.place != null) return false;
    final ev = _tev.of(k);
    if (ev == null) return false;
    final next = TradeEventRules.claim(ev, p.profile.name);
    if (next == null) return false;
    switch (k) {
      case TradeEventKind.giant:
        final plot = s.town.plots[ev.id];
        final crop = plot?.seed;
        if (crop == null) return false;
        final n = ev.got.isEmpty ? TradeEventRules.t.i('giantYield') : 1;
        final f = p.profile.life.farm
            .addCrop(cropKey(crop, CropQuality.values.last), n);
        _profileChange(p,
            p.profile.copyWith(life: p.profile.life.copyWith(farm: f)),
            gain: true);
        say('${p.name} cosechó del cultivo gigante (+$n).');
      case TradeEventKind.cross:
        _give(p, {kHybridSeed: 1});
        say('${p.name} guardó una semilla híbrida.');
      case TradeEventKind.offspring:
        final sp = kAnimals[ev.id];
        if (sp == null || sp.parts.isEmpty) return false;
        _give(p, {animalPartId(sp.id, sp.parts.first, 2): 1});
        say('${p.name} recibió una parte épica de la cría rara.');
      default:
        return false;
    }
    _tev = _tev.withEvent(next);
    return true;
  }

  /// Delivers mastery order [i] of today (§ 14).
  bool _order(SessionPlayer p, int i) {
    if (s.place != null) return false;
    final t = TradeEventRules.t;
    final need = t.i('orderMinLevel');
    final prof = p.profile;
    if (math.max(FishingRules.level(prof),
            math.max(SmithRules.level(prof), FarmingRules.level(prof))) <
        need) {
      return false;
    }
    final list = TradeEventRules.orders(
        s.town.sky.seed, s.town.sky.day, _openBiomes.last);
    if (i < 0 || i >= list.length) return false;
    final key = TradeEventRules.orderKey(i, prof.name);
    if (_tev.orders.contains(key)) return false;
    final o = list[i];
    final PlayerProfile next;
    if (kSmithMaterials.containsKey(o.item)) {
      if (prof.life.ore(o.item) < o.qty) return false;
      next = prof.copyWith(life: prof.life.addOres({o.item: -o.qty}));
    } else {
      if (prof.life.count(o.item) < o.qty) return false;
      next = prof.copyWith(life: prof.life.addFish(o.item, -o.qty));
    }
    _tev = _tev.copyWith(orders: {..._tev.orders, key});
    _profileChange(p, next.copyWith(credits: next.credits + o.credits));
    say('${p.name} entregó un encargo de maestría: +${o.credits} créditos.');
    return true;
  }

  /// Claims a complete collection book (§ 15).
  bool _book(SessionPlayer p, String? id) {
    if (id == null || !TradeEventRules.canClaimBook(p.profile.life.trophies, id)) {
      return false;
    }
    final cr = TradeEventRules.t.i('bookCredits');
    _profileChange(
        p,
        p.profile.copyWith(
            credits: p.profile.credits + cr,
            life: p.profile.life.addTrophy(TradeEventRules.bookKey(id))));
    say('${p.name} completó un libro de colección: +$cr créditos.');
    return true;
  }

  /// Fish caught: the fair contest and the shoal twin (§ 4, § 13).
  void tradeOnCatch(SessionPlayer p, FishCatch c) {
    _tev = TradeEventRules.contest(_tev, 'fish', p.profile.name, c.sizeCm);
    final twin = TradeEventRules.shoalTwin(
        _tev, s.place, (p.x / 16).floor(), (p.y / 16).floor());
    if (twin > 0 && _rand() < twin) {
      _profileChange(
          p, p.profile.copyWith(life: p.profile.life.addFish(c.species)),
          gain: true);
      say('${p.name} sacó otro ${c.def.name} del cardumen.');
    }
  }
}
