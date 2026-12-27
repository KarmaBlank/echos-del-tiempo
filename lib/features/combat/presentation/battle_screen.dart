import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/design/design.dart';
import '../../../app/design/ds_layout_host.dart';
import '../../../core/i18n/catalog_names.dart';
import '../../../core/i18n/battle_log_text.dart';
import '../../../core/layout/layout_catalog.dart';
import '../../../core/layout/layout_doc.dart';
import '../../../app/theme/proto_colors.dart';
import '../../../app/theme/proto_markup.dart';
import '../../../app/theme/retro_panel.dart';
import '../../../app/theme/retro_text.dart';
import '../../../app/theme/retro_theme.dart';
import '../../../game_engine/data/classes_catalog.dart';
import '../../../game_engine/data/elements_catalog.dart' show elementOfDual;
import '../../../game_engine/data/enemy_families.dart'
    show ComboRulesDef, EnemyFamily;
import '../../../game_engine/data/skills_catalog.dart';
import '../../../game_engine/data/weapon_duals_catalog.dart';
import '../../../game_engine/models/battle_command.dart';
import '../../../game_engine/models/battle_event.dart';
import '../../../game_engine/models/battle_state.dart';
import '../../../game_engine/models/bestiary.dart';
import '../../../game_engine/models/skill.dart';
import '../../../game_engine/models/status.dart';
import '../../../game_engine/rules/battle_engine.dart'
    show BattleEngine, ultReady, ultSilenced, ultimateOf;
import '../../../game_engine/rules/dual_rules.dart';
import '../../../game_engine/rules/duel_rules.dart';
import '../../../game_engine/rules/family_rules.dart'
    show healCanTargetFoe, healOnFoeDamage, isTargetableHeal, skillHealAmount;
import '../../../game_engine/rules/js_math.dart';
import '../../../game_engine/rules/skill_requirements.dart';
import '../../bestiary/domain/bestiary_text.dart';
import '../../bestiary/presentation/enemy_info_card.dart';
import '../domain/skill_text.dart';
import '../domain/turn_order.dart';
import 'enemy_live_info.dart';
import 'battle_bar_layout.dart';
import 'battle_command_window.dart';
import 'battle_hud.dart';
import 'combat_strings.dart';
import 'game_sprites.dart';
import 'scene/battle_layout.dart';
import 'scene/battle_painter.dart';
import 'zone_boss_bar.dart';
import 'scene/battle_scene.dart';
import '../../../core/trailer/clean_frame.dart';

/// Pantalla de batalla pixel art: arriba la escena del prototipo (grupo
/// y enemigos sobre el mapa, efectos, franja de turnos y log) y abajo una
/// barra fija que nunca la tapa: mis datos (solo el jugador local), el
/// menú de comandos (`#menu`) y el resto del grupo en filas compactas,
/// con los textos y colores del prototipo. Escena y efectos en
/// docs/specs/battle_presentation.md; barra, menú y teclas en
/// docs/specs/exploration.md § "Batalla".
///
/// No tiene lógica de juego: dibuja el [battle] que recibe y entrega los
/// comandos del jugador local por [onCommand]. Quien la usa decide de
/// dónde sale el estado (hoy: la sesión, `SessionBattleScreen`).
class BattleView extends StatefulWidget {
  const BattleView({
    super.key,
    this.spectating = false,
    required this.battle,
    required this.onCommand,
    this.events = const [],
    this.eventSeq = 0,
    this.battleId = 0,
    this.canAct = false,
    this.turnTimeLeft,
    this.turnLimit = 30,
    this.sprites,
    this.arena,
    this.localId,
    this.random,
    this.pendingPoints = const {},
    this.sceneOptions = const SceneOptions(),
    this.bestiary,
    this.enemyLevel,
    this.companions = const {},
    this.auto = const {},
    this.onAuto,
    this.actionGate,
    this.layout,
    this.layoutHooks,
    this.layoutCatalog,
    this.queue = const [],
    this.onCancelQueued,
    this.onMoveQueued,
    this.onConfirmQueue,
    this.queueAgreed,
    this.bossEco = false,
  });

  /// The boss is the Eco re-fight (bosses.md § v0.50): ECO on its bar.
  final bool bossEco;

  /// Moves a queued command to position `to`; `null` = no arrows.
  final void Function(String id, int to)? onMoveQueued;

  /// The local player agrees the queue order; `null` = no button (already
  /// agreed, or not in the block).
  final void Function()? onConfirmQueue;

  /// (agreed, needed) humans of the block for the queue order.
  final (int, int)? queueAgreed;

  /// Action queue of the turn (turn_modes.md § 3.1), in resolution order.
  final List<BattleQueueEntry> queue;

  /// Withdraws a queued command of this device; `null` = no button.
  final void Function(String id)? onCancelQueued;

  /// Layout de la barra de abajo y perillas de la escena (Editor →
  /// LAYOUT, pantalla `battle`); `null` = el del [layoutCatalog].
  final LayoutDoc? layout;
  final DsLayoutHooks? layoutHooks;

  /// `null` = `LayoutCatalog.instance`.
  final LayoutCatalog? layoutCatalog;

  /// Compañeros de la party de este dispositivo (docs/specs/
  /// solo_party.md § 4): su turno abre la ventana de comandos (sin AUTO)
  /// y su tarjeta muestra la ULT y el botón AUTO.
  final Set<String> companions;

  /// Compañeros con AUTO prendido.
  final Set<String> auto;

  /// Prende / apaga el AUTO de un compañero; `null` = sin botón.
  final void Function(String id, bool on)? onAuto;

  /// TUTORIAL: por qué la acción `id` del menú está desactivada (`null` =
  /// habilitada). `null` = sin tutorial.
  final String? Function(String actionId)? actionGate;

  /// Bestiario de la cuenta (docs/specs/bestiary.md § 3): al pasar el
  /// mouse sobre un enemigo se ve su ficha si ya se lo mató, o "???".
  /// `null` = sin fichas (previsualización).
  final BestiaryProgress? bestiary;

  /// Nivel de los enemigos de esta pelea (`SessionBattle.level`).
  final int? enemyLevel;

  final BattleState battle;

  /// Eventos del último paso del motor (se animan una vez por [eventSeq]).
  final List<BattleEvent> events;

  /// Sube con cada paso nuevo (`SessionView.battleEventSeq`).
  final int eventSeq;

  /// Identifica la batalla (`SessionBattle.id`): otra = escena limpia.
  final int battleId;

  /// Le toca al jugador de este dispositivo: se muestra el menú.
  final bool canAct;

  /// Segundos que le quedan al jugador de turno (`TURN_LIMIT − turnT`).
  final double? turnTimeLeft;

  /// Segundos de un turno entero (tiempo de turno de la sala).
  final double turnLimit;

  /// Manda un comando del actor de turno. Devuelve si fue aceptado.
  final bool Function(BattleCommand command) onCommand;

  /// Sprites ya cargados; sin ellos se dibujan rectángulos.
  final GameSprites? sprites;

  /// Dónde ocurre la batalla en el mapa; sin arena, fondo liso.
  final BattleArena? arena;

  /// Jugador de este dispositivo (nombre dorado en la escena, `.pbox.me`).
  final String? localId;

  /// Watching a duel: nobody here is me (tournament.md § 6.1).
  final bool spectating;

  /// Azar de las partículas (los tests lo fijan).
  final math.Random? random;

  /// Puntos de atributo sin repartir por jugador (`+N pts` de la caja).
  final Map<String, int> pendingPoints;

  /// Ajustes del jugador para la escena (sacudida, destellos, números,
  /// velocidad; docs/specs/settings.md). Solo cambian cómo se ve.
  final SceneOptions sceneOptions;

  @override
  State<BattleView> createState() => BattleViewState();
}

/// Teclas numéricas del menú de batalla (1-9).
const kBattleMenuKeys = 9;

/// La página [page] del menú de batalla (docs/specs/exploration.md §
/// "Batalla"). Con [keys] opciones o menos, todas juntas. Si no, la
/// página 0 conserva [head] (Atacar, Liberar, ULT) y [tail] (pociones y
/// Defender), mete las de [middle] (técnicas y dúos) que entran y
/// `more(n)` (n = las que quedan); las páginas siguientes muestran el
/// resto de [middle] (con otro `more` si no entra) y terminan en [back].
/// Nunca devuelve más de [keys] opciones. [page] fuera de rango = la
/// última.
List<T> battleMenuPage<T>(
  List<T> head,
  List<T> middle,
  List<T> tail,
  int page, {
  required T Function(int hidden) more,
  required T back,
  int keys = kBattleMenuKeys,
}) {
  if (head.length + middle.length + tail.length <= keys) {
    return [...head, ...middle, ...tail];
  }
  final room = math.max(0, keys - head.length - tail.length - 1);
  final pages = <List<T>>[
    [
      ...head,
      ...middle.take(room),
      more(middle.length - room),
      ...tail,
    ],
  ];
  var i = room;
  while (i < middle.length) {
    final left = middle.length - i;
    if (left <= keys - 1) {
      pages.add([...middle.skip(i), back]);
      i = middle.length;
    } else {
      final n = keys - 2;
      pages.add([...middle.skip(i).take(n), more(left - n), back]);
      i += n;
    }
  }
  return pages[page.clamp(0, pages.length - 1)];
}

