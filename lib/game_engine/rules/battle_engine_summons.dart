part of 'battle_engine.dart';

// Invocador v0.8.1 (docs/specs/summoner.md): invocaciones como aliados
// de la IA en la línea de tiempo (`BattleState.summons`). Vive aparte
// para no tocar el resto del motor: `battle_engine` solo llama a estos
// ganchos (turno, ataque enemigo, habilidades de apoyo, ULT del Libro
// de los Cuatro y el inicio del turno del invocador).

/// Marca (en `Combatant.once`) de los elementales del Portal: al
/// terminar detonan su elemento.
const kPortalMark = 'portal';

/// `TimedEffect.sourceId` del buff de daño de Coro de Ecos.
const kCoroEcosSource = 'coroEcos';

extension _SummonTurn on _Turn {
  Combatant? _ownerOf(Combatant s) =>
      [...state.party, if (state.isDuel) ...state.enemies]
          .where((p) => p.id == s.summonOwner)
          .firstOrNull;

  SummonDef _defOf(Combatant s) =>
      kSummons[SummonKind.values.byName(s.summonKind!)]!;

  Set<String> _ids(Combatant owner) => {...owner.mechanics, ...owner.keystones};

  double _smod(Combatant owner, SummonMod m) => SummonRules.mod(_ids(owner), m);

  List<Combatant> _summonsOf(Combatant owner) => [
        for (final s in state.summons)
          if (s.alive && s.summonOwner == owner.id) s,
      ];

  // ---------------- invocar ----------------

  /// Invoca [kind] para [owner]; si ya tiene el máximo, se va la más
  /// vieja. Devuelve la invocación.
  Combatant _summon(Combatant owner, SummonKind kind, {bool portal = false}) {
    final d = kSummons[kind]!;
    final ids = _ids(owner);
    final mine = _summonsOf(owner);
    final max = SummonRules.maxActive(ids);
    while (mine.length >= max) {
      final old = mine.removeAt(0);
      state.summons.remove(old);
      events.add(KnockedOutEvent(old.id));
      _notes.add(_l('summon_fades_max', {'a': old.name, 'n': max}));
    }
    final st = SummonRules.stats(d,
        magic: owner.magic,
        maxHp: owner.maxHp,
        speed: owner.speed,
        crit: owner.critChance,
        level: owner.build?.level ?? 1,
        defense: owner.defense,
        defensePercent: owner.defensePercent,
        build: owner.build,
        ids: ids);
    final hp = st.hp;
    var n = state.summons.length;
    String id() => 'sum_${owner.id}_${kind.name}_$n';
    while (state.byId(id()) != null) {
      n++;
    }
    final s = Combatant(
      id: id(),
      name: d.name,
      isPlayer: false,
      hp: hp,
      maxHp: hp,
      speed: st.speed,
      attack: st.attack,
      magic: st.attack,
      critChance: st.crit,
      defense: st.defense,
      defensePercent: st.defensePercent,
      summonOwner: owner.id,
      summonKind: kind.name,
      summonTurns: st.turns,
      once: {if (portal) kPortalMark},
    );
    s.nextTurn = state.clock + engine.interval(s) * 0.5;
    state.summons.add(s);
    assignCombatantTags(state);
    final ult = _smod(owner, SummonMod.invokeUlt);
    if (ult > 0) _bonusUlt(owner, ult);
    _summonSync(owner);
    return s;
  }

  /// Coro de Ecos: +daño propio por invocación activa.
  void _summonSync(Combatant owner) {
    final v = _smod(owner, SummonMod.danceDamage);
    owner.effects = [
      for (final fx in owner.effects)
        if (fx.sourceId != kCoroEcosSource) fx,
    ];
    final n = _summonsOf(owner).length;
    if (v <= 0 || n == 0) return;
    owner.effects = [
      ...owner.effects,
      TimedEffect(
          sourceId: kCoroEcosSource,
          stat: BuffStat.damage,
          value: v * n,
          turns: 99,
          ownerId: owner.id),
    ];
  }

  LogLine _summonText(Combatant s) => _l('summon_stats', {
        'a': s.name,
        'h': s.hp,
        'p': s.attack,
        'inf': s.summonTurns >= kSummonForever ? 'yes' : 'no',
        'n': s.summonTurns,
      });

  // ---------------- habilidades (gancho de `_useSkill`) ----------------

