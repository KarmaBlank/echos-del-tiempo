import '../../../core/i18n/catalog_names.dart';
import '../../../core/i18n/catalog_text.dart';
import '../../../core/text/plain_text.dart';
import '../../../game_engine/data/summoner_catalog.dart';
import '../../../game_engine/models/battle_state.dart';
import '../../../game_engine/models/passive_mechanic.dart' show BuffStat;
import '../../../game_engine/models/skill.dart';
import '../../../game_engine/models/status.dart';
import '../../../game_engine/rules/js_math.dart';
import 'skill_text.dart';
import 'summon_text.dart';

/// Textos RESUMIDOS de habilidades, ULT y estados (ui_minimal.md § 8):
/// salen de los datos de la habilidad (efecto + valor principal), no de
/// textos escritos a mano uno por uno. Dart puro.

String _pct(double v) => '${jsRound(v * 100)}%';
String _turns(int n) => CatalogText.of(
    'ui.combat.turns', '$n turno${n == 1 ? '' : 's'}', {'n': n});

/// Short skill text in the active language (`ui.combat.short.*`).
String _t(String key, String src, [Map<String, Object?> args = const {}]) =>
    CatalogText.of('ui.combat.short.$key', src, args);

/// Una línea por estado: qué hace, en palabras simples.
String statusShortOf(StatusKind k) => switch (k) {
      StatusKind.burn => _t('status.burn', 'Pierde vida al empezar cada turno.'),
      StatusKind.poison => _t('status.poison', 'Pierde un poco de vida cada turno.'),
      StatusKind.freeze => _t('status.freeze', 'Lo frena; con 5 capas queda congelado.'),
      StatusKind.stun => _t('status.stun', 'Pierde su próximo turno.'),
      StatusKind.holy => _t('status.holy', 'Recibe daño de luz cada turno, 3 turnos.'),
      StatusKind.regen => _t('status.regen', 'Recupera vida y maná cada turno, 3 turnos.'),
      StatusKind.wet => _t('status.wet', 'Sin daño; Electro o Hielo lo detonan.'),
      StatusKind.charged => _t('status.charged', 'Sin daño; Agua lo detona.'),
    };

/// "Aplica 2 de Quemadura" / "40% de aplicar Veneno" (sin la regla).
String statusApplicationShort(StatusApplication st, {int bonus = 0}) => st
            .chance !=
        null
    ? _t('apply_chance',
        '${jsRound(st.chance! * 100)}% de aplicar ${statusNameMarkup(st.kind)}',
        {'pct': jsRound(st.chance! * 100), 'status': statusNameMarkup(st.kind)})
    : _t('apply', 'Aplica ${st.stacks + bonus} de ${statusNameMarkup(st.kind)}',
        {'n': st.stacks + bonus, 'status': statusNameMarkup(st.kind)});

/// Línea principal: qué hace la habilidad con su número principal.
String skillMainShort(SkillDef tk, Combatant? p) {
  final mag = tk.kind == SkillKind.magical;
  String dmg(double mult, {bool magic = false}) {
    if (p == null) {
      return magic
          ? _t('of_magic', '${_pct(mult)} de tu magia', {'pct': _pct(mult)})
          : _t('of_attack', '${_pct(mult)} de tu ataque', {'pct': _pct(mult)});
    }
    final n = jsRound((magic ? p.magic : p.attack) * mult);
    return _t('damage', '<b>$n</b> de daño', {'n': n});
  }

  String heal(double mult, int flat) {
    if (p == null) return _t('by_magic', 'según tu magia');
    final n = jsRound(p.magic * mult + flat);
    return _t('life', '<b>$n</b> de vida', {'n': n});
  }

  final whoFoe = tk.allTargets
      ? _t('who.all_foes', 'a todos los enemigos')
      : _t('who.one_foe', 'a 1 enemigo');
  final whoAlly = tk.lowestAlly
      ? _t('who.lowest', 'al aliado más herido')
      : _t('who.party', 'al grupo');
  switch (tk.kind) {
    case SkillKind.physical || SkillKind.magical when tk.charge > 0:
      return _t('charge', 'Carga y pega en tu próximo turno: ${dmg(tk.charge)}.',
          {'dmg': dmg(tk.charge)});
    case SkillKind.physical || SkillKind.magical:
      final hits = tk.hits > 1
          ? _t('hits', ', ${tk.hits} golpes', {'n': tk.hits})
          : '';
      final d = dmg(tk.power, magic: mag);
      return _t('hit', 'Pega $d $whoFoe$hits.',
          {'dmg': d, 'who': whoFoe, 'hits': hits});
    case SkillKind.heal:
      if (tk.revive > 0) {
        return _t('revive', 'Revive a un aliado caído con ${_pct(tk.revive)} de vida.',
            {'pct': _pct(tk.revive)});
      }
      final clean = tk.cleanse > 0 ? _t('cleanse', ' y quita estados') : '';
      return _t('heal', 'Cura ${heal(tk.power, 6)} $whoAlly$clean.',
          {'heal': heal(tk.power, 6), 'who': whoAlly, 'clean': clean});
    case SkillKind.regen:
      return _t('regen', 'Cura ${heal(tk.power, 4)} $whoAlly y regenera 3 turnos.',
          {'heal': heal(tk.power, 4), 'who': whoAlly});
    case SkillKind.haste:
      return _t('haste', 'Adelanta el próximo turno de tus aliados.');
    case SkillKind.defenseUp:
      return _t('defense_up', 'Suma ${tk.amount} de defensa en este combate.',
          {'n': tk.amount});
    case SkillKind.protect:
      return _t('protect', 'Recibís el daño dirigido a tus aliados.');
    case SkillKind.bulwark:
      return _t('bulwark', 'Cura 30% de vida al grupo y lo protege.');
    case SkillKind.taunt:
      return _t('taunt', 'Atrae los próximos ${tk.amount} ataques enemigos.',
          {'n': tk.amount});
    case SkillKind.guard:
      return _t('guard', 'Reduce a la mitad el daño al grupo.');
    case SkillKind.support:
      return _summonShort(tk, p);
  }
}