class BattleViewState extends State<BattleView>
    with SingleTickerProviderStateMixin {
  /// Enemigo apuntado (`tgt` del prototipo).
  String? _target;

  /// Active language (docs/specs/i18n.md § 3).
  Strings get _s => combatStrings(context);

  /// Rebuilds the battle when the language changes (OPCIONES → IDIOMA).
  ProviderSubscription<Strings>? _langSub;
  bool _langListening = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_langListening) return;
    _langListening = true;
    _langSub = listenCombatStrings(context, () {
      if (mounted) setState(() {});
    });
  }

  /// Submenú de poción abierto (`potMode`): elegir a quién.
  BattleItem? _potMode;

  /// Submenú de una cura de un blanco con no muertos a la vista
  /// (bestiary.md § 1.4.1): elegir aliado o enemigo.
  SkillDef? _healMode;

  /// Algún submenú de "¿a quién?" abierto.
  bool get _picking => _potMode != null || _healMode != null;

  /// Hay un aliado caído (el Éter solo sirve así).
  bool get _anyDown => widget.battle.party.any((q) => !q.alive && !q.isSummon);

  /// Categoría elegida en la ventana de comandos.
  BattleCategory _category = BattleCategory.weapon;

  /// Acción elegida (índice en la lista que se ve).
  int _selected = 0;

  /// Página de la categoría cuando tiene más de 9 acciones
  /// ([battleMenuPage]).
  int _page = 0;

  /// Página de la categoría que se ve (0 = la primera).
  int get menuPage => _page;

  /// Categoría que se ve (tests).
  BattleCategory get category => _category;

  /// Acción elegida (tests).
  int get selectedAction => _selected;

  /// Enemigos que afectaría la habilidad elegida (cursor o mouse): todos
  /// si es a TODOS, el objetivo si es a 1; vacío si no es una habilidad
  /// contra enemigos. La escena los marca.
  Set<String> get highlightedTargets {
    final cur = widget.battle.current;
    if (!widget.canAct || cur == null || !cur.isPlayer) return const {};
    if (_category != BattleCategory.skills &&
        _category != BattleCategory.weapon) {
      return const {};
    }
    final v = _visible(cur);
    if (_selected < 0 || _selected >= v.length) return const {};
    final id = v[_selected].id;
    if (_healMode != null) {
      return id.startsWith('heal-foe-') ? {id.substring(9)} : const {};
    }
    if (!id.startsWith('skill-')) return const {};
    final sk = kSkills[id.substring(6)];
    if (sk == null) return const {};
    return switch (skillReach(sk)) {
      SkillReach.allFoes => {for (final e in _foes) e.id},
      SkillReach.oneFoe => {if (target case final t?) t},
      _ => const {},
    };
  }

  late final BattleSceneController scene =
      BattleSceneController(random: widget.random);
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  /// Margen y separación de la barra de abajo (px de pantalla).
  static const _margin = 6.0;

  /// Líneas anteriores del log (la más vieja primero) para el REGISTRO
  /// EXTENDIDO (accessibility.md § 9.7); cada una vence sola.
  final _logHistory = <String>[];
  final _logTimers = <Timer>[];

  /// Líneas anteriores del log que se ven (tests).
  List<String> get logHistory => List.unmodifiable(_logHistory);

  void _clearLogHistory() {
    for (final t in _logTimers) {
      t.cancel();
    }
    _logTimers.clear();
    _logHistory.clear();
  }

  void _pushLog(String line) {
    if (line.isEmpty) return;
    _logHistory.add(line);
    late final Timer timer;
    timer =
        Timer(Duration(milliseconds: (kBattleLogHistoryS * 1000).round()), () {
      _logTimers.remove(timer);
      if (!mounted) return;
      setState(() => _logHistory.remove(line));
    });
    _logTimers.add(timer);
    while (_logHistory.length > kBattleLogLines - 1) {
      _logHistory.removeAt(0);
      _logTimers.removeAt(0).cancel();
    }
  }

  List<Combatant> get _foes =>
      widget.battle.enemies.where((e) => e.alive).toList();

  /// El objetivo actual, o el primer enemigo vivo si cayó.
  String? get target {
    final foes = _foes;
    if (foes.isEmpty) return null;
    if (foes.any((e) => e.id == _target)) return _target;
    return foes.first.id;
  }

  /// The battle on screen, for the scene director's menu pilot.
  static BattleViewState? live;

  /// It is the local player's turn and the menu takes keys.
  bool get awaitingCommand {
    final cur = widget.battle.current;
    return mounted && widget.canAct && cur != null && cur.isPlayer;
  }

  /// The acting hero's ULT charge.
  double get actingUlt => widget.battle.current?.ult ?? 0;

  @override
  void initState() {
    super.initState();
    live = this;
    _ticker = createTicker((elapsed) {
      final dt = (elapsed - _last).inMicroseconds / 1000;
      _last = elapsed;
      scene.advance(dt);
    })
      ..start();
  }

  @override
  void dispose() {
    if (live == this) live = null;
    _langSub?.close();
    _clearLogHistory();
    _ticker.dispose();
    scene.dispose();
    super.dispose();
  }

  void _resetMenu() {
    _potMode = null;
    _healMode = null;
    _category = BattleCategory.weapon;
    _selected = 0;
    _page = 0;
  }

  @override
  void didUpdateWidget(BattleView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // REGISTRO EXTENDIDO: la línea que se reemplaza pasa al historial.
    if (oldWidget.battleId != widget.battleId ||
        !widget.sceneOptions.extendedLog) {
      _clearLogHistory();
    } else if (oldWidget.battle.logLine != widget.battle.logLine) {
      _pushLog(battleLogText(oldWidget.battle.logLine, strings: _s));
    }
    // Another battle or another actor: the menu goes back to the start
    // (never keeps an action of a previous turn). Someone else's action
    // resolving (canAct blinking, new state) never resets it: category,
    // cursor and target stay; `_menu` clamps them if options changed
    // (turn_modes.md § 3.1, combat.md § "Menú de batalla").
    if (oldWidget.battleId != widget.battleId ||
        oldWidget.battle.currentId != widget.battle.currentId) {
      _resetMenu();
    }
  }

  /// `cycleTarget`: el siguiente enemigo vivo.
  void cycleTarget() {
    final foes = _foes;
    if (foes.isEmpty) return;
    final i = foes.indexWhere((e) => e.id == target);
    setState(() => _target = foes[(i + 1) % foes.length].id);
  }

  void _send(BattleCommand cmd) {
    if (widget.onCommand(cmd)) setState(_resetMenu);
  }

  /// Cambia de categoría (la lista vuelve a la primera acción).
  void selectCategory(BattleCategory c) {
    if (!_picking && c == _category) return;
    setState(() {
      _potMode = null;
      _healMode = null;
      _category = c;
      _selected = 0;
      _page = 0;
    });
  }

  void _moveCategory(int d) {
    final cur = widget.battle.current;
    if (cur == null) return;
    final cats = [for (final e in _entries(cur)) e.category];
    if (cats.isEmpty) return;
    final i = cats.indexOf(_category);
    final n = (i < 0 ? 0 : i + d).clamp(0, cats.length - 1);
    selectCategory(cats[n]);
  }

  /// Teclas de batalla: 1-9 eligen la acción N de la lista que se ve,
  /// ↑/↓ mueven la elegida, ←/→ cambian de categoría, Enter/Espacio
  /// confirman, Q/Tab cambian de objetivo, P va a PASAR (otra P: pasa el
  /// turno) y Esc sale del submenú (o vuelve a la primera página).
  /// Devuelve si la tecla se usó.
  bool handleKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.keyQ || key == LogicalKeyboardKey.tab) {
      cycleTarget();
      return true;
    }
    if (key == LogicalKeyboardKey.escape && _picking) {
      setState(() {
        _potMode = null;
        _healMode = null;
        _selected = 0;
      });
      return true;
    }
    if (key == LogicalKeyboardKey.escape && _page > 0) {
      setState(() {
        _page = 0;
        _selected = 0;
      });
      return true;
    }
    final cur = widget.battle.current;
    final acting = widget.canAct && cur != null && cur.isPlayer;
    // P: va a PASAR; con PASAR ya elegido, pasa el turno (dos toques: no
    // se pierde un turno por una tecla suelta).
    if (key == LogicalKeyboardKey.keyP) {
      if (acting) {
        if (!_picking && _category == BattleCategory.pass) {
          _send(const PassCommand());
        } else {
          selectCategory(BattleCategory.pass);
        }
      }
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      if (acting && !_picking) {
        _moveCategory(key == LogicalKeyboardKey.arrowLeft ? -1 : 1);
      }
      return true;
    }
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) {
      if (acting) {
        final n = _visible(cur).length;
        if (n > 0) {
          setState(() => _selected =
              (_selected + (key == LogicalKeyboardKey.arrowUp ? -1 : 1)) % n);
        }
      }
      return true;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      if (acting) {
        final v = _visible(cur);
        if (_selected >= 0 && _selected < v.length) {
          v[_selected].onSelect?.call();
        }
      }
      return true;
    }
    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
    ];
    final n = digits.indexOf(key);
    if (n < 0) return false;
    if (!acting) return true;
    final opts = _visible(cur);
    if (n < opts.length) {
      setState(() => _selected = n);
      opts[n].onSelect?.call();
    }
    return true;
  }

  // ---------------- menú (`hud()`, líneas 1205-1223) ----------------

  /// `Quiebre n/m` del enemigo [e] (docs/specs/break_and_enemy_ults.md
  /// § 1), con `¡VULNERABLE!` si está quebrado y `¡ULT!` si la avisó.
  String breakInfoMarkup(Combatant e) {
    if (!e.hasBreak && !e.ultPending) return '';
    final parts = <String>[
      if (e.hasBreak)
        e.broken
            ? hexSpan('#ffe14d', _s.t('ui.combat.menu.vulnerable'))
            : hexSpan(
                '#ffe14d',
                _s.t('ui.combat.menu.break_gauge',
                    {'n': e.breakGauge.floor(), 'max': e.breakMax.round()})),
      if (e.ultPending) hexSpan('#ff3355', _s.t('ui.combat.target.ult')),
    ];
    return ' · ${parts.join(' ')}';
  }

  /// `est(v, all)`: daño estimado en dorado y el crítico en `#7d8bc4`.
  /// Sin [crit] (filas del menú) solo la cifra: el crítico va en la
  /// descripción.
  String _est(Combatant p, num amount, {bool all = false, bool crit = true}) {
    final v = widget.battle.isDuel
        ? DuelRules.damage(jsRound(amount), widget.battle.round)
        : amount;
    return ' <span style="color:#ffd166">${jsRound(v)}${all ? _s.t('ui.combat.menu.each') : ''}</span>'
      '${crit ? '<span style="color:#7d8bc4"> ${_s.t('ui.combat.menu.crit_est', {
              'n': jsRound(v * p.critMultiplier)
            })}</span>' : ''}';
  }

  int _heal(int v) => widget.battle.isDuel ? DuelRules.heal(v) : v;

  /// Nobody to haste in a duel.
  bool _duelUseless(SkillDef sk) =>
      widget.battle.isDuel && sk.kind == SkillKind.haste;

  /// The numbers of a description are the ones of a normal fight.
  String get _duelNote => !widget.battle.isDuel
      ? ''
      : '<br>${hexSpan('#ffd166', _s.t('ui.combat.duel.note', {
              'dmg': jsRound(DuelRules.damageMult(widget.battle.round) * 100),
              'heal': jsRound(DuelRules.healMult * 100)
            }))}';

  /// `+N` / `P%` y la letra del estado en su color.
  static String _stTag(StatusApplication st) => hexSpan(
      statusHex(st.kind),
      '${st.chance != null ? '${jsRound(st.chance! * 100)}% ' : '+${st.stacks}'}'
      '${statusLetterOf(st.kind)}');

  /// Lo que se agrega al nombre de una técnica (`info`, línea 1217).
  String _skillInfo(SkillDef tk, Combatant p, {bool crit = true}) =>
      (tk.charge > 0
          ? _est(p, p.attack * tk.charge, crit: crit)
          : _skillInfoBase(tk, p, crit: crit)) +
      variantTagMarkup(tk);

  String _skillInfoBase(SkillDef tk, Combatant p, {bool crit = true}) {
    switch (tk.kind) {
      case SkillKind.heal:
        return ' ${hexSpan('#7bed9f', '+${_heal(jsRound(p.magic * tk.power + 6))}${tk.lowestAlly ? '' : _s.t('ui.combat.menu.each')}')}';
      case SkillKind.haste:
        return ' ${hexSpan('#ffd166', _s.t('ui.combat.menu.info.haste'))}';
      case SkillKind.taunt:
        return ' ${hexSpan('#ff7675', _s.t('ui.combat.menu.info.taunt', {
                  'n': tk.amount
                }))}';
      case SkillKind.guard:
        return ' ${hexSpan('#74b9ff', _s.t('ui.combat.menu.info.guard'))}';
      case SkillKind.regen:
        return ' ${hexSpan('#7bed9f', '+${_heal(jsRound(p.magic * tk.power + 4))}${tk.lowestAlly ? '' : _s.t('ui.combat.menu.each')}${_s.t('ui.combat.menu.info.regen')}')}';
      case SkillKind.defenseUp:
        // Fortaleza del Guardián: también escudo al grupo.
        return ' ${hexSpan('#74b9ff', _s.t('ui.combat.menu.info.defense_up', {
                  'n': tk.amount,
                  'now': p.defense,
                  'shield': '${tk.partyShield > 0}'
                }))}';
      case SkillKind.protect:
        return ' ${hexSpan('#ffeaa7', _s.t('ui.combat.menu.info.protect'))}';
      case SkillKind.bulwark:
        return ' ${hexSpan('#74b9ff', _s.t('ui.combat.menu.info.bulwark'))}';
      case SkillKind.support:
        // Kit de ascensión: el primer efecto, corto.
        final b = tk.partyBuffs.firstOrNull;
        // Variantes (escudos, debuffs sin daño): solo su etiqueta.
        if (b == null &&
            tk.partyShield <= 0 &&
            variantTagMarkup(tk).isNotEmpty) {
          return '';
        }
        return ' ${hexSpan('#ffb142', b != null ? _s.t('ui.combat.menu.info.party_buff', {
                'stat': b.stat.label,
                'pct': jsRound(b.value * 100)
              }) : _s.t(tk.partyShield > 0 ? 'ui.combat.menu.info.party_shield' : tk.advanceAllies > 0 ? 'ui.combat.menu.info.haste' : tk.trap > 0 ? 'ui.combat.menu.info.traps' : tk.selfBuff != null ? 'ui.combat.menu.info.sure_crit' : 'ui.combat.menu.info.support'))}';
      case SkillKind.physical || SkillKind.magical:
        final st = tk.status;
        return _est(p,
                (tk.kind == SkillKind.magical ? p.magic : p.attack) * tk.power,
                all: tk.allTargets, crit: crit) +
            (st != null ? ' ${_stTag(st)}' : '') +
            (tk.critBonus > 0
                ? hexSpan(
                    '#ff6b81',
                    _s.t('ui.combat.menu.info.crit_bonus',
                        {'pct': jsRound(tk.critBonus * 100)}))
                : '');
    }
  }

  /// Descripción de Atacar.
  String _attackDesc(Combatant cur) => '${_s.t('ui.combat.attack.desc', {
            'atk': cur.attack
          })}${_est(cur, cur.attack, crit: false)}'
      '<br>${critLineMarkup(cur, cur.attack)}'
      '${cur.stunOnAttackChance > 0 ? '<br>${hexSpan('#ffeaa7', _s.t('ui.combat.attack.stun', {
                'pct': jsRound(cur.stunOnAttackChance * 100)
              }))}' : ''}'
      '${cur.branch == 'creyente' ? '<br>${hexSpan('#7bed9f', _s.t('ui.combat.attack.believer'))}' : cur.branch == 'inherente' ? '<br>${hexSpan('#fff3b0', _s.t('ui.combat.attack.inherent'))}' : ''}';

  /// Una fila de DÚOS: [cur] con [q] haciendo el dúo [id]. Id estable:
  /// `duo-<aliado>` el de clase (como en v0.8.2) y `duo-<aliado>-<id>`
  /// los de armas.
  BattleAction _duoAction(Combatant cur, Combatant q, String id, DualDef du) {
    const mp = BattleEngine.dualMpCost;
    // Grouped turns (Por fases / Por bando / Por rondas): a partner who
    // already acted this turn can't join (the engine rejects it, `_dual`).
    final b = widget.battle;
    final spent = b.grouped && b.acted.contains(q.id);
    final silenced = cur.silenced > 0 || q.silenced > 0;
    final ok = !spent && !silenced && cur.mp >= mp && q.mp >= mp;
    final sum =
        (math.max(cur.attack, cur.magic) + math.max(q.attack, q.magic)) *
            du.power;
    final el = elementOfDual(du);
    final w = du.weapons;
    final pair = w == null
        ? '${protoEsc(kClasses[cur.classId]?.name ?? cur.classId ?? '?')} + '
            '${protoEsc(kClasses[q.classId]?.name ?? q.classId ?? '?')}'
        : '${protoEsc(cur.weaponType ?? '?')} + ${protoEsc(q.weaponType ?? '?')}';
    return BattleAction(
      id: w == null ? 'duo-${q.id}' : 'duo-${q.id}-$id',
      name: '${du.name} (+${protoEsc(q.name)})',
      value: '${hexSpan(w == null ? '#9fb4ff' : '#ffd166', '[$pair]')} '
          '${_est(cur, sum, all: true, crit: false)} ${_stTag(du.status)}',
      // Mismo camino que HABILIDADES: DsCost, alcance y resumen.
      mpCost: mp,
      reach: SkillReach.allFoes,
      summary: [
        hexSpan(SkillReach.allFoes.hex, _s.t('ui.combat.duo.all')),
        el.tr,
        hexSpan('#ffd166', '${jsRound(sum)}${_s.t('ui.combat.menu.each')}'),
        _stTag(du.status),
        _s.t('ui.combat.duo.mp_each', {'n': mp}),
      ].join(' · '),
      dual: true,
      description: '<b>★ ${du.name}</b> <span class="k">'
          '${_s.t('ui.combat.duo.kind', {
            'kind': w == null ? 'class' : 'weapon',
            'a': protoEsc(combatantName(cur)),
            'b': protoEsc(q.name)
          })}</span><br>'
          '${_s.t('ui.combat.duo.pair', {
            'kind': w == null ? 'class' : 'weapon',
            'pair': pair,
            'el': el.tr
          })}<br>'
          '${_s.t('ui.combat.duo.formula', {
            'x': fm(du.power),
            'sum': jsRound(sum)
          })}<br>'
          '${critLineMarkup(cur, sum, all: true)}<br>'
          '${statusApplicationMarkup(du.status)}<br>'
          '${_s.t('ui.combat.duo.cost_line', {
            'n': mp,
            'who': protoEsc(q.name)
          })}',
      reason: ok
          ? null
          : spent
              ? _s.t('ui.combat.duo.partner_acted', {'who': protoEsc(q.name)})
              : silenced
                  ? _s.t('ui.combat.duo.silenced')
              : _s.t('ui.combat.duo.need_mp', {'n': mp}),
      onSelect: ok
          ? () => _send(DualCommand(q.id, dualId: w == null ? null : id))
          : null,
    );
  }

  /// Una fila de HABILIDADES: costo en MP y Pulso, Instante, y el motivo
  /// si falta algo ([missing]).
  BattleAction _skillAction(
      SkillDef sk, Combatant cur, String? tg, List<String> missing,
      {String? separatorBefore}) {
    final ok = missing.isEmpty && !_duelUseless(sk);
    // Instante: ya encadenaste una en este turno, esta lo termina.
    final instant = sk.instant && !cur.chained;
    final miss = _duelUseless(sk)
        ? (
            all: [_s.t('ui.combat.duel.no_haste')],
            needs: [_s.t('ui.combat.duel.no_haste')]
          )
        : ok
        ? (all: const <String>[], needs: const <String>[])
        : localMissingLines(sk, cur, _foes.where((e) => e.id == tg).firstOrNull,
            foes: _foes);
    final lines = miss.all;
    // Condición especial (no el MP/Pulso que ya se ve en rojo): tooltip.
    final special = miss.needs;
    return BattleAction(
      disabledHint: special.isEmpty ? null : special.join('\n'),
      id: 'skill-${sk.id}',
      name: sk.tr,
      // Retrasa: sprite `icon_delay` después del nombre (ui-reform parte 7).
      delayed: sk.delay > 0,
      // Fila: etiquetas (INSTANTE, alcance) y costos del sistema de
      // diseño; la cifra va en el resumen del detalle.
      value: _skillInfo(sk, cur, crit: false).trim(),
      instant: instant,
      reach: skillReach(sk),
      breaker: sk.breaks,
      breakReady: sk.breaks &&
          (_foes.where((e) => e.id == tg).firstOrNull?.fissured ?? false),
      mpCost: sk.mp > 0 || sk.pulse == 0 ? sk.mp : null,
      pulseCost: sk.pulse > 0 ? sk.pulse : null,
      summary: skillSummaryMarkup(sk, cur),
      description: describeSkillMarkup(sk, cur) + _duelNote,
      // Una línea roja por condición que falta (arriba del detalle).
      reason: ok ? null : lines.join('\n'),
      separatorBefore: separatorBefore,
      // Precondición (objetivo Fisurado, stacks, vida baja…) cumplida.
      conditionReady: ok && sk.requires.isNotEmpty,
      // "Lista: …" del detalle: la precondición, o el Fisurado que quiebra.
      readyReason: sk.requires.isNotEmpty
          ? sk.requires.map((r) => r.tr).join(', ')
          : sk.breaks
              ? const SkillReq.targetFissured().tr
              : null,
      onSelect: !ok
          ? null
          : isTargetableHeal(sk)
              // Cura: con no muertos a la vista se elige a quién; si no,
              // va como siempre (al más herido o al grupo).
              ? () => _foes.any((e) => healCanTargetFoe(sk, e))
                  ? setState(() {
                      _healMode = sk;
                      _selected = 0;
                    })
                  : _send(SkillCommand(sk.id))
              : () => _send(SkillCommand(sk.id, targetId: tg)),
    );
  }

  /// Filas del submenú de la cura [sk]: el más herido (o el grupo), cada
  /// aliado vivo (si es de un blanco) y cada enemigo al que la cura daña (con el daño previsto).
  List<BattleAction> _healTargets(SkillDef sk, Combatant cur) {
    final b = widget.battle;
    final a = _heal(skillHealAmount(cur, sk));
    final mult = const ComboRulesDef().healFoeMult;
    return [
      BattleAction(
        id: 'heal-lowest',
        name: _s.t(
            sk.lowestAlly ? 'ui.combat.heal.lowest' : 'ui.combat.heal.party'),
        value: hexSpan('#7bed9f',
            '+$a${sk.lowestAlly ? '' : _s.t('ui.combat.menu.each')}'),
        description: _s.t(
            sk.lowestAlly
                ? 'ui.combat.heal.lowest_desc'
                : 'ui.combat.heal.party_desc',
            {'skill': protoEsc(sk.tr), 'n': a}),
        onSelect: () => _send(SkillCommand(sk.id)),
      ),
      for (final q in b.party)
        if (q.alive && sk.lowestAlly)
          BattleAction(
            id: 'heal-ally-${q.id}',
            name: q.id == cur.id
                ? _s.t('ui.combat.menu.me', {'name': protoEsc(q.name)})
                : protoEsc(q.name),
            value: hexSpan('#7bed9f', '+$a'),
            cost: hexSpan('#9fb4ff', '${q.hp}/${q.maxHp} HP'),
            description: _s.t('ui.combat.heal.ally_desc', {
              'skill': protoEsc(sk.tr),
              'who': protoEsc(q.name),
              'hp': q.hp,
              'max': q.maxHp,
              'n': a
            }),
            onSelect: () => _send(SkillCommand(sk.id, targetId: q.id)),
          ),
      for (final e in _foes)
        if (healCanTargetFoe(sk, e))
          BattleAction(
            id: 'heal-foe-${e.id}',
            name: protoEsc(combatantName(e, strings: _s)),
            value: hexSpan('#ff6b81', '−${healOnFoeDamage(a, e, mult: mult)}'),
            cost: hexSpan('#9fb4ff', '${e.hp}/${e.maxHp} HP'),
            description: _s.t('ui.combat.heal.foe_desc', {
              'skill': protoEsc(sk.tr),
              'who': protoEsc(combatantName(e, strings: _s)),
              'n': healOnFoeDamage(a, e, mult: mult)
            }),
            onSelect: () => _send(SkillCommand(sk.id, targetId: e.id)),
          ),
      BattleAction(
        id: 'back',
        name: _s.t('ui.combat.menu.back'),
        description: _s.t('ui.combat.menu.back_skills'),
        onSelect: () => setState(() {
          _healMode = null;
          _selected = 0;
        }),
      ),
    ];
  }

  /// Defender en ARMA (battle_attack_menu.md § 6): ½ daño, próximo turno
  /// × 0.7, +2 Pulso (+1 si ya defendió el turno anterior) y carga de ULT.
  BattleAction _defendAction(Combatant cur) {
    final pulse = cur.guardStreak
        ? BattleEngine.defendPulseRepeat
        : BattleEngine.defendPulse;
    final ult = BattleEngine.defendUlt.round();
    final hit = BattleEngine.defendHitUlt.round();
    return BattleAction(
      id: 'defend',
      name: _s.t('ui.combat.defend.name'),
      value: hexSpan('#74b9ff', _s.t('ui.combat.defend.half')),
      cost: hexSpan(kPulseHex, _s.t('ui.combat.defend.pulse', {'n': pulse})),
      summary: '${hexSpan('#74b9ff', _s.t('ui.combat.defend.half'))} · '
          '${hexSpan(kPulseHex, _s.t('ui.combat.defend.pulse', {
                    'n': pulse
                  }))} · '
          '${hexSpan('#ee70ad', '+$ult ULT')}',
      description: _s.t('ui.combat.defend.desc', {
        'pulse': pulse,
        'streak': '${cur.guardStreak}',
        'repeat': BattleEngine.defendPulseRepeat,
        'ult': ult,
        'hit': hit
      }),
      onSelect: () => _send(const DefendCommand()),
    );
  }

  /// Las categorías del menú de [cur] con sus acciones (las vacías no
  /// están). Cada acción con su id estable.
  List<BattleCategoryEntry> _entries(Combatant cur) {
    final b = widget.battle;
    final tg = target;
    final ult = ultimateOf(cur);
    final allies = b.party.where((q) => q.alive && q.id != cur.id).toList();
    final out = <BattleCategoryEntry>[];
    // MP, Pulso y precondiciones (combo_balance.md § 5.2): si falta algo,
    // el botón sale desactivado con "Necesita: …".
    final foes = _foes;
    final tgC = foes.where((e) => e.id == tg).firstOrNull;
    final defs = [
      for (final id in cur.skillIds)
        if (kSkills[id] case final sk?) sk,
    ];
    final instants = defs.where((s) => s.instant).toList();

    out.add(BattleCategoryEntry(BattleCategory.weapon, [
      BattleAction(
        id: 'attack',
        name: _s.t('ui.combat.attack.name'),
        value: _est(cur, cur.attack, crit: false),
        description: _attackDesc(cur),
        onSelect: () => _send(AttackCommand(targetId: tg)),
      ),
      // Defender con valor (battle_attack_menu.md § 6): fila 2 de ARMA,
      // así por teclado es `2` (una tecla al empezar el turno).
      _defendAction(cur),
      // Telaraña de la Matriarca: Atacar sobre un aliado atrapado lo libera.
      for (final q in allies)
        if (q.webbed)
          BattleAction(
            id: 'free-${q.id}',
            name: _s.t('ui.combat.free.name', {'who': protoEsc(q.name)}),
            cost: hexSpan('#edeff5', _s.t('ui.combat.free.cost')),
            description: _s.t('ui.combat.free.desc', {'who': protoEsc(q.name)}),
            onSelect: () => _send(AttackCommand(targetId: q.id)),
          ),
      // Las Instante viven en ARMA (battle_attack_menu.md § 6: "un
      // instante es más un ataque que una habilidad"), sin separador
      // (v0.20.6: ya llevan su etiqueta INSTANTE); el panel de la derecha
      // explica la regla (battle_presentation.md).
      for (final sk in instants)
        _skillAction(
            sk, cur, tg, SkillRequirements.missing(sk, cur, tgC, foes: foes)),
    ]));

    // HABILIDADES: las que terminan el turno (las Instante están en ARMA).
    final skills = [
      for (final sk in defs.where((s) => !s.instant))
        _skillAction(
            sk, cur, tg, SkillRequirements.missing(sk, cur, tgC, foes: foes)),
    ];
    if (skills.isNotEmpty) {
      out.add(BattleCategoryEntry(BattleCategory.skills, skills,
          badge: hexSpan('#9fb4ff', '${skills.length}')));
    }

    // Dúos (v0.8.3, combat.md § "Dúos"): por cada aliado vivo, el de
    // clase (si el par tiene) y los de armas de sus tipos de arma.
    final duos = [
      for (final q in allies)
        for (final id in dualIdsFor(kAllDuals, cur, q))
          if (kAllDuals[id] case final du?) _duoAction(cur, q, id, du),
    ];
    if (duos.isNotEmpty) {
      out.add(BattleCategoryEntry(BattleCategory.duos, duos,
          badge: hexSpan('#ffd166', '${duos.length}')));
    }

    if (ult != null) {
      final ready = cur.ult >= kUltCost && !ultSilenced(cur);
      out.add(BattleCategoryEntry(
          BattleCategory.ultimate,
          [
            BattleAction(
              id: 'ult',
              name: ult.tr,
              value: ult.dealsDamage
                  ? _est(
                      cur,
                      (ult.kind == SkillKind.magical ? cur.magic : cur.attack) *
                          ult.power,
                      all: ult.allTargets)
                  : hexSpan('#74b9ff', _s.t('ui.combat.menu.info.support')),
              ultCharge: cur.ult.floor(),
              reach: skillReach(ult),
              summary: skillSummaryMarkup(ult, cur),
              dual: true,
              description:
                  describeSkillMarkup(ult, cur, ultimate: true) + _duelNote,
              reason: ready
                  ? null
                  : _s.t(ultSilenced(cur)
                      ? 'ui.combat.ult.silenced'
                      : 'ui.combat.ult.not_ready'),
              onSelect:
                  ready ? () => _send(UltimateCommand(targetId: tg)) : null,
            ),
          ],
          badge:
              hexSpan(ready ? '#ee70ad' : '#a29bfe', '${cur.ult.floor()}%')));
    }

    // No items in a duel (docs/specs/tournament.md § 5.1).
    if (!b.isDuel) {
      out.add(BattleCategoryEntry(
        BattleCategory.items,
        [
          BattleAction(
            id: 'potion',
            name: _s.t('ui.combat.item.potion'),
            value: hexSpan('#7bed9f', '+45%'),
            count: cur.potions,
            reach: SkillReach.ally,
            summary:
                '${hexSpan(SkillReach.ally.hex, _s.t('ui.combat.item.to_ally'))} · '
                '${hexSpan('#7bed9f', '+45% HP')} · ${_s.t('ui.combat.item.revives')}',
            description: _s.t('ui.combat.item.potion_desc', {
              'burn': statusNameMarkup(StatusKind.burn),
              'poison': statusNameMarkup(StatusKind.poison)
            }),
            reason: cur.potions > 0 ? null : _s.t('ui.combat.item.none_left'),
            onSelect: cur.potions > 0
                ? () => setState(() {
                      _potMode = BattleItem.potion;
                      _selected = 0;
                    })
                : null,
          ),
          BattleAction(
            id: 'ether',
            name: _s.t('ui.combat.item.ether'),
            value: hexSpan('#74b9ff', '+50%'),
            count: cur.ethers,
            reach: SkillReach.ally,
            summary:
                '${hexSpan(SkillReach.ally.hex, _s.t('ui.combat.item.to_ally'))} · '
                '${hexSpan('#74b9ff', '+50% MP')}',
            description: _s.t('ui.combat.item.ether_desc'),
            reason: cur.ethers > 0 ? null : _s.t('ui.combat.item.none_left'),
            onSelect: cur.ethers > 0
                ? () => setState(() {
                      _potMode = BattleItem.ether;
                      _selected = 0;
                    })
                : null,
          ),
          // Éter (loot.md § 17.6): solo sobre un aliado caído.
          if (cur.aethers > 0)
            BattleAction(
              id: 'aether',
              name: _s.t('ui.combat.item.aether'),
              value: hexSpan('#ffd166', '100%'),
              count: cur.aethers,
              reach: SkillReach.ally,
              summary:
                  '${hexSpan(SkillReach.ally.hex, _s.t('ui.combat.item.to_fallen'))} · '
                  '${hexSpan('#ffd166', _s.t('ui.combat.item.full_revive'))}',
              description: _s.t('ui.combat.item.aether_desc', {
                'burn': statusNameMarkup(StatusKind.burn),
                'poison': statusNameMarkup(StatusKind.poison)
              }),
              reason: _anyDown ? null : _s.t('ui.combat.item.nobody_down'),
              onSelect: _anyDown
                  ? () => setState(() {
                        _potMode = BattleItem.aether;
                        _selected = 0;
                      })
                  : null,
            ),
        ],
        badge:
            hexSpan('#9fb4ff', 'x${cur.potions + cur.ethers + cur.aethers}')));
    }

    // Pasar turno (v0.8.3, combat.md § "Pasar turno"). AUTO nunca pasa.
    // Después de una Instante, la misma tecla termina el turno sin el
    // adelanto (combat.md § "Pulso e Instante").
    // Only what is useful in this turn mode (turn_modes.md § 6.1): the
    // timeline gets Pasar (or Terminar turno after an Instante); the
    // grouped modes get TERMINAR TURNO, and ESPERAR in Por rondas.
    final grouped = widget.battle.grouped;
    out.add(BattleCategoryEntry(BattleCategory.pass, [
      if (!grouped && cur.chained)
        BattleAction(
          id: 'pass',
          name: _s.t('ui.combat.pass.end_name'),
          cost: hexSpan('#9fb4ff', _s.t('ui.combat.pass.end_cost')),
          description: _s.t('ui.combat.pass.end_desc'),
          onSelect: () => _send(const PassCommand()),
        )
      else if (!grouped)
        BattleAction(
          id: 'pass',
          name: _s.t('ui.combat.pass.name'),
          cost: hexSpan('#9fb4ff', _s.t('ui.combat.pass.cost')),
          description: _s.t('ui.combat.pass.desc'),
          onSelect: () => _send(const PassCommand()),
        ),
      // Modos de turno (turn_modes.md § 6).
      if (grouped)
        BattleAction(
          id: 'endTurn',
          name: _s.t('ui.combat.pass.end_turn_name'),
          description: _s.t('ui.combat.pass.end_turn_desc'),
          onSelect: () => _send(const EndTurnCommand()),
        ),
      if (widget.battle.porRonda)
        BattleAction(
          id: 'wait',
          name: _s.t('ui.combat.pass.wait_name'),
          description: _s.t('ui.combat.pass.wait_desc'),
          reason: widget.battle.waited.contains(cur.id)
              ? _s.t('ui.combat.pass.waited')
              : null,
          onSelect: () => _send(const WaitCommand()),
        ),
    ]));
    // TUTORIAL (combat_tutorial.md § 4.1): solo lo del paso, el resto
    // desactivado con el motivo.
    final gate = widget.actionGate;
    if (gate == null) return out;
    return [
      for (final e in out)
        BattleCategoryEntry(
            e.category,
            [
              for (final a in e.actions)
                if (gate(a.id) case final why?)
                  BattleAction(
                    id: a.id,
                    name: a.name,
                    value: a.value,
                    cost: a.cost,
                    instant: a.instant,
                    delayed: a.delayed,
                    reach: a.reach,
                    mpCost: a.mpCost,
                    pulseCost: a.pulseCost,
                    ultCharge: a.ultCharge,
                    count: a.count,
                    summary: a.summary,
                    description: a.description,
                    dual: a.dual,
                    reason: why,
                    disabledHint: why,
                    onSelect: null,
                  )
                else
                  a,
            ],
            badge: e.badge),
    ];
  }

  /// Las acciones que se ven: los aliados de la poción elegida, o la
  /// página de la categoría (con `Más ▸` / `← Volver` si pasa de 9).
  List<BattleAction> _visible(Combatant cur) {
    final b = widget.battle;
    final item = _potMode;
    if (_healMode case final sk?) return _healTargets(sk, cur);
    if (item == BattleItem.aether) {
      return [
        for (final q in b.party)
          if (!q.alive && !q.isSummon)
            BattleAction(
              id: 'give-${q.id}',
              name: protoEsc(q.name),
              value: hexSpan(
                  '#ffd166', '+${q.maxHp}${_s.t('ui.combat.item.revive_tag')}'),
              cost: hexSpan('#9fb4ff', '0/${q.maxHp} HP'),
              description: _s.t('ui.combat.item.aether_for',
                  {'who': protoEsc(q.name), 'max': q.maxHp}),
              onSelect: () =>
                  _send(ItemCommand(BattleItem.aether, targetPlayerId: q.id)),
            ),
        BattleAction(
          id: 'back',
          name: _s.t('ui.combat.menu.back'),
          description: _s.t('ui.combat.menu.back_items'),
          onSelect: () => setState(() {
            _potMode = null;
            _selected = 0;
          }),
        ),
      ];
    }
    if (item != null) {
      final pot = item == BattleItem.potion;
      return [
        for (final q in b.party)
          if (pot || q.alive)
            BattleAction(
              id: 'give-${q.id}',
              name: q.id == cur.id
                  ? _s.t('ui.combat.menu.me', {'name': protoEsc(q.name)})
                  : protoEsc(q.name),
              value: hexSpan(pot ? '#7bed9f' : '#74b9ff',
                  '+${pot ? jsRound(q.maxHp * 0.45) : jsRound(q.maxMp * 0.5)}${!q.alive ? _s.t('ui.combat.item.revive_tag') : ''}'),
              cost: hexSpan(
                  '#9fb4ff',
                  pot
                      ? '${q.hp}/${q.maxHp} HP'
                      : '${q.mp.floor()}/${q.maxMp} MP'),
              description: pot
                  ? _s.t('ui.combat.item.potion_for', {
                      'who': protoEsc(q.name),
                      'hp': q.hp,
                      'max': q.maxHp,
                      'n': jsRound(q.maxHp * 0.45)
                    })
                  : _s.t('ui.combat.item.ether_for', {
                      'who': protoEsc(q.name),
                      'mp': q.mp.floor(),
                      'max': q.maxMp,
                      'n': jsRound(q.maxMp * 0.5)
                    }),
              onSelect: () => _send(ItemCommand(item, targetPlayerId: q.id)),
            ),
        BattleAction(
          id: 'back',
          name: _s.t('ui.combat.menu.back'),
          description: _s.t('ui.combat.menu.back_items'),
          onSelect: () => setState(() {
            _potMode = null;
            _selected = 0;
          }),
        ),
      ];
    }
    final entries = _entries(cur);
    final entry = entries.firstWhere((e) => e.category == _category,
        orElse: () => entries.first);
    // Más de 9 en una categoría: se pagina (las teclas llegan a 9).
    return battleMenuPage(
        // Las listas arriba (ui-reform parte 7): el índice del cursor y
        // las teclas 1-9 siguen este mismo orden.
        const <BattleAction>[], battleReadyFirst(entry.actions), const [],
        _page,
        more: (n) => BattleAction(
              id: 'more',
              name: _s.t('ui.combat.menu.more'),
              value: hexSpan('#9fb4ff', '+$n'),
              description: _s.t('ui.combat.menu.more_desc'),
              onSelect: () => setState(() {
                _page++;
                _selected = 0;
              }),
            ),
        back: BattleAction(
          id: 'page-back',
          name: _s.t('ui.combat.menu.back'),
          description: _s.t('ui.combat.menu.back_page'),
          onSelect: () => setState(() {
            _page = 0;
            _selected = 0;
          }),
        ));
  }

  /// Enemigo bajo el puntero (ficha del bestiario) y dónde está el
  /// puntero en la escena.
  String? _hoverId;
  Offset? _hoverAt;

  /// Actor de la franja de turnos bajo el mouse (sin ficha).
  String? _hoverSlot;

  /// Enemigo con la ficha abierta (tests).
  String? get hoveredEnemy => _hoverId;

  /// Actor señalado con el mouse, en la arena o en la franja de turnos:
  /// se resalta en las dos (battle_presentation.md § "Identificador de
  /// repetidos").
  String? get hoveredId => _hoverId ?? _hoverSlot ?? _hoverAlly;

  /// Aliado señalado con el mouse en la lista del grupo o en la arena.
  String? _hoverAlly;

  /// Grupo compacto (battle_presentation.md § "Grupo compacto"): sin
  /// compañeros propios (`FeatureFlags.soloParty` apagado o grupo de uno
  /// solo) abajo va solo la tarjeta propia y los demás, en la lista de la
  /// derecha de la arena.
  bool get compactParty => widget.companions.isEmpty;

  void _hoverRow(String? id) {
    if (id == _hoverAlly) return;
    setState(() => _hoverAlly = id);
  }

  void _hoverScene(Offset local) {
    final slot = _slotAt(local);
    final e = slot == null ? _foeAt(local) : null;
    final ally = slot == null && e == null ? _allyAt(local) : null;
    if (slot == _hoverSlot &&
        e?.id == _hoverId &&
        ally == _hoverAlly &&
        (e == null || _hoverAt == local)) {
      return;
    }
    setState(() {
      _hoverSlot = slot;
      _hoverAlly = ally;
      _hoverId = e?.id;
      _hoverAt = e == null ? null : local;
    });
  }

  /// Id del actor cuyo ícono de la franja de turnos está bajo [local].
  String? _slotAt(Offset local) {
    final f = scene.frame;
    if (f == null) return null;
    final v = local / f.geometry.scale;
    for (final s in BattleScenePainter.timelineSlots(
        f.battle, f.geometry.virtualWidth.toDouble(), f.geometry)) {
      if (s.rect.inflate(1).contains(v)) return s.id;
    }
    return null;
  }

  /// La ficha del enemigo bajo el mouse (o `null`).
  Widget? _hoverCard() {
    final best = widget.bestiary, at = _hoverAt;
    final hv = _foes.where((e) => e.id == _hoverId).firstOrNull;
    if (best == null || at == null || hv == null || hv.isPlayer) return null;
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomSingleChildLayout(
          delegate: PointerCardLayout(at),
          child: EnemyInfoCard(
              enemy: hv,
              bestiary: best,
              level: widget.enemyLevel,
              // Debilidades gratis (battle_attack_menu.md § 6): si la
              // ficha todavía dice "???", las muestra el estado en vivo.
              live: EnemyLiveInfo(
                  enemy: hv,
                  affinities: !hv.practice && !best.knows(hv.enemyType))),
        ),
      ),
    );
  }

  /// Clic en la escena: elige al enemigo vivo bajo el puntero.
  void _tapScene(Offset local) {
    // Un toque durante la cinemática de un dúo la saltea (v0.8.3).
    if (scene.skipDuo()) return;
    final e = _foeAt(local);
    if (e != null) setState(() => _target = e.id);
  }

  /// El enemigo vivo bajo [local] (coordenadas de la escena), o `null`.
  Combatant? _foeAt(Offset local) {
    final f = scene.frame;
    if (f == null) return null;
    final vp = SceneViewport(f.geometry.worldRect, scene.viewFor(f));
    if (!vp.area.contains(local)) return null;
    final w = vp.toWorld(local);
    final wx = w.dx, wy = w.dy;
    for (final e in _foes) {
      final p = f.layout.of(e.id);
      final type = widget.sprites.enemySpriteId(e.enemyType ?? '', e.phase);
      final img = widget.sprites?.enemy(type);
      final sc = (widget.sprites?.enemyScale(type) ?? 1) * (e.elite ? 1.45 : 1);
      final w = (img?.width ?? 16) * sc, h = (img?.height ?? 14) * sc;
      if ((wx - p.dx).abs() <= w / 2 + 4 &&
          wy >= p.dy - h - 4 &&
          wy <= p.dy + 4) {
        return e;
      }
    }
    return null;
  }

  /// El aliado bajo [local] (coordenadas de la escena), o `null`.
  String? _allyAt(Offset local) {
    final f = scene.frame;
    if (f == null) return null;
    final vp = SceneViewport(f.geometry.worldRect, scene.viewFor(f));
    if (!vp.area.contains(local)) return null;
    final w = vp.toWorld(local);
    for (final p in f.battle.party) {
      if (f.layout.boxOf(p.id).inflate(2).contains(w)) return p.id;
    }
    return null;
  }

  /// El jugador de este dispositivo: [BattleView.localId]; sin él
  /// (tests, previsualización), el de turno si puede actuar o el primero.
  Combatant? get _me {
    final party = widget.battle.party;
    for (final p in party) {
      if (p.id == widget.localId) return p;
    }
    final cur = widget.battle.current;
    if (widget.localId == null &&
        widget.canAct &&
        cur != null &&
        cur.isPlayer) {
      return cur;
    }
    return party.isEmpty ? null : party.first;
  }

  /// Alto de la barra de batalla (ventana de comandos + grupo) para una
  /// pantalla de alto [h] y el texto agrandado [textFactor]
  /// (`RetroType.factorOf`): más alta con texto grande; la escena se
  /// achica (los sprites son chicos).
  ///
  /// Con más de `BattlePartyBar.slotCount` en [partySize] (dos filas de
  /// tarjetas con ULT y AUTO de los compañeros, v0.13.1): + 9 % del
  /// alto, hasta 68 %.
  static double barHeight(double h,
      [double textFactor = 1, int partySize = 1, bool compact = false]) {
    final f = textFactor < 1 ? 1.0 : textFactor;
    final big = partySize > BattlePartyBar.slotCount;
    // Grupo compacto (v0.20.6): la tarjeta va a la izquierda del menú, en
    // la misma fila; sin la fila de abajo, la barra baja a 30 % (34 % con
    // texto grande) y la escena gana ese alto.
    final base = compact ? (f <= 1 ? 0.30 : 0.34) : 0.42;
    return math
        // Desde MUY GRANDE las etiquetas de 16 px (R1) piden más alto en
        // las tarjetas.
        .min(h * (base +
                0.08 * (f - 1) +
                (f >= 1.45 ? 0.01 : 0) +
                0.2 * math.max(0.0, f - 1.5) +
                (big ? 0.09 : 0)),
            h * (big ? 0.72 : 0.66))
        .clamp(math.min(260.0, h * 0.6), double.infinity);
  }

  /// Si hay un submenú abierto (el de pociones o una página del menú
  /// que no es la primera): `Esc` lo cierra en vez de abrir la pausa.
  bool get hasSubmenu => _picking || _page > 0;

  @override
  Widget build(BuildContext context) {
    scene.options = widget.sceneOptions;
    scene.strings = _s;
    if (widget.layout == null) {
      // Recarga en caliente del layout y las perillas (Editor → LAYOUT).
      return ListenableBuilder(
          listenable: widget.layoutCatalog ?? LayoutCatalog.instance,
          builder: (context, _) => _body(context));
    }
    return _body(context);
  }

  /// El layout de la batalla vigente (barra y perillas).
  LayoutDoc get _layoutDoc =>
      widget.layout ??
      (widget.layoutCatalog ?? LayoutCatalog.instance)
          .docFor(BattleBarLayout.spec);

  Widget _body(BuildContext context) {
    final b = widget.battle;
    return ColoredBox(
      color: ProtoColors.bg,
      // A recording takes no mouse: no hover card or tooltip shows
      // wherever the cursor rests (scene_director.md § 5).
      child: IgnorePointer(
        ignoring: CleanFrame.on.value,
        child: LayoutBuilder(builder: (context, cons) {
        final size = cons.biggest;
        // A clean recording frame: the scene over the whole window, no
        // command bar (scene_director.md § 5).
        final clean = CleanFrame.on.value;
        final bar = !clean || CleanFrame.menu.value;
        final barH = !bar
            ? 0.0
            : barHeight(size.height, RetroType.factorOf(context),
                compactParty ? 1 : b.party.length, compactParty);
        final me = _me;
        return Stack(
          children: [
            Column(
              children: [
                // La escena usa solo el alto que deja la barra: nunca
                // queda tapada.
                Expanded(child: _scene(b)),
                if (bar)
                SizedBox(
                  height: barH,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                        _margin, _margin, _margin, _margin),
                    child: _bar(b, me),
                  ),
                ),
              ],
            ),
            // Ficha del bestiario del enemigo bajo el mouse: sobre toda la
            // pantalla (la escena está arriba, mismas coordenadas), así una
            // ficha larga de jefe no se recorta.
            if (!clean)
              if (_hoverCard() case final card?) card,
            // La parte de pantalla de la ULT, encima también de la barra.
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: BattleOverlayPainter(scene)),
              ),
            ),
            // El cartel final espera a que termine la cinemática.
            if (b.outcome != null && !b.isDuel && !clean)
              ListenableBuilder(
                listenable: scene,
                builder: (context, _) => scene.ult != null || scene.holding
                    ? const SizedBox.shrink()
                    : _EndOverlay(outcome: b.outcome!),
              ),
          ],
        );
      })),
    );
  }

  Widget _scene(BattleState b) {
    return LayoutBuilder(builder: (context, cons) {
      // Las etiquetas crecen con el texto y la ventana (accessibility.md).
      final sprites = widget.sprites;
      Size enemySize(Combatant e) {
        final type = sprites.enemySpriteId(e.enemyType ?? '', e.phase);
        final img = sprites?.enemy(type);
        final sc = (sprites?.enemyScale(type) ?? 1) * (e.elite ? 1.45 : 1);
        return Size((img?.width ?? 16) * sc, (img?.height ?? 14) * sc);
      }

      BattleLayout layoutFor(SceneGeometry g) =>
          BattleLayout.compute(b, widget.arena,
              vw: g.virtualWidth, enemySize: enemySize);
      // Perillas de Editor → LAYOUT (battle_presentation.md § "Cámara y
      // encuadre", § "Textos flotantes").
      final doc = _layoutDoc;
      // A clean recording frame comes one step closer (scene_director.md
      // § 5): the fighters read big on a clip.
      final zoomOut = BattleBarLayout.spec
              .param(doc, BattleBarLayout.cameraZoomOut)
              .round() -
          (CleanFrame.on.value ? 2 : 0);
      final floatMargin =
          BattleBarLayout.spec.param(doc, BattleBarLayout.floatTopMargin);
      // Franja adaptable: la grande solo si no baja el zoom de la arena.
      // The log band's own row: its text line (never below Cuerpo, R1)
      // plus the timer box margins; the strip grows for it (v0.49.89).
      final logLine = _LogBand.lineMin(context);
      // A framed scene has no turn strip: the arena takes its room.
      final g = CleanFrame.scale != null
          ? SceneGeometry.fit(cons.biggest, strip: 0)
          : SceneGeometry.adaptive(cons.biggest,
          textFactor: RetroType.factorOf(context),
          logMin: (s) => _LogBand.bandFor(logLine, s),
          zoomOf: (g) =>
              layoutFor(g).frame(g, widget.arena, zoomOut: zoomOut).zoom);
      final layout = layoutFor(g);
      scene.frame = SceneFrame(
        battle: b,
        geometry: g,
        layout: layout,
        arena: widget.arena,
        sprites: widget.sprites,
        localId: widget.localId,
        targetId: widget.canAct ? target : null,
        highlightIds: {
          ...highlightedTargets,
          if (hoveredId case final h?) h,
        },
        hoverId: hoveredId,
        turnTimeLeft: widget.turnTimeLeft,
        turnLimit: widget.turnLimit,
        zoomOut: zoomOut,
        floatTopMargin: floatMargin,
      );
      scene.sync(
        battleId: widget.battleId,
        eventSeq: widget.eventSeq,
        events: widget.events,
        state: b,
        layout: layout,
      );
      final s = g.scale;
      final bossBar = zoneBossBar(_s, b, eco: widget.bossEco);
      final clean = CleanFrame.on.value;
      return ClipRect(
        child: Stack(
          children: [
            Positioned.fill(
              child: MouseRegion(
                onHover: (d) => _hoverScene(d.localPosition),
                onExit: (_) => _hoverScene(const Offset(-1e6, -1e6)),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => _tapScene(d.localPosition),
                  child: CustomPaint(painter: BattleScenePainter(scene)),
                ),
              ),
            ),
            if (!clean)
            Positioned(
              left: 0,
              top: (g.logTop * s).roundToDouble(),
              width: (g.virtualWidth * s).roundToDouble(),
              height: (g.logHeight * s).floorToDouble(),
              child: _LogBand(
                battle: b,
                turnTimeLeft: widget.turnTimeLeft,
                localId: widget.spectating ? null : widget.localId,
                scale: s,
              ),
            ),
            // REGISTRO EXTENDIDO: las líneas anteriores, debajo de la
            // banda y centradas (no tapan la barra del objetivo).
            if (!clean)
            if (widget.sceneOptions.extendedLog && _logHistory.isNotEmpty)
              Positioned(
                top: g.stripPx,
                left: g.virtualWidth * s * 0.25,
                width: g.virtualWidth * s * 0.5,
                child:
                    IgnorePointer(child: BattleLogHistory(lines: _logHistory)),
              ),
            // Grupo compacto: los demás aliados, a la derecha.
            if (!clean)
            if (compactParty && _others(b).isNotEmpty)
              Positioned(
                right: 6,
                top: g.stripPx + 6,
                bottom: 6,
                width: math.min(
                    BattleAllyList.width *
                        math.max(1.0, RetroType.factorOf(context)),
                    g.size.width * 0.3),
                child: BattleAllyList(
                  battle: b,
                  members: _others(b),
                  sprites: widget.sprites,
                  hoverId: hoveredId,
                  onHover: _hoverRow,
                ),
              ),
            // Phased zone boss (bosses.md § v0.50): its bar, top center.
            if (!clean)
            if (bossBar != null)
              Positioned(
                left: 0,
                right: 0,
                top: g.stripPx + 4,
                child: IgnorePointer(child: Center(child: bossBar)),
              ),
            // Action queue (turn_modes.md § 3.1): centered under the strip.
            if (!clean)
            if (widget.queue.isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                top: g.stripPx + (bossBar != null ? 76 : 4),
                child: Center(
                  child: BattleQueueRow(
                    entries: widget.queue,
                    title: _s.t('ui.combat.queue.title'),
                    cancelLabel: _s.t('ui.combat.queue.cancel'),
                    onCancel: widget.onCancelQueued,
                    onMove: widget.onMoveQueued,
                    onConfirm: widget.onConfirmQueue,
                    confirmLabel: _s.t('ui.combat.queue.confirm'),
                    moveLabel: _s.t('ui.combat.queue.move_up'),
                    agreed: widget.queueAgreed,
                  ),
                ),
              ),
            // El objetivo: nombre, vida y quiebre (arriba a la izquierda).
            if (!clean || CleanFrame.menu.value)
            if (_foes.where((e) => e.id == target).firstOrNull case final tg?)
              Positioned(
                left: 8,
                top: g.stripPx + 4,
                child: IgnorePointer(child: TargetBar(enemy: tg)),
              ),
          ],
        ),
      );
    });
  }

  /// Los aliados de la lista compacta: todos menos el propio.
  List<Combatant> _others(BattleState b) {
    final me = _me?.id;
    return [
      for (final p in b.party)
        if (p.id != me) p
    ];
  }

  /// La barra de abajo: la ventana de comandos (o de quién es el turno)
  /// y la barra del grupo.
  Widget _bar(BattleState b, Combatant? me) {
    // Grupo compacto (sin compañeros): la tarjeta propia va a la
    // izquierda del menú, en la misma fila (battle_presentation.md
    // § "Barra de abajo"). Con compañeros, la barra del grupo sigue
    // debajo.
    if (compactParty) {
      final card = me == null ? null : _partyBar(b, me);
      final row = _menu(card: card) ??
          BattleBarRow(
            layout: widget.layout,
            hooks: widget.layoutHooks,
            menuBorder: false,
            slots: {
              BattleBarLayout.card: (_) => card,
              BattleBarLayout.waiting: (_) => _waiting(b, me),
            },
          );
      return row;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _menu() ?? _waiting(b, me)),
        const SizedBox(height: _margin),
        _partyBar(b, me),
      ],
    );
  }

  Widget _partyBar(BattleState b, Combatant? me) {
    if (compactParty) {
      // A la izquierda del menú: arriba y con scroll si el alto no
      // alcanza; si es angosta, las cifras van arriba de las barras.
      return LayoutBuilder(
          key: const ValueKey('battle-card'),
          builder: (context, box) => SingleChildScrollView(
              child: _partyBarOf(b, me,
                  stackBars: box.maxWidth < RetroType.em(context, 12) + 150)));
    }
    return _partyBarOf(b, me);
  }

  Widget _partyBarOf(BattleState b, Combatant? me, {bool stackBars = false}) {
    return BattlePartyBar(
      stackBars: stackBars,
      battle: b,
      localId: me?.id,
      sprites: widget.sprites,
      turnTimeLeft: widget.turnTimeLeft,
      points: me == null ? 0 : widget.pendingPoints[me.id] ?? 0,
      companions: widget.companions,
      auto: widget.auto,
      onAuto: widget.onAuto,
      onlyLocal: compactParty,
    );
  }

  /// Fuera de mi turno: de quién es el turno y cuándo me toca.
  Widget _waiting(BattleState b, Combatant? me) {
    final cur = b.current;
    final String who;
    if (cur == null) {
      who = hexSpan('#7d8bc4', '…');
    } else if (cur.id == me?.id && !widget.spectating) {
      who = '<b>${_s.t('ui.combat.turn.yours')}</b>';
    } else if (widget.companions.contains(cur.id)) {
      // Compañero con AUTO (sin AUTO se abre la ventana de comandos).
      who = _s.t('ui.combat.turn.companion', {
        'name': protoEsc(combatantName(cur)),
        'auto': '${widget.auto.contains(cur.id)}'
      });
    } else if (cur.isPlayer) {
      who = '<b>${_s.t('ui.combat.turn.of', {'name': protoEsc(combatantName(cur))})}</b>';
    } else {
      who = '<b style="color:#ff6b81">${_s.t('ui.combat.turn.of', {
            'name': protoEsc(combatantName(cur))
          })}</b>';
    }
    var mine = '';
    if (me != null && cur?.id != me.id && !widget.spectating) {
      final i = predictTurns(b, turnWindow(b)).indexOf(me.id);
      if (!me.alive) {
        mine = hexSpan('#7d8bc4', _s.t('ui.combat.turn.knocked_out'));
      } else if (i >= 0) {
        mine = hexSpan('#7d8bc4', _s.t('ui.combat.turn.yours_in', {'n': i}));
      }
    }
    return BattleBarPanel(
      key: const ValueKey('battle-waiting'),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              bossMechanicRow(_s, b),
              ProtoText(who,
                  style: DsText.title(), textAlign: TextAlign.center),
              if (mine.isNotEmpty) ...[
                const SizedBox(height: 8),
                ProtoText(mine, textAlign: TextAlign.center),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// La ventana de comandos: solo en el turno del jugador local (el
  /// prototipo la oculta en cualquier otro momento).
  Widget? _menu({Widget? card}) {
    final cur = widget.battle.current;
    if (!widget.canAct || cur == null || !cur.isPlayer) return null;
    final entries = _entries(cur);
    if (!entries.any((e) => e.category == _category)) {
      _category = entries.first.category;
    }
    final visible = _visible(cur);
    if (_selected >= visible.length) {
      _selected = visible.isEmpty ? 0 : visible.length - 1;
    }
    final tg = _foes.where((e) => e.id == target).firstOrNull;
    final String? header = switch (_potMode) {
      BattleItem.potion => _s.t('ui.combat.pick.potion', {
          'burn': statusNameMarkup(StatusKind.burn),
          'poison': statusNameMarkup(StatusKind.poison)
        }),
      BattleItem.ether => _s.t('ui.combat.pick.ether'),
      BattleItem.aether => _s.t('ui.combat.pick.aether'),
      _ when _healMode != null =>
        _s.t('ui.combat.pick.heal', {'skill': protoEsc(_healMode!.name)}),
      // Después de una Instante el turno sigue (combat.md).
      _ => cur.chained
          ? hexSpan(kInstantHex, _s.t('ui.combat.pick.chained'))
          : null,
    };
    final targetLine = tg == null
        ? ''
        : '${_s.t('ui.combat.target.line', {'name': protoEsc(combatantName(tg, strings: _s))})} '
            '<span class="k">${tg.hp}/${tg.maxHp} HP</span>'
            '${breakInfoMarkup(tg)}'
            // Familia y debilidades, solo si ya se lo mató (bestiary.md).
            '${tg.practice ? ' · ${familyShortMarkup(null, family: EnemyFamily.training)}' : widget.bestiary?.knows(tg.enemyType) ?? false ? ' · ${familyShortMarkup(tg.enemyType)}' : ''}';
    return BattleCommandWindow(
      actorName: widget.companions.contains(cur.id)
          ? _s.t('ui.combat.turn.companion_actor', {'name': cur.name})
          : _s.t('ui.combat.turn.your_actor', {'name': cur.name}),
      categories: entries,
      category: _category,
      visible: visible,
      selected: _selected,
      header: header,
      target: targetLine,
      resources:
          '<span style="color:#74b9ff">${_s.t('ui.combat.stat.mp')} ${cur.mp.floor()}/${cur.maxMp}</span>'
          ' · <span style="color:${ultReady(cur) ? '#ee70ad' : '#a29bfe'}">'
          '${_s.t('ui.combat.stat.ult')} ${cur.ult.floor()}%</span>',
      extra: bossMechanicRow(_s, widget.battle),
      mp: cur.mp,
      pulse: cur.pulse,
      card: card,
      layout: widget.layout,
      layoutHooks: widget.layoutHooks,
      onCategory: selectCategory,
      onHoverAction: (i) {
        if (i != _selected) setState(() => _selected = i);
      },
    );
  }
}

// ----------------------------------------------------------------------
// Piezas
// ----------------------------------------------------------------------

/// Banda del log (`txt(B.log, ...)` en blanco) y `drawTurnLabel` (caja
/// negra a la derecha con `TÚ 25s`, dorado o `#ff6b81` con ≤ 10 s).
class _LogBand extends StatelessWidget {
  const _LogBand({
    required this.battle,
    required this.turnTimeLeft,
    required this.localId,
    required this.scale,
  });

  final BattleState battle;
  final double? turnTimeLeft;
  final String? localId;
  final double scale;

  /// Smallest font px of the band's text: Cuerpo (R1) or 1 em.
  static double lineMin(BuildContext context) => math.max(
      MediaQuery.textScalerOf(context).scale(DsText.body().fontSize ?? 16),
      RetroType.em(context, 1));

  /// Screen px the band needs for a [line] px text: the line (1.25) and
  /// 2 px. Grows the strip only when the text really needs it (every
  /// virtual px can cost a whole arena zoom step).
  static double bandFor(double line, double scale) => line * _line + 2;

  static const _line = 1.25;

  @override
  Widget build(BuildContext context) {
    final cur = battle.current;
    final left = turnTimeLeft;
    final showTimer = left != null && cur != null && cur.isPlayer;
    final who = cur == null
        ? ''
        : cur.id == localId
            ? combatStrings(context).t('ui.combat.turn.you_short')
            : (cur.name.length > 6 ? cur.name.substring(0, 6) : cur.name);
    // La banda tiene el alto de la escena (16 px virtuales): su texto no
    // crece con el ajuste (sigue nítido); el log completo está en la
    // ventana de comandos y el detalle en las tarjetas. Nunca baja de
    // Cuerpo (R1, ui-reform parte 7): ni el anuncio ni el reloj.
    final body = DsText.body();
    final bodyPx = MediaQuery.textScalerOf(context).scale(body.fontSize ?? 16);
    return MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: RetroType.fixedScaler(context)),
      child: LayoutBuilder(builder: (context, box) {
        final log = retroText(battleLogText(battle.logLine));
        // La caja del reloj crece si el texto no entra (tamaño del texto).
        // Press Start al múltiplo de 8 que entra en la banda (el reloj y,
        // si cabe en una línea, el log).
        // Fits with the timer box margins: nothing is clipped.
        final bandPx = math.max(
            8.0,
            ((box.maxHeight - 2) / _line / 8).floor() * 8.0);
        final timerPx = math.max(lineMin(context), bandPx);
        final timerW = math.max(82 * scale, 7 * timerPx + 8);
        final labelW = showTimer ? timerW + 2 * scale : 0.0;
        // Press Start al múltiplo de 8 más grande que entra en el alto de
        // la banda (16 px virtuales × la escala de la escena: 16 a
        // 1280×720, 24 a 1920×1080) y en una línea; si no entra, el texto
        // de lectura.
        final room = box.maxWidth - labelW - 16;
        var px = bandPx;
        while (px >= 16 && px * log.length > room) {
          px -= 8;
        }
        // Press Start solo si no queda más chico que Cuerpo (R1).
        final big = px >= 16 && px >= bodyPx && log.length <= 52;
        return Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Center(
                  child: Text(
                    log,
                    key: const ValueKey('battle-log-band-text'),
                    // Una línea y al alto de la banda (16 px virtuales):
                    // si no entra a lo ancho, termina en "…".
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    textScaler: TextScaler.noScaling,
                    // Los glifos de respaldo (→) no agrandan la línea.
                    strutStyle: StrutStyle(
                        fontSize: big ? px : bodyPx,
                        height: 1.25,
                        forceStrutHeight: true),
                    style: TextStyle(
                        fontFamilyFallback: RetroType.bodyFallback,
                        fontFamily: big
                            ? RetroType.pixelFamily
                            : body.fontFamily,
                        fontSize: big ? px : bodyPx,
                        height: 1.25,
                        // Round / turn announcement: subtitle role.
                        color: DsColors.textSubtitle),
                  ),
                ),
              ),
            ),
            if (showTimer)
              Container(
                width: timerW,
                // Full band height: the glyphs are never clipped.
                margin: EdgeInsets.only(right: 2 * scale),
                color: ProtoColors.bg,
                alignment: Alignment.center,
                child: Text(
                  retroText('$who ${left.ceil().clamp(0, 99)}s'),
                  key: const ValueKey('battle-turn-timer'),
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  // A fixed line: the glyphs never get clipped.
                  strutStyle: StrutStyle(
                      fontSize: timerPx,
                      height: _line,
                      forceStrutHeight: true),
                  style: TextStyle(
                    fontFamily: RetroType.pixelFamily,
                    fontSize: timerPx,
                    height: _line,
                    // Key role (gold); danger with ≤ 10 s.
                    color: left <= 10 ? DsColors.danger : DsColors.textKey,
                  ),
                ),
              ),
          ],
        );
      }),
    );
  }
}