  /// Habilidades del Invocador. `false` si [tk] no es una.
  bool _summonSkill(Combatant p, SkillDef tk, List<Combatant> foes) {
    final kind = kSummonSkillKind[tk.id];
    if (kind != null) {
      final s = _summon(p, kind);
      state.logLine =
          _l('skill_colon', {'a': p.name, 's': _sk(tk), 'x': _summonText(s)});
      return true;
    }
    switch (tk.id) {
      case 'enjambre':
        final a = kElementalSummons[(_rand() * 4).floor().clamp(0, 3)];
        final b = kElementalSummons[(_rand() * 4).floor().clamp(0, 3)];
        final s1 = _summon(p, a), s2 = _summon(p, b);
        state.logLine = _l('summon_pair',
            {'a': p.name, 's': _sk(tk), 'b': s1.name, 'c': s2.name});
        return true;
      case 'comandar':
        final mine = _summonsOf(p);
        if (mine.isEmpty) {
          state.logLine = _l('no_summons', {'a': p.name, 's': _sk(tk)});
          return true;
        }
        _actAll(
            p,
            _l('command_summons',
                {'a': p.name, 's': _sk(tk), 'n': mine.length}),
            mine,
            1);
        return true;
      case 'sacrificio':
        _sacrifice(p, tk);
        return true;
      case 'ult_portal':
        for (final k in kElementalSummons) {
          _summon(p, k, portal: true);
        }
        _actAll(
            p,
            _l('portal_strike',
                {'a': p.name, 's': _sk(tk), 'x': fm(kPortalStrike)}),
            _summonsOf(p).where((s) => s.once.contains(kPortalMark)),
            kPortalStrike);
        return true;
      case 'ult_avatar':
        _avatar(p, tk);
        return true;
      case 'ult_marea':
        final g = _summon(p, SummonKind.golem);
        final s1 = _summon(p, SummonKind.espiritu);
        final s2 = _summon(p, SummonKind.espiritu);
        final amount = math.max(1, jsRound(p.maxHp * kMareaShield));
        for (final q in _aliveAllies(p)) {
          q.effects = [
            for (final fx in q.effects)
              if (!(fx.sourceId == tk.id && fx.stat == BuffStat.shield)) fx,
            TimedEffect(
                sourceId: tk.id,
                stat: BuffStat.shield,
                value: amount.toDouble(),
                turns: 2,
                ownerId: p.id),
          ];
          events.add(ShieldEvent(q.id, amount));
        }
        for (final s in _summonsOf(p)) {
          s.taunt = kMareaTaunt;
        }
        state.logLine = _l('tide_summon', {
          'a': p.name,
          's': _sk(tk),
          'g': g.name,
          'b': s1.name,
          'c': s2.name,
          'n': amount,
          't': kMareaTaunt,
        });
        return true;
    }
    return false;
  }

  /// [list] actúa ya (Comandar, Portal); el log junta sus acciones.
  void _actAll(
      Combatant p, LogLine head, Iterable<Combatant> list, double mult) {
    final parts = <LogLine>[];
    for (final s in list.toList()) {
      if (_aliveFoes(p).isEmpty) break;
      _summonAction(s, p, mult);
      parts.add(state.logLine);
    }
    state.logLine = LogLine.join([head, ...parts]);
  }

  /// Avatar del Pacto: absorbe a sus invocaciones (+15% de daño cada una
  /// y sus estados en cada golpe) por 3 turnos.
  void _avatar(Combatant p, SkillDef tk) {
    final mine = _summonsOf(p);
    p.once.removeWhere((k) => k.startsWith('avatar:'));
    for (final s in mine) {
      p.once.add('avatar:${s.summonKind}');
      state.summons.remove(s);
      events.add(KnockedOutEvent(s.id));
    }
    p.effects = [
      for (final fx in p.effects)
        if (fx.sourceId != tk.id) fx,
      if (mine.isNotEmpty)
        TimedEffect(
            sourceId: tk.id,
            stat: BuffStat.damage,
            value: kAvatarPower * mine.length,
            turns: kAvatarTurns,
            ownerId: p.id,
            fresh: true),
    ];
    _summonSync(p);
    state.logLine = mine.isEmpty
        ? _l('avatar_none', {'a': p.name, 's': _sk(tk)})
        : _l('avatar', {
            'a': p.name,
            's': _sk(tk),
            'n': mine.length,
            'p': _pct(kAvatarPower * mine.length),
            'e': LogLine.join([
              for (final el in mine.map((s) => _defOf(s).element).toSet())
                _el(el),
            ], ', '),
            't': kAvatarTurns,
          });
  }