String _summonShort(SkillDef tk, Combatant? p) {
  final kind = kSummonSkillKind[tk.id];
  if (kind != null) {
    final name = kSummons[kind]!.tr;
    return _t('summon_one', 'Invoca un $name que pelea con vos.', {'name': name});
  }
  return switch (tk.id) {
    'sacrificio' => _t('summon.sacrifice', 'Sacrifica una invocación y daña a todos los enemigos.'),
    'enjambre' => _t('summon.swarm', 'Invoca 2 elementales al azar.'),
    'comandar' => _t('summon.command', 'Todas tus invocaciones actúan ya.'),
    'ult_portal' => _t('summon.portal', 'Invoca a los 4 elementales y atacan ya.'),
    'ult_avatar' => _t('summon.avatar', 'Te fundís con tus invocaciones: más daño por un rato.'),
    'ult_marea' => _t('summon.tide', 'Invoca 3 aliados y da escudo al grupo.'),
    _ => _supportShort(tk, p),
  };
}

/// Apoyo sin invocación: el primer efecto secundario hace de principal.
String _supportShort(SkillDef tk, Combatant? p) {
  final s = skillExtraShort(tk, p);
  if (s.isNotEmpty) return '${s.first}.';
  final lines = summonSkillLines(tk, p);
  return lines.isEmpty
      ? _t('helps', 'Ayuda al grupo.')
      : plainShort(lines.first);
}