/// Las líneas anteriores del log de batalla (REGISTRO EXTENDIDO,
/// accessibility.md § 9.7): caja del fondo del tema, la más nueva abajo
/// y más clara; texto de lectura (sigue el tamaño y la fuente).
class BattleLogHistory extends StatelessWidget {
  const BattleLogHistory({super.key, required this.lines});

  /// La más vieja primero.
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('battle-log-history'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: ProtoColors.bg.withValues(alpha: 0.8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, l) in lines.indexed)
            Text(retroText(l),
                key: ValueKey('battle-log-line-$i'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: RetroType.style(RetroType.small,
                    color: i == lines.length - 1
                        ? DsColors.textPrimary
                        : DsColors.textSecondary)),
        ],
      ),
    );
  }
}

class _EndOverlay extends StatelessWidget {
  const _EndOverlay({required this.outcome});

  final BattleOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ColoredBox(
      color: ProtoColors.bg.withValues(alpha: 0.35),
      child: Center(
        child: RetroPanel(
          selected: true,
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                combatStrings(context).t(outcome.victory
                    ? 'ui.combat.end.victory'
                    : 'ui.combat.end.defeat'),
                style: text.displayLarge?.copyWith(
                  color: outcome.victory ? ProtoColors.gold : ProtoColors.red,
                  shadows: const [
                    Shadow(
                        color: ProtoColors.titleShadow, offset: Offset(3, 3)),
                  ],
                ),
              ),
              if (outcome.victory) ...[
                const SizedBox(height: 24),
                Text(
                    retroText(combatStrings(context).t('ui.combat.end.reward',
                        {'xp': outcome.xp, 'credits': outcome.credits})),
                    style: const TextStyle(color: DsColors.reward)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One entry of the action queue as the HUD shows it.
class BattleQueueEntry {
  const BattleQueueEntry(this.id, this.name, this.glyph, {this.mine = false});
  final String id;
  final String name;

  /// Small action mark (attack, skill, item...): an inline sprite tag
  /// (`<icon id="attack">`, ui-reform part 8).
  final String glyph;

  /// Controlled by this device: it can be withdrawn.
  final bool mine;
}

/// Action mark of a command for the queue row.
String battleQueueGlyph(BattleCommand c) => switch (c) {
      AttackCommand() => '<icon id="attack">',
      SkillCommand() => '<icon id="skill">',
      UltimateCommand() => '<icon id="star">',
      DualCommand() => '<icon id="dual">',
      ItemCommand() => '<icon id="item">',
      DefendCommand() => '<icon id="defend">',
      PassCommand() || EndTurnCommand() || WaitCommand() => '<icon id="caret_right">',
    };

/// The action queue row (turn_modes.md § 3.1): "Queued" + each entry in
/// order; own entries carry a button to withdraw them.
class BattleQueueRow extends StatelessWidget {
  const BattleQueueRow({
    super.key,
    required this.entries,
    required this.title,
    required this.cancelLabel,
    this.onCancel,
    this.onMove,
    this.onConfirm,
    this.confirmLabel = '',
    this.moveLabel = '',
    this.agreed,
  });

  final List<BattleQueueEntry> entries;
  final String title;
  final String cancelLabel;
  final void Function(String id)? onCancel;

  /// Moves an entry to another position (◀ = one earlier).
  final void Function(String id, int to)? onMove;

  /// Agrees the order; `null` = no button.
  final VoidCallback? onConfirm;
  final String confirmLabel;
  final String moveLabel;

  /// (agreed, needed) humans of the block.
  final (int, int)? agreed;

  static String _agreedText(int ok, int need) => '<icon id="check"> $ok/$need';
  static String _bracket(String s) => '[$s]';

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: DsColors.surface.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ProtoText(title),
            for (var i = 0; i < entries.length; i++) ...[
              const SizedBox(width: 8),
              if (i > 0 && onMove != null)
                Tooltip(
                  message: moveLabel,
                  child: GestureDetector(
                    key: ValueKey('queue-up-${entries[i].id}'),
                    onTap: () => onMove!(entries[i].id, i - 1),
                    child: const Padding(
                      padding: EdgeInsets.only(right: 3),
                      child: DsUiIcon(DsIcon.back),
                    ),
                  ),
                ),
              ProtoText('${i + 1}. ${entries[i].glyph} '
                  '${protoEsc(entries[i].name)}'),
              if (entries[i].mine && onCancel != null)
                Tooltip(
                  message: cancelLabel,
                  child: GestureDetector(
                    key: ValueKey('queue-cancel-${entries[i].id}'),
                    onTap: () => onCancel!(entries[i].id),
                    child: const Padding(
                      padding: EdgeInsets.only(left: 3),
                      child: DsUiIcon(DsIcon.close),
                    ),
                  ),
                ),
            ],
            if (agreed case (final ok, final need)) ...[
              const SizedBox(width: 8),
              ProtoText(_agreedText(ok, need)),
            ],
            if (onConfirm != null) ...[
              const SizedBox(width: 8),
              GestureDetector(
                key: const ValueKey('queue-confirm'),
                onTap: onConfirm,
                child: ProtoText(_bracket(protoEsc(confirmLabel))),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