  /// Golpe de un jugador en Avatar: deja los estados de lo absorbido
  /// (gancho de `_damageEnemy`).
  void _avatarHit(Combatant a, Combatant e) {
    if (!e.alive) return;
    for (final st in _avatarStatuses(a)) {
      if (e.alive) _addStatus(e, st, source: a);
    }
  }

  /// Estados que deja cada golpe de [a] en Avatar (vacío si no lo está).
  /// El golpe los "lleva": también detonan reacciones
  /// (elemental_reactions.md § 9).
  List<StatusApplication> _avatarStatuses(Combatant a) {
    if (!a.isPlayer || a.once.isEmpty) return const [];
    if (a.effectFrom(kAvatarUltimate.id, BuffStat.damage) == null) {
      return const [];
    }
    return [
      for (final k in a.once)
        if (k.startsWith('avatar:'))
          if (kSummons[SummonKind.values.asNameMap()[k.substring(7)]]?.status
              case final st?)
            st,
    ];
  }

  /// Sacrificio: la invocación más vieja detona su elemento en todos.
  void _sacrifice(Combatant p, SkillDef tk) {
    final mine = _summonsOf(p);
    if (mine.isEmpty) {
      state.logLine = _l('no_summons', {'a': p.name, 's': _sk(tk)});
      return;
    }
    final s = mine.first;
    final d = _defOf(s);
    final ritual = _smod(p, SummonMod.sacrificeStatus) > 0;
    final parts = <String>[];
    for (final e in _aliveFoes(p).toList()) {
      final h = _damageEnemy(e, p.magic * kSacrificePower * _duelSummonMult(e, p),
          p.critChance,
          element: d.element,
          physical: d.element == GameElement.fisico,
          hitStatus: d.status);
      parts.add('${e.name} ${h.damage}${h.critical ? '!' : ''}');
      if (ritual && d.status != null && e.alive) {
        _addStatus(e, d.status!, source: p);
      }
    }
    state.logLine = _l('sacrifice', {
      'a': p.name,
      's': _sk(tk),
      'b': s.name,
      'e': _el(d.element),
      'm': p.magic,
      'x': fm(kSacrificePower),
      'p': parts.join(', '),
    });
    _summonGone(s, p, burst: true);
  }

  // ---------------- turno de la invocación ----------------

  /// Turno propio de [s] (gancho de `BattleEngine.enemyTurn`).
  void _summonTurn(Combatant s) {
    final owner = _ownerOf(s);
    if (owner == null || !owner.alive) {
      state.logLine = _l('summon_fades_owner', {'a': s.name});
      _summonGone(s, null);
      return;
    }
    _summonAction(s, owner, 1);
    if (!s.alive) return;
    if (s.summonTurns < kSummonForever) s.summonTurns--;
    if (s.summonTurns <= 0) {
      _notes.add(_l('summon_fades', {'a': s.name}));
      _summonGone(s, owner, burst: s.once.contains(kPortalMark));
    }
  }