/// Efectos secundarios, una frase corta cada uno (sin punto final).
List<String> skillExtraShort(SkillDef tk, Combatant? p) {
  final st = tk.status;
  return [
    if (st != null)
      statusApplicationShort(st, bonus: p?.statusBonus[st.kind] ?? 0),
    for (final x in tk.extraStatuses) statusApplicationShort(x),
    if (tk.hpCost > 0)
      _t('x.hp_cost', 'Cuesta ${_pct(tk.hpCost)} de tu vida',
          {'pct': _pct(tk.hpCost)}),
    if (tk.pierce > 0) _t('x.pierce', 'Atraviesa a los de atrás'),
    if (tk.bounces > 0)
      _t('x.bounce', 'Rebota ${tk.bounces} ${tk.bounces == 1 ? 'vez' : 'veces'}',
          {'n': tk.bounces}),
    if (tk.critBonus > 0) _t('x.crit', 'Más chance de crítico'),
    if (tk.delay > 0) _t('x.delay', 'Retrasa al enemigo'),
    if (tk.detonate > 0) _t('x.detonate', 'Consume los estados del enemigo y pega más'),
    if (tk.catalyst > 0) _t('x.catalyst', 'Detona los estados del enemigo'),
    if (tk.execute > 0)
      _t('x.execute', 'Remata con menos de ${_pct(tk.execute)} de vida',
          {'pct': _pct(tk.execute)}),
    if (tk.lifeSteal > 0)
      _t('x.life_steal', 'Te cura ${_pct(tk.lifeSteal)} del daño',
          {'pct': _pct(tk.lifeSteal)}),
    if (tk.trap > 0) _t('x.trap', 'Deja una trampa'),
    for (final b in tk.partyBuffs)
      b.value < 0
          ? _t('x.party_down', 'Baja ${_pct(b.value.abs())} ${_stat(b.stat)} del grupo',
              {'pct': _pct(b.value.abs()), 'stat': _stat(b.stat)})
          : _t('x.party_up', 'Sube ${_pct(b.value.abs())} ${_stat(b.stat)} del grupo',
              {'pct': _pct(b.value.abs()), 'stat': _stat(b.stat)}),
    if (tk.partyShield > 0) _t('x.party_shield', 'Da escudo al grupo'),
    if (tk.advanceAllies > 0) _t('x.advance', 'Adelanta a tus aliados'),
    if (tk.selfBuff case final b?)
      _t('x.self_buff', 'Te sube ${_pct(b.value)} ${_stat(b.stat)}',
          {'pct': _pct(b.value), 'stat': _stat(b.stat)}),
    if (tk.selfTurn < 1) _t('x.self_turn', 'Tu próximo turno llega antes'),
    if (tk.protect) _t('x.protect_kit', 'Recibís el daño de tus aliados'),
    if (tk.overheal > 0) _t('x.overheal', 'La cura que sobra se vuelve escudo'),
    if (tk.drainHeal > 0) _t('x.drain', 'Parte del daño cura al aliado más herido'),
    if (tk.allyShield > 0) _t('x.ally_shield', 'Da escudo al aliado más herido'),
    if (tk.selfShield > 0) _t('x.self_shield', 'Te da un escudo'),
    if (tk.shieldReflect > 0) _t('x.reflect', 'El escudo devuelve daño'),
    if (tk.shieldBurst > 0) _t('x.burst', 'El escudo explota al romperse'),
    if (tk.shieldGrow > 0) _t('x.grow', 'El escudo crece al parar golpes'),
    for (final d in tk.debuffs)
      switch (d.stat) {
        BuffStat.damageTaken => _t('x.mark',
            'Marca: recibe ${_pct(d.value)} más de daño', {'pct': _pct(d.value)}),
        BuffStat.attack => _t('x.weaken', 'Baja ${_pct(d.value.abs())} su ataque',
            {'pct': _pct(d.value.abs())}),
        BuffStat.speed => _t('x.slow', 'Baja ${_pct(d.value.abs())} su velocidad',
            {'pct': _pct(d.value.abs())}),
        _ => _t('x.debuff', 'Lo debilita ${_turns(d.turns)}',
            {'turns': _turns(d.turns)}),
      },
    if (tk.breakBonus > 0) _t('x.break_bonus', 'Llena más la barra de quiebre'),
    if (tk.pureBreak)
      _t('x.pure_break', 'Quiebra a un enemigo Fisurado')
    else if (tk.breaks)
      _t('x.can_break', 'Puede quebrar a un Fisurado'),
    if (tk.pulse > 0)
      _t('x.pulse', 'Usa ${tk.pulse} de Pulso', {'n': tk.pulse}),
    if (tk.instant) _t('x.instant', 'No termina tu turno'),
    if (tk.requires.isNotEmpty)
      needsLine(tk.requires.map((r) => r.tr).join(', ')),
    if (tk.ultDrain > 0) _t('x.silence', 'Le baja la carga de ULT'),
  ];
}

String _stat(BuffStat s) => switch (s) {
      BuffStat.attack => _t('stat.attack', 'el ataque'),
      BuffStat.speed => _t('stat.speed', 'la velocidad'),
      BuffStat.crit => _t('stat.crit', 'el crítico'),
      BuffStat.damage => _t('stat.damage', 'el daño'),
      BuffStat.guard => _t('stat.guard', 'la defensa'),
      _ => buffStatText(s),
    };

/// Las líneas RESUMIDAS (sin la cabecera): la principal y, si hay, una
/// segunda con hasta dos efectos secundarios.
List<String> skillShortLines(SkillDef tk, Combatant? p) {
  final main = skillMainShort(tk, p);
  final extra = skillExtraShort(tk, p);
  // El apoyo ya usó el primero como principal.
  final rest = tk.kind == SkillKind.support &&
          !kSummonSkillKind.containsKey(tk.id) &&
          extra.isNotEmpty &&
          main == '${extra.first}.'
      ? extra.skip(1).toList()
      : extra;
  return [
    main,
    if (rest.isNotEmpty) '${rest.take(2).join('. ')}.',
  ];
}