  /// La acción de [s] según su tipo (IA de datos, summoner.md § 3).
  void _summonAction(Combatant s, Combatant owner, double mult) {
    final d = _defOf(s);
    final foes = _aliveFoes(owner).where((e) => !_passive(e)).toList();
    final anyFoe = _aliveFoes(owner).toList();
    final pool = foes.isEmpty ? anyFoe : foes;
    switch (d.role) {
      case SummonRole.elemental:
        if (pool.isEmpty) return;
        final t = _summonTarget(d, pool);
        final h = _summonStrike(s, owner, t, mult);
        state.logLine = LogLine.join([
          _l('summon_hit', {
            'a': s.name,
            'b': t.name,
            'd': h.damage,
            'c': h.critical ? '!' : '',
          }),
          if (d.status != null && t.alive) _statusText(d.status!),
        ]);
      case SummonRole.golem:
        final q = _lowest(_aliveAllies(owner), (c) => c.hp / c.maxHp);
        Combatant? shielded, hitTarget;
        var shieldAmount = 0, hitDamage = 0;
        if (q != null) {
          final amount = jsRound(owner.magic *
              kGolemShield *
              (1 +
                  _smod(owner, SummonMod.golemShield) +
                  (_smod(owner, SummonMod.golemGuard) > 0
                      ? kGolemGuardShield
                      : 0)) *
              mult *
              (_duelist(q) ? kSummonDuelShield : 1));
          q.effects = [
            for (final fx in q.effects)
              if (!(fx.sourceId == 'golem' && fx.stat == BuffStat.shield)) fx,
            TimedEffect(
                sourceId: 'golem',
                stat: BuffStat.shield,
                value: amount.toDouble(),
                turns: 2,
                ownerId: owner.id),
          ];
          events.add(ShieldEvent(q.id, amount));
          shielded = q;
          shieldAmount = amount;
        }
        if (pool.isNotEmpty) {
          final t = pool.first;
          final h = _summonStrike(s, owner, t, mult);
          hitTarget = t;
          hitDamage = h.damage;
        }
        state.logLine = _l('golem_turn', {
          'a': s.name,
          'sh': shielded != null ? 'yes' : 'no',
          'b': shielded?.name ?? '',
          'n': shieldAmount,
          'hit': hitTarget != null ? 'yes' : 'no',
          'c': hitTarget?.name ?? '',
          'd': hitDamage,
        });
      case SummonRole.espiritu:
        final q = _lowest(_aliveAllies(owner), (c) => c.hp / c.maxHp);
        if (q != null && q.hp < q.maxHp * 0.8) {
          final h = math.max(1, jsRound(owner.magic * kSpiritHeal * mult));
          _heal(q, h);
          state.logLine = _l('spirit_heal', {'a': s.name, 'b': q.name, 'h': h});
        } else if (pool.isNotEmpty) {
          final t = pool[(_rand() * pool.length).floor()];
          t.effects = [
            for (final fx in t.effects)
              if (!(fx.sourceId == 'espiritu' &&
                  fx.stat == BuffStat.damageTaken))
                fx,
            TimedEffect(
                sourceId: 'espiritu',
                stat: BuffStat.damageTaken,
                value: kSpiritMark,
                turns: 2,
                ownerId: owner.id),
          ];
          events.add(BuffAppliedEvent(
              t.id, 'espiritu', BuffStat.damageTaken, kSpiritMark, 2));
          final h = _summonStrike(s, owner, t, mult);
          state.logLine = _l('spirit_mark', {
            'a': s.name,
            'b': t.name,
            'p': _pct(kSpiritMark),
            'd': h.damage,
          });
        }
    }
    _flush();
  }

  /// A quién pega un elemental: al que reacciona con su elemento; si no,
  /// al que no tiene su estado; si no, al más herido.
  Combatant _summonTarget(SummonDef d, List<Combatant> pool) {
    for (final e in pool) {
      if (_reactionFor(e, d.element) != null) return e;
    }
    final st = d.status?.kind;
    if (st != null) {
      final fresh = pool.where((e) => e.stacks(st) == 0).toList();
      if (fresh.isNotEmpty) return fresh.first;
    }
    return _lowest(pool, (c) => c.hp / c.maxHp) ?? pool.first;
  }

  /// Golpe de [s] a [e]: su elemento y su estado (lo prepara a nombre del
  /// invocador). Las reacciones detonan como con cualquier golpe.
  _Hit _summonStrike(Combatant s, Combatant owner, Combatant e, double mult,
      {bool primary = true}) {
    final d = _defOf(s);
    final prevA = _attacker, prevAct = _act;
    _attacker = s;
    _act = null;
    _resonate(s, owner, e, d);
    final grow = SummonRules.killBonus(_ids(owner), s.summonKills);
    final inherit = _inheritedDamage(owner, e, d.element);
    final h = _damageEnemy(
        e, s.attack * mult * (1 + grow) * inherit * _duelSummonMult(e, owner),
        s.critChance,
        primary: primary,
        element: d.element,
        physical: d.element == GameElement.fisico,
        hitStatus: d.status);
    // Duelos: el estado entra con [kSummonDuelStatusChance] (sin esto,
    // los elementales encadenan estados sobre el duelista rival).
    if (d.status != null &&
        e.alive &&
        (!_duelist(e) || _rand() < kSummonDuelStatusChance)) {
      _addStatus(e, d.status!, source: owner);
    }
    if (!e.alive) s.summonKills++;
    _attacker = prevA;
    _act = prevAct;
    return h;
  }

  /// Resonancia Elemental (summoner.md § 9): si [owner] tiene activo otro
  /// elemental cuyo estado reacciona con el elemento de [s], ese estado
  /// entra en [e] antes del golpe (así el golpe detona la reacción).
  void _resonate(Combatant s, Combatant owner, Combatant e, SummonDef d) {
    final chance = _smod(owner, SummonMod.resonance);
    if (chance <= 0 || !e.alive || d.role != SummonRole.elemental) return;
    if (_reactionFor(e, d.element) != null) return;
    for (final o in _summonsOf(owner)) {
      if (o.id == s.id) continue;
      final od = _defOf(o);
      final primer = od.status?.kind;
      if (od.role != SummonRole.elemental ||
          od.element == d.element ||
          primer == null ||
          reactionOf(primer, d.element) == null) {
        continue;
      }
      final p = chance * (_duelist(e) ? kResonanceDuelChance : 1);
      if (p < 1 && _rand() >= p) return;
      if (_addStatus(e, StatusApplication(primer, 1), source: owner)) {
        _notes.add(_l('summon_resonance', {'a': o.name, 'b': e.name}));
      }
      return;
    }
  }

  /// Multiplicador de los golpes de una invocación de [owner] a [e] con
  /// [el]: hereda [kSummonInheritDamage] de los bonos de daño del
  /// invocador (pasivas, buffs, Aura y, si reacciona, bono de reacción).
  /// `_damageEnemy` los lee del atacante, y la invocación no tiene build.
  double _inheritedDamage(Combatant owner, Combatant e, GameElement el) {
    var bonus = owner.effectTotal(BuffStat.damage) +
        _aura(owner, BuffStat.damage);
    for (final (_, v) in _conditionParts(owner, BuffStat.damage, e)) {
      bonus += v;
    }
    if (_reactionFor(e, el) != null) {
      bonus += _modTotal(owner, ProcEffectKind.reactionBonus);
    }
    return math.max(0, 1 + bonus * kSummonInheritDamage);
  }

  /// Duelos: el daño que sale de invocaciones (golpes, Sacrificio y
  /// explosiones) al duelista rival ([summonDuelDamage]).
  double _duelSummonMult(Combatant e, Combatant owner) => _duelist(e)
      ? summonDuelDamage(owner.build?.equippedWeapon.id)
      : 1;

  /// [s] se va (vencida, sacrificada o desvanecida). Con [burst] y
  /// Ofrenda Volátil (o Portal) detona su elemento en todos.
  void _summonGone(Combatant s, Combatant? owner, {bool burst = false}) {
    state.summons.remove(s);
    events.add(KnockedOutEvent(s.id));
    if (owner == null) return;
    final ofrenda = _smod(owner, SummonMod.deathBurst);
    final power = s.once.contains(kPortalMark)
        ? math.max(kPortalBurst, ofrenda)
        : ofrenda;
    if ((burst || ofrenda > 0) && power > 0) {
      final d = _defOf(s);
      final parts = <String>[];
      for (final e in _aliveFoes(owner).toList()) {
        final prevA = _attacker, prevAct = _act;
        _attacker = s;
        _act = null;
        final h = _damageEnemy(e, owner.magic * power * _duelSummonMult(e, owner), 0,
            primary: false,
            element: d.element,
            physical: d.element == GameElement.fisico,
            hitStatus: d.status);
        _attacker = prevA;
        _act = prevAct;
        parts.add('${e.name} ${h.damage}');
      }
      if (parts.isNotEmpty) {
        _notes.add(_l('summon_burst', {
          'a': s.name,
          'e': _el(d.element),
          'x': fm(power),
          'p': parts.join(', '),
        }));
      }
    }
    // Vínculo Protector: el Gólem que se va cura al grupo.
    final guard = _smod(owner, SummonMod.golemGuard);
    if (guard > 0 && owner.alive && s.summonKind == SummonKind.golem.name) {
      final h = math.max(1, jsRound(owner.magic * guard));
      for (final q in _aliveAllies(owner).toList()) {
        _heal(q, h);
      }
      _notes.add(_l('golem_guard_heal', {'a': s.name, 'h': h}));
    }
    _summonSync(owner);
  }

  // ---------------- golpes enemigos (gancho de `_basicAttack`) ----------

  /// Qué invocación de [guards] se lleva un golpe de un solo objetivo:
  /// la que provoca (Marea) seguro; si no, el Gólem con [kGolemTaunt];
  /// sin Gólem, [kSummonDrawChance] por invocación (tope 40%). `null`:
  /// el golpe sigue a su blanco. `golem`: la provocación del Gólem.
  ({Combatant summon, bool golem})? _drawHit(Iterable<Combatant> guards) {
    final alive = guards.where((s) => s.alive).toList();
    if (alive.isEmpty) return null;
    // Marea de Espíritus: las que provocan se llevan el golpe seguro.
    final taunter = alive.where((s) => s.taunt > 0).firstOrNull;
    final golem = taunter ??
        alive.where((s) => s.summonKind == SummonKind.golem.name).firstOrNull;
    final chance = taunter != null
        ? 1.0
        : golem != null
            ? kGolemTaunt
            : math.min(0.4, kSummonDrawChance * alive.length);
    if (taunter == null && _rand() >= chance) return null;
    if (taunter != null) taunter.taunt--;
    return (
      summon: golem ?? alive[(_rand() * alive.length).floor()],
      golem: golem != null,
    );
  }

  /// Un golpe de un solo objetivo de [e] puede ir a una invocación
  /// ([_drawHit]). Le resta su defensa heredada.
  bool _summonIntercept(Combatant e) {
    if (e.areaAttack) return false;
    final draw = _drawHit(state.summons);
    if (draw == null) return false;
    final t = draw.summon;
    final atk =
        math.max(1, jsRound(e.attack * (1 + e.effectTotal(BuffStat.attack))));
    final dmg = math.max(
        1,
        jsRound(
            atk * (draw.golem ? 0.6 : 1.0) * (1 - t.defensePercent)));
    events.add(ActionEvent(e.id, BattleActionKind.enemyAttack, targetId: t.id));
    t.hp = math.max(0, t.hp - dmg);
    events.add(DamageEvent(t.id, dmg));
    final hit = _l('enemy_hit', {'a': e.name, 'b': t.name, 'd': dmg});
    state.logLine = draw.golem ? hit.plus(_l('taunted'), ' ') : hit;
    if (!t.alive) {
      _notes.add(_l('falls', {'a': t.name}));
      _summonGone(t, _ownerOf(t));
    }
    _flush();
    return true;
  }

  /// Duelos: el golpe de un solo objetivo de [p] a [target] (el duelista
  /// rival) puede ir a una de sus invocaciones, como con los enemigos
  /// ([_drawHit]). Devuelve el nuevo blanco o `null`.
  Combatant? _duelSummonDraw(
      Combatant p, BattleCommand cmd, Combatant target, List<Combatant> foes) {
    if (!_duelist(target)) return null;
    final SkillDef? sk = switch (cmd) {
      SkillCommand(:final skillId) => engine.catalog.skills[skillId],
      _ => null,
    };
    final single = switch (cmd) {
      AttackCommand() => !p.keystones.contains('imparable'),
      SkillCommand() => sk != null &&
          !sk.allTargets &&
          (sk.kind == SkillKind.physical || sk.kind == SkillKind.magical),
      _ => false,
    };
    if (!single) return null;
    final draw = _drawHit(state.summonsWith(target));
    if (draw == null) return null;
    final t = draw.summon;
    // Una habilidad que no puede usarse sobre la invocación sigue al
    // duelista (el host no rechaza la acción por el desvío).
    if (sk != null &&
        SkillRequirements.missing(sk, p, t, foes: foes).isNotEmpty) {
      return null;
    }
    _notes.add(_l('summon_draws', {'a': t.name, 'b': target.name}));
    return t;
  }

  /// Una invocación vencida por un golpe (`_knockedOut`).
  void _summonDown(Combatant s) {
    _notes.add(_l('falls', {'a': s.name}));
    _summonGone(s, _ownerOf(s));
  }

  // ---------------- inicio del turno del invocador ----------------

  /// Pacto Eterno: −5% de vida máx. por invocación (nunca baja de 1).
  void _summonPactTick(Combatant p) {
    if (_smod(p, SummonMod.pact) <= 0) return;
    final n = _summonsOf(p).length;
    if (n == 0) return;
    final cost = math.min(p.hp - 1, jsRound(p.maxHp * kPactCost * n));
    if (cost <= 0) return;
    p.hp -= cost;
    events.add(DamageEvent(p.id, cost, sourceId: 'pacto'));
    _notes.add(_l('pact_cost', {
      'k': LogLine.named(CatalogKeys.mechName('pacto'), 'Pacto Eterno'),
      'a': p.name,
      'n': cost,
      'c': n,
    }));
  }
}
