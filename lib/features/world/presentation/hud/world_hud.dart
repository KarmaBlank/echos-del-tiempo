import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import 'trade_event_banner.dart';
import '../../../../app/theme/action_box.dart';
import 'tourney_widgets.dart';
import '../../../../app/theme/proto_colors.dart';
import '../../../../app/theme/retro_bar.dart';
import '../../../../app/theme/retro_text.dart';
import '../../../../app/theme/retro_theme.dart';
import '../../../../app/widgets/pixel_icon.dart';
import '../../../../core/layout/layout_doc.dart';
import '../../../../game_engine/models/battle_command.dart' show BattleItem;
import '../../../../game_engine/rules/quest_track_rules.dart';
import '../../../../game_engine/data/biomes_catalog.dart' show biomeLayout, kBiomes;
import '../../../../game_engine/rules/biome_regions.dart' show BiomeLayout;
import '../../../../game_engine/rules/map_discovery_rules.dart';
import '../../../../game_engine/rules/mining_rules.dart';
import '../../../../game_engine/rules/home_interior_rules.dart';
import '../../../../game_engine/models/game_map.dart';
import '../../../../game_engine/models/game_session.dart';
import '../../../../game_engine/models/loot_filter.dart';
import '../../../../game_engine/rules/progression_rules.dart';
import '../../../../game_engine/rules/world_rules.dart';
import '../../../../game_engine/data/trials_catalog.dart';
import '../../../ascension/domain/ascension_text.dart';
import '../../../build_planner/presentation/build_feed.dart';
import '../../../missions/domain/mission_text.dart';
import '../session_controller.dart';
import '../session_view.dart';
import '../../../missions/presentation/vote_panel.dart';
import '../../../settings/presentation/settings_menu.dart';
import '../map/loot_painter.dart';
import '../map/map_game.dart';
import '../../../../core/settings/game_settings.dart';
import '../../../../core/settings/notices.dart';
import '../../../../core/settings/settings_providers.dart';
import '../../../characters/domain/unused_points.dart';
import '../../../characters/domain/xp_text.dart';
import 'chat_box.dart';
import 'exploration_lines.dart';
import 'full_map.dart';
import 'loot_feed.dart';
import 'minimap.dart';
import 'potion_shortcuts.dart';
import 'day_clock.dart';
import 'tool_hud.dart';
import 'tracked_quests_hud.dart';
import 'update_notice.dart';
import 'unused_points_notice.dart';
import '../world_strings.dart';
import 'tutorial_invite.dart';
import '../../../combat/presentation/game_sprites.dart';
import 'world_hud_layout.dart';

/// `m:ss` con minutos de dos dígitos (`mm:ss` del HUD del prototipo).
String clockText(double seconds) {
  final s = seconds.floor();
  return '${(s ~/ 60).toString().padLeft(2, '0')}:'
      '${(s % 60).toString().padLeft(2, '0')}';
}

/// HUD del mapa (docs/specs/exploration.md § "HUD", ui_reform.md § 4.2):
/// el marco del mundo con sus tres bandas alrededor del mapa
/// ([WorldHudFrame], que arma [WorldHudLayout]) y, encima del mapa, solo
/// avisos breves y tooltips (R9).
///
/// Cada pieza se arma sola cuando cambia lo que muestra ([HudPiece]):
/// el HUD entero no se rearma por tick.
class WorldHud extends StatelessWidget {
  const WorldHud({
    super.key,
    this.view,
    required this.controller,
    this.onExit,
    this.onMenu,
    this.chatFocus,
    this.onChatDone,
    this.layout,
  });

  /// La vista inicial (tests sin controlador conectado); el resto sale
  /// de [controller].
  final SessionView? view;
  final SessionController controller;

  /// Volver al título (solo en el lobby).
  final VoidCallback? onExit;

  /// Abre el menú de pausa (`≡ MENÚ [ESC]`); sin él no hay botón.
  final VoidCallback? onMenu;

  /// Foco del campo de chat (sin él no se muestra el campo).
  final FocusNode? chatFocus;

  /// Se terminó de escribir: el foco vuelve al juego.
  final VoidCallback? onChatDone;

  /// Layout fijo (Editor); `null` = el del catálogo.
  final LayoutDoc? layout;

  /// Lo que ve el HUD ahora.
  SessionView? get current => controller.view ?? view;

  @override
  Widget build(BuildContext context) => DefaultTextStyle.merge(
        style: Theme.of(context).textTheme.bodySmall!,
        child: WorldHudFrame(
          doc: layout,
          slots: {
            WorldHudLayout.menu: (_) => HudMenu(hud: this),
            WorldHudLayout.statusChips: (_) => HudStatus(hud: this),
            WorldHudLayout.clock: (_) => HudClock(hud: this),
            WorldHudLayout.party: (_) => HudParty(hud: this),
            WorldHudLayout.minimap: (_) => HudMinimap(hud: this),
            WorldHudLayout.objectives: (_) => HudObjectives(hud: this),
            WorldHudLayout.chat: (_) => HudChat(hud: this),
            WorldHudLayout.quickbar: (_) => HudQuickbar(hud: this),
            WorldHudLayout.selfBars: (_) => HudSelfBars(hud: this),
          },
          overlay: HudNotices(hud: this),
        ),
      );

  /// Knob [key] of the layout in use.
  double knob(String key) =>
      WorldHudLayout.param(layout ?? WorldHudLayout.doc(), key);
}

/// Key compared element by element (lists inside records are not).
@immutable
class _K {
  const _K(this.v);
  final List<Object?> v;

  @override
  bool operator ==(Object other) =>
      other is _K && other.v.length == v.length && _eq(other.v);

  bool _eq(List<Object?> o) {
    for (var i = 0; i < v.length; i++) {
      if (o[i] != v[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(v);
}

/// A piece of the HUD (organism of a band slot): it listens to the
/// controller and rebuilds only when [keyOf] changes (ui_reform.md §
/// "Rendimiento": the bands do not rebuild per tick).
abstract class HudPiece extends StatefulWidget {
  const HudPiece({super.key, required this.hud});

  final WorldHud hud;
  SessionController get controller => hud.controller;

  /// Everything the piece shows; equal keys → no rebuild.
  Object? keyOf(SessionView v);

  Widget buildPiece(BuildContext context, SessionView v);

  @override
  State<HudPiece> createState() => _HudPieceState();
}

class _HudPieceState extends State<HudPiece> {
  Object? _key;
  void Function()? _remove;

  void _listen() {
    _remove?.call();
    final c = widget.controller;
    _remove = c.mounted
        ? c.addListener((_) {
            final v = widget.hud.current;
            if (!mounted || v == null) return;
            final k = widget.keyOf(v);
            if (k != _key) setState(() => _fresh = true);
          }, fireImmediately: false)
        : null;
  }

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(HudPiece old) {
    super.didUpdateWidget(old);
    if (!identical(old.controller, widget.controller)) _listen();
    if (!identical(old.hud, widget.hud)) _fresh = true;
  }

  @override
  void dispose() {
    _remove?.call();
    super.dispose();
  }

  // The last build: reused when the parent rebuilds with the same HUD
  // and nothing the piece shows changed (no work below it).
  Widget? _built;
  bool _fresh = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _fresh = true;
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.hud.current;
    if (v == null) return const SizedBox.shrink();
    final k = widget.keyOf(v);
    final reuse = !_fresh && _built != null && k == _key;
    _key = k;
    _fresh = false;
    return reuse ? _built! : (_built = widget.buildPiece(context, v));
  }
}

/// [UnusedPoints] comparable.
(int, int, int, int) _unusedKey(UnusedPoints u) =>
    (u.attributes, u.tree, u.ascension, u.companionTotal);

/// Puntos sin usar del jugador local (atributos, árbol, ascensión).
/// Con party jugando solo, más los de cada compañero (solo_party.md
/// § 6.3).
UnusedPoints hudUnused(SessionView view, SessionController controller) {
  final s = view.session;
  final me = s.players[view.localId];
  if (me == null) return UnusedPoints.none;
  final rules = controller.engine.progression;
  final own = UnusedPoints.of(me.profile, rules);
  if (view.companions.isEmpty) return own;
  return own.withCompanions([
    for (final id in view.companions)
      if (s.players[id] case final p?)
        (p.name, UnusedPoints.of(p.profile, rules).total),
  ]);
}

/// Nombre de la misión en curso: la zona si es de zona.
String missionNameOf(SessionController controller, GameSession s, Strings str) {
  final m = s.mission;
  if (m == null) return '';
  final cat = controller.engine.catalog;
  // Eco: `Eco T7 · Grieta Ígnea` (docs/specs/ecos_atlas.md § 4).
  final eco = s.eco;
  if (eco != null && m.missionId == 'eco') {
    final z = cat.zone(eco.zone);
    return str.t('ui.missions.hud.eco_name', {
      'tier': eco.tier,
      'zone': z == null ? '' : zoneNameText(str, z),
    });
  }
  // Prueba del Tiempo (docs/specs/ascension.md § 1).
  final trial = trialDef(s.trial);
  if (trial != null && m.missionId == 'trial') {
    return str.t('ui.missions.hud.trial_name', {'roman': trial.roman});
  }
  final z = cat.zone(m.zone);
  if (z != null) return zoneNameText(str, z);
  final md = cat.mission(m.missionId);
  return md == null ? m.missionId : missionNameText(str, md);
}

// ------------------------------------------------------------ top band

/// `≡ MENÚ` and the screens (`< TITULO` in the lobby, ALIJO, DIARIO,
/// EDITAR CASA, PARTY, PERSONAJE `+N`) and SALIR DE LA MAZMORRA. Fixed
/// slot: the pause and the settings are always reachable.
class HudMenu extends HudPiece {
  const HudMenu({super.key, required super.hud});

  @override
  Object? keyOf(SessionView v) {
    final s = v.session;
    return _K([
      s.mode,
      controller.canEditParty,
      HomeInteriorRules.isHome(s.place),
      controller.cannotEditHome,
      controller.stashBlock == null,
      controller.isRun,
      controller.canLeaveDungeon,
      v.companions.length,
      _unusedKey(hudUnused(v, controller)),
    ]);
  }

  @override
  Widget buildPiece(BuildContext context, SessionView view) {
    final s = view.session;
    final onExit = hud.onExit, onMenu = hud.onMenu;
    final gap = SizedBox(width: DsSpace.xs);
    return Row(
      key: const ValueKey('hud-menu'),
      mainAxisSize: MainAxisSize.min,
      children: [
        if (s.mode == SessionMode.lobby && onExit != null) ...[
          DsButton(context.t('ui.world.hud.to_title'),
              key: const ValueKey('hud-exit'),
              size: DsButtonSize.band,
              onPressed: onExit),
          gap,
        ],
        if (onMenu != null) PauseMenuButton(onPressed: onMenu, size: DsButtonSize.band),
        // INVENTARIO [I]: its own MENU entry (ux_journey decision 1).
        if (s.mode != SessionMode.battle) ...[
          gap,
          DsButton(context.t('ui.world.hud.inventory'),
              key: const ValueKey('hud-inventory'),
              size: DsButtonSize.band,
              onPressed: controller.toggleInventory),
        ],
        // Alijo de la cuenta, fuera de batalla (characters.md § 3.2).
        if (controller.stashBlock == null) ...[
          gap,
          DsButton(context.t('ui.world.hud.stash'),
              key: const ValueKey('hud-stash'),
              size: DsButtonSize.band,
              onPressed: controller.toggleStash),
        ],
        // DIARIO de encargos (roles.md § 8.1), fuera de la Travesía.
        if (!controller.isRun && s.mode != SessionMode.battle) ...[
          gap,
          DsButton(context.t('ui.world.hud.journal'),
              key: const ValueKey('hud-journal'),
              size: DsButtonSize.band,
              onPressed: controller.toggleJournal),
        ],
        // EDITAR CASA, always inside the player house (player_house.md
        // § 8.3); grey with the reason.
        if (HomeInteriorRules.isHome(s.place)) ...[
          gap,
          DsButton(context.t('ui.town.home.edit.button'),
              key: const ValueKey('hud-edit-home'),
              size: DsButtonSize.band,
              kind: DsButtonKind.primary,
              tooltip: controller.cannotEditHome,
              onPressed: controller.cannotEditHome == null
                  ? controller.enterHomeEdit
                  : null),
        ],
        // Party jugando solo, en el pueblo (solo_party.md § 2.3).
        if (controller.canEditParty) ...[
          gap,
          DsButton(
              context.t('ui.world.hud.party', {'n': view.companions.length + 1}),
              key: const ValueKey('hud-party'),
              size: DsButtonSize.band,
              onPressed: controller.toggleParty),
        ],
        // `PERSONAJE [TAB]` siempre; con `+N` si hay puntos sin usar
        // (passive_tree_v4.md § 7, v0.49.20).
        gap,
        Consumer(
          builder: (context, ref, _) => UnusedPointsButton(
            points: hudUnused(view, controller),
            reduceMotion: ref.watch(
                gameSettingsProvider.select((g) => g.reduceMotion)),
            onPressed: controller.toggleCharacter,
            size: DsButtonSize.band,
          ),
        ),
        // Arriba queda SALIR DE LA MAZMORRA (exploration.md § "HUD").
        if (controller.canLeaveDungeon) ...[
          gap,
          DsButton(context.t('ui.world.hud.leave_dungeon'),
              key: const ValueKey('hud-leave-dungeon'),
              size: DsButtonSize.band,
              onPressed: controller.leaveDungeon),
        ],
      ],
    );
  }
}

/// `Preparación` del lobby (la línea de misión de antes): solo en la
/// preparación; en misión, zona, piso y objetivos van en la banda del
/// costado.
String? missionBarText(SessionView view, Strings str) =>
    view.session.mode == SessionMode.prep ? str.t('ui.missions.hud.prep') : null;

/// StatusChips (ui_reform.md § 4.1): gold, the mission time, the
/// preparation, the room's turn timer and the room code.
class HudStatus extends HudPiece {
  const HudStatus({super.key, required super.hud});

  @override
  Object? keyOf(SessionView v) {
    final s = v.session;
    return (
      v.roomCode,
      s.mode,
      turnTimerNote(v),
      s.mode == SessionMode.field && s.mission != null
          ? s.mission!.elapsed.floor()
          : null,
      s.players[v.localId]?.profile.credits,
    );
  }

  @override
  Widget buildPiece(BuildContext context, SessionView view) {
    final s = view.session;
    final gap = SizedBox(width: DsSpace.xs);
    final mission = missionBarText(view, worldStrings(context));
    final turns = turnTimerNote(view);
    final iconSize = RetroType.width(context, 8);
    Widget icon(PixelIconKind k, Color c) =>
        PixelIcon(k, size: iconSize, color: c);
    return Row(
      key: const ValueKey('hud-status'),
      mainAxisSize: MainAxisSize.min,
      children: [
        if (s.players[view.localId]?.profile.credits case final gold?) ...[
          DsChip.status(
              key: const ValueKey('hud-gold'),
              icon: icon(PixelIconKind.coin, DsColors.reward),
              text: '$gold',
              tone: DsColors.reward),
          gap,
        ],
        if (s.mode == SessionMode.field && s.mission != null) ...[
          DsChip.status(
              key: const ValueKey('hud-mission-time'),
              icon: icon(PixelIconKind.clock, DsColors.textPrimary),
              text: clockText(s.mission!.elapsed),
              tone: DsColors.textPrimary),
          gap,
        ],
        if (mission != null || turns != null) ...[
          KeyedSubtree(
            key: const ValueKey('hud-mission-bar'),
            child: DsChip.status(
                key: turns == null ? null : const ValueKey('hud-turn-timer'),
                icon: icon(PixelIconKind.flag, DsColors.textPrimary),
                text: retroText([
                  if (mission != null) mission,
                  if (turns != null) turns,
                ].join(' · ')),
                tone: DsColors.textPrimary),
          ),
          gap,
        ],
        // `Sala: CODIGO [Copiar]` del prototipo (HTML línea 87).
        if (view.roomCode case final code?) ...[
          DsChip.status(
              key: const ValueKey('hud-room-code'),
              icon: icon(PixelIconKind.link, DsColors.textTitle),
              text: context.t('ui.world.hud.room', {'code': code}),
              tone: DsColors.textTitle),
          gap,
          DsButton(context.t('ui.world.hud.copy'),
              key: const ValueKey('hud-room-copy'),
              size: DsButtonSize.band,
              tooltip: context.t('ui.world.hud.copy_tip'),
              onPressed: () => Clipboard.setData(ClipboardData(text: code))),
        ],
      ],
    );
  }
}

/// Reloj del día (day_night_weather.md § 1.1), en el pueblo y afuera.
class HudClock extends HudPiece {
  const HudClock({super.key, required super.hud});

  @override
  Object? keyOf(SessionView v) {
    final s = v.session;
    return s.mode == SessionMode.lobby && s.town.sky.started
        ? (s.town.sky, s.place)
        : null;
  }

  @override
  Widget buildPiece(BuildContext context, SessionView view) {
    final s = view.session;
    if (s.mode != SessionMode.lobby || !s.town.sky.started) {
      return const SizedBox.shrink();
    }
    return RepaintBoundary(child: DayClock(sky: s.town.sky, place: s.place));
  }
}

// ------------------------------------------------------------ side band

/// The group as [PartyRow]s (free_movement.md § 4): the ones here and
/// the ones somewhere else (dimmed, with where and JOIN). Up to
/// `party_rows`; the rest in one `+N` row with their names.
class HudParty extends HudPiece {
  const HudParty({super.key, required super.hud});

  @override
  Object? keyOf(SessionView v) {
    final s = v.session;
    return _K([
      v.localId,
      for (final p in s.playerList)
        (
          p.id,
          p.name,
          p.alive,
          p.hp.ceil(),
          p.maxHp,
          p.mp.floor(),
          p.maxMp,
          p.profile.level,
          p.profile.points,
          p.profile.classId,
          p.profile.ascension.id,
        ),
      for (final a in s.away)
        (a.id, a.name, a.where, controller.canJoinPlayer(a),
            controller.joinPlayerBlock(a)),
    ]);
  }

  @override
  Widget buildPiece(BuildContext context, SessionView view) {
    // H (or the setting) adds the mana bar to every row.
    return Consumer(builder: (context, ref, _) {
      final mana =
          ref.watch(gameSettingsProvider.select((g) => g.partyExpanded));
      final sprites = ref.watch(gameSpritesProvider).valueOrNull;
      return _rows(context, view, mana, sprites);
    });
  }

  Widget _rows(BuildContext context, SessionView view, bool mana,
      GameSprites? sprites) {
    final s = view.session;
    final rows = hud.knob(WorldHudLayout.partyRows).round();
    final progression = controller.engine.progression;
    final av = RetroType.width(context, 16);
    final all = <Widget>[
      for (final p in s.playerList)
        PartyRow(
          key: ValueKey('hud-party-${p.id}'),
          name: heroTitle(p.name, p.profile.classId, p.profile.ascension.id),
          level: context.t('ui.world.hud.level', {'n': p.profile.level}),
          hp: p.maxHp <= 0 ? 0 : p.hp / p.maxHp,
          mp: mana ? (p.maxMp <= 0 ? 0 : p.mp / p.maxMp) : null,
          avatar: DsSpriteIcon(
              sprites?.heroFor(p.profile.classId, p.profile.ascension.id,
                  colors: p.profile.colors),
              size: av),
          local: p.id == view.localId,
          knockedOut: !p.alive,
          badge: !p.alive
              ? ('K.O.', DsColors.danger)
              : p.profile.points > 0
                  ? ('+${p.profile.points}', DsColors.reward)
                  : null,
          detail: _detail(context, p, progression),
          nameKey: ValueKey('hud-name-${p.id}'),
          levelKey: ValueKey('hud-level-${p.id}'),
          hpKey: ValueKey('hud-hp-${p.id}'),
        ),
      for (final a in s.away)
        PartyRow(
          key: ValueKey('hud-away-${a.id}'),
          name: a.name,
          level: '',
          away: true,
          detail: a.where,
          action: DsButton(context.t('ui.world.hud.join', {'name': a.name}),
              key: ValueKey('hud-join-${a.id}'),
              size: DsButtonSize.compact,
              tooltip: controller.canJoinPlayer(a)
                  ? null
                  : controller.joinPlayerBlock(a),
              onPressed: controller.canJoinPlayer(a)
                  ? () => controller.joinPlayer(a)
                  : null),
        ),
    ];
    final shown = all.length <= rows ? all : all.sublist(0, rows - 1);
    final rest = all.length - shown.length;
    return Column(
      key: const ValueKey('hud-party-boxes'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ...shown,
        if (rest > 0)
          SizedBox(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(context.t('ui.world.hud.party_more', {'n': rest}),
                      key: const ValueKey('hud-party-more'),
                      style: DsText.detail())
                  .tip([
                for (final p in s.playerList.skip(shown.length)) p.name,
                for (final a in s.away) a.name,
              ].take(rest).join(', ')),
            ),
          ),
      ],
    );
  }

  /// Tooltip of a row: class, weapon, life, mana, XP and gold.
  static String _detail(
      BuildContext context, SessionPlayer p, ProgressionRules progression) {
    final prof = p.profile;
    final cls = progression.catalog.classes[prof.classId]?.name ?? prof.classId;
    final asc = ascensionFor(prof.classId, prof.ascension.id);
    final weapon = prof.equipped == null
        ? '—'
        : progression.weaponDisplayName(prof, prof.equipped!);
    return [
      '${p.name}${asc == null ? '' : ', ${asc.name}'} · $cls '
          '${context.t('ui.world.hud.level', {'n': prof.level})}',
      weapon,
      '${context.t('ui.world.hud.hp_value', {'hp': p.hp.ceil(), 'max': p.maxHp})}'
          ' · ${context.t('ui.world.hud.mp_value', {'mp': p.mp.floor(), 'max': p.maxMp})}',
      if (xpProgress(prof) != null) xpProgressText(prof, next: true),
      '₵${prof.credits}',
    ].map(retroText).join('\n');
  }
}

/// Minimapa con zoom (rueda o `-` `+`, se recuerda) y `MAPA [M]`
/// (v0.8.1); su alto es la perilla `minimap_size` y su ancho, el de la
/// banda. Se arma por tick (sigue al jugador).
class HudMinimap extends HudPiece {
  const HudMinimap({super.key, required super.hud});

  /// It follows the player: every tick.
  @override
  Object? keyOf(SessionView v) => Object();

  /// Whether the minimap shows in [view].
  static bool shown(SessionView view) {
    final s = view.session;
    final field = s.mode == SessionMode.field;
    // In town and every lobby map (ui_reform.md § 4.2: party, minimap,
    // objectives in the side band; v0.49.88).
    final world = s.mode == SessionMode.lobby;
    // Mines show it too: the discovered veins (mining_smithing.md § 1.11).
    return world ||
        (view.map.lobby && MiningRules.isMine(view.map.place)) ||
        ((field || s.mode == SessionMode.levelUp) &&
            !view.map.lobby &&
            s.mission != null);
  }

  @override
  Widget buildPiece(BuildContext context, SessionView view) {
    if (!shown(view)) return const SizedBox.shrink();
    final knob = RetroType.width(context, hud.knob(WorldHudLayout.minimapSize));
    return LayoutBuilder(builder: (context, box) {
      // Square: as tall as the band is wide (the knob only without a
      // bounded width).
      final w = box.maxWidth.isFinite ? box.maxWidth : knob;
      final h = w;
      final window = Size(w, h);
      return Consumer(builder: (context, ref, _) {
        // Biome exteriors open close, framed on the way from the arrival
        // to the portals; the player's own zoom is kept for the session
        // (biome_exploration.md § 11.3).
        final biome = biomeExteriorOf(view);
        final picked = ref.watch(biomeMinimapZoomProvider);
        final saved =
            ref.watch(gameSettingsProvider.select((g) => g.minimapZoom));
        final double? biomeCell = biome == null
            ? null
            : picked == null
                ? biomeMinimapCell(biome, window: window)
                : hudMinimapCell(view, picked, window: window);
        final zoom = biome == null
            ? saved
            : picked ?? biomeMinimapLevel(view, biomeCell!, window: window);
        // From the framed default `-` steps to the level just below it.
        final cur = biomeCell ?? hudMinimapCell(view, zoom, window: window);
        final down = biomeCell != null &&
                cur > hudMinimapCell(view, zoom, window: window) + 1e-6
            ? zoom
            : zoom - 1;
        void setZoom(int z) => biome == null
            ? setMinimapZoom(ref, z)
            : ref.read(biomeMinimapZoomProvider.notifier).state =
                z.clamp(1, GameSettings.minimapZooms);
        final place = mapPlaceTitle(view, controller, worldStrings(context));
        // Square, as wide as the band (ui_reform.md § 4.2, v0.49.90): the
        // place name on top, small zoom buttons in the corner and an
        // `M mapa` tag; a click anywhere on it opens the big map.
        return Listener(
          onPointerSignal: (e) {
            if (e is PointerScrollEvent) {
              setZoom(zoom + (e.scrollDelta.dy < 0 ? 1 : -1));
            }
          },
          child: SizedBox(
            height: h,
            child: Stack(fit: StackFit.expand, children: [
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  key: const ValueKey('minimap-open-map'),
                  behavior: HitTestBehavior.opaque,
                  onTap: controller.toggleMap,
                  // Own layer: the map and the rest of the HUD repaint
                  // without it.
                  child: Center(
                    child: RepaintBoundary(
                      child: hudMinimap(view, controller,
                          zoom: zoom, cell: biomeCell, window: window),
                    ),
                  ),
                ),
              ),
              if (place.isNotEmpty)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: IgnorePointer(
                    child: Container(
                      color: DsColors.background.withValues(alpha: 0.7),
                      padding: EdgeInsets.symmetric(horizontal: DsSpace.xs),
                      child: Text(retroText(place),
                          key: const ValueKey('minimap-place'),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: DsText.detail(DsColors.textSubtitle)),
                    ),
                  ),
                ),
              // Los botones no toman el foco (el teclado sigue en el juego).
              Positioned(
                right: DsSpace.xs,
                top: DsSpace.xs + RetroType.width(context, 10),
                child: ExcludeFocus(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    DsButton.icon(const PixelIcon(PixelIconKind.plus, size: 8),
                        key: const ValueKey('minimap-zoom-in'),
                        tooltip: context.t('ui.world.hud.minimap_in'),
                        size: DsButtonSize.compact,
                        onPressed: zoom < GameSettings.minimapZooms
                            ? () => setZoom(zoom + 1)
                            : null),
                    SizedBox(height: DsSpace.xs),
                    DsButton.icon(const PixelIcon(PixelIconKind.minus, size: 8),
                        key: const ValueKey('minimap-zoom-out'),
                        tooltip: context.t('ui.world.hud.minimap_out'),
                        size: DsButtonSize.compact,
                        onPressed: down >= 1 ? () => setZoom(down) : null),
                  ]),
                ),
              ),
              Positioned(
                left: DsSpace.xs,
                bottom: DsSpace.xs,
                child: IgnorePointer(
                  child: DsChip(context.t('ui.world.hud.map_tag'),
                      key: const ValueKey('minimap-map-tag'),
                      color: DsColors.textSecondary),
                ),
              ),
            ]),
          ),
        );
      });
    });
  }
}

/// Objetivos (`drawObjectives`): los de la misión en el campo y los
/// encargos seguidos en el pueblo (roles.md § 8.2). Hasta
/// `objective_lines` líneas de una línea cada una (cortada: el texto
/// entero en su tooltip); doble clic abre el DIARIO en ese encargo.
class HudObjectives extends HudPiece {
  const HudObjectives({super.key, required super.hud});

  @override
  Object? keyOf(SessionView v) {
    final s = v.session;
    final m = s.mission;
    if (s.mode == SessionMode.field && m != null) {
      final f = MapGame.currentFloor(v);
      return (
        objectivesSummaryText(m, f),
        f?.level,
        m.floor,
        m.windUntil > s.time ? (m.windUntil - s.time).ceil() : 0,
        m.blessing,
        m.questsDone.length,
        m.questsFailed.length,
        missionNameOf(controller, s, worldFallbackStrings()),
      );
    }
    if (s.mode == SessionMode.lobby) {
      if (v.me?.profile case final p?) {
        return _K([
          for (final a in QuestTrackRules.active(p, s.town))
            if (a.tracked) (a.key, a.have, a.need, a.ready),
        ]);
      }
    }
    return null;
  }

  @override
  Widget buildPiece(BuildContext context, SessionView view) {
    final s = view.session;
    final lines = hud.knob(WorldHudLayout.objectiveLines).round();
    if (s.mode == SessionMode.field && s.mission != null) {
      return Consumer(
        builder: (context, ref, _) => _Objectives(
            mission: s.mission!,
            zoneName: missionNameOf(controller, s, worldStrings(context)),
            floorLevel: MapGame.currentFloor(view)?.level,
            floor: MapGame.currentFloor(view),
            time: s.time,
            maxLines: lines,
            collapsed: ref.watch(
                gameSettingsProvider.select((g) => g.objectivesCollapsed)),
            onToggle: () => toggleObjectives(ref),
            onOpen: () => controller.openQuest(null)),
      );
    }
    if (s.mode == SessionMode.lobby && view.me?.profile != null) {
      final quests = TrackedQuestsHud(
          profile: view.me!.profile,
          town: s.town,
          maxLines: lines,
          onOpen: controller.openQuest);
      // With a bounded height (last piece of the side band) the list is
      // cut at the bottom instead of overflowing with big text.
      return LayoutBuilder(
          builder: (context, c) => !c.hasBoundedHeight
              ? quests
              : ClipRect(
                  child: OverflowBox(
                      alignment: Alignment.topCenter,
                      minHeight: 0,
                      maxHeight: double.infinity,
                      child: quests)));
    }
    return const SizedBox.shrink();
  }
}

// ------------------------------------------------------------ bottom band

/// Chat de 2 líneas (o 3, perilla `chat_lines`); el registro de
/// mensajes si no hay campo de chat.
class HudChat extends HudPiece {
  const HudChat({super.key, required super.hud});

  @override
  Object? keyOf(SessionView v) {
    final me = v.session.players[v.localId];
    return (
      v.chat,
      v.messages,
      me == null
          ? null
          : (me.name, me.profile.classId, me.profile.ascension.id,
              me.profile.champion),
    );
  }

  @override
  Widget buildPiece(BuildContext context, SessionView view) {
    final lines = hud.knob(WorldHudLayout.chatLines).round();
    final focus = hud.chatFocus;
    if (focus == null) {
      return _MessageLog(messages: view.messages, lines: lines);
    }
    final s = view.session;
    return RepaintBoundary(
      child: Consumer(builder: (context, ref, _) {
        final chat = ref.watch(gameSettingsProvider.select((g) => g.chat));
        final me = s.players[view.localId];
        return ChatBox(
          band: true,
          bandLines: lines,
          lines: view.chat,
          focusNode: focus,
          onSend: controller.sendChat,
          onDone: hud.onChatDone ?? () {},
          collapsible: chat == ChatVisibility.hidden,
          notices: false,
          localName: me == null
              ? null
              : heroTitle(me.name, me.profile.classId, me.profile.ascension.id,
                  champion: me.profile.champion),
        );
      }),
    );
  }
}

/// Barra rápida 1–8 ([QuickSlot]): pociones 1 y 2 y la Llama errante
/// (L) fuera de batalla; con una herramienta en la mano, sus manos (pico,
/// antorcha, bomba, aceite; azada, semilla, regadera, abono; caña y
/// cebo) y el hacha (R) afuera.
class HudQuickbar extends HudPiece {
  const HudQuickbar({super.key, required super.hud});

  @override
  Object? keyOf(SessionView v) {
    final me = v.session.players[v.localId];
    final prof = me?.profile;
    return _K([
      v.session.mode,
      v.panel,
      prof?.potions,
      prof?.ethers,
      controller.useItemBlock(BattleItem.potion),
      controller.useItemBlock(BattleItem.ether),
      controller.wispOn,
      controller.wispBlock(),
      controller.activeTool,
      controller.axeHere,
      controller.axeOut,
      if (controller.activeTool != null && prof != null) ...[
        controller.mineHand,
        controller.farmHand,
        controller.farmFert,
        controller.activeBait,
        controller.boostLeft,
        prof.life,
      ],
    ]);
  }

  @override
  Widget buildPiece(BuildContext context, SessionView view) {
    final me = view.session.players[view.localId];
    if (me == null || view.session.mode == SessionMode.battle) {
      return const SizedBox.shrink();
    }
    return Row(
      key: const ValueKey('hud-quick-slots'),
      mainAxisSize: MainAxisSize.min,
      children: [
        PotionShortcuts(controller: controller, player: me),
        if (controller.activeTool != null || controller.axeHere) ...[
          SizedBox(width: DsSpace.sm),
          ToolHud(controller: controller, profile: me.profile),
        ],
      ],
    );
  }
}

/// Tus barras: vida, maná y una línea de XP de 2 px, con los números.
class HudSelfBars extends HudPiece {
  const HudSelfBars({super.key, required super.hud});

  /// Base width (text 100 %, 720p).
  static const width = 220.0;

  @override
  Object? keyOf(SessionView v) {
    final p = v.session.players[v.localId];
    if (p == null) return null;
    final x = xpProgress(p.profile);
    return (p.hp.ceil(), p.maxHp, p.mp.floor(), p.maxMp, x?.value, x?.max,
        x?.mastery);
  }

  @override
  Widget buildPiece(BuildContext context, SessionView view) {
    final p = view.session.players[view.localId];
    if (p == null) return const SizedBox.shrink();
    final x = xpProgress(p.profile);
    final w = RetroType.width(context, width);
    Widget bar(Widget b, String value, Key key) => Row(children: [
          Expanded(child: b),
          SizedBox(width: DsSpace.xs),
          Text(value,
              key: key,
              maxLines: 1,
              style: DsText.detail(DsColors.textPrimary)
                  .copyWith(height: RetroType.lineTight)),
        ]);
    return SizedBox(
      key: const ValueKey('hud-self-bars'),
      width: w,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          bar(RetroBar(value: p.hp, max: p.maxHp, height: 6, color: ProtoColors.hp),
              '${p.hp.ceil()}/${p.maxHp}', const ValueKey('hud-self-hp')),
          bar(RetroBar(value: p.mp, max: p.maxMp, height: 6, color: ProtoColors.mp),
              '${p.mp.floor()}/${p.maxMp}', const ValueKey('hud-self-mp')),
          // XP: línea fina; el detalle (cuánto falta) al pasar el mouse.
          if (x != null)
            RetroBar(
                    key: x.mastery
                        ? const ValueKey('hud-mastery-bar')
                        : ValueKey('hud-xp-bar-${p.id}'),
                    value: x.value,
                    max: x.max,
                    height: 2,
                    color: x.mastery ? ProtoColors.violet : DsColors.reward)
                .tip(retroText(xpProgressText(p.profile, next: true))),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ over the map

/// Lo único encima del mapa (R9): avisos breves (≤ 4 s, `DsToast`), el
/// cartel `[E] ...`, la votación y la invitación (esperan respuesta) y la
/// franja de subida de nivel. Se arma por tick (los avisos dependen de
/// la posición).
/// The loot log (const: its feed rebuilds it, never the tick).
class _HudLootLog extends ConsumerWidget {
  const _HudLootLog();
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      LootLog(feed: ref.watch(lootFeedProvider));
}

/// Build-plan and loot toasts (const: only their feeds rebuild them).
class _HudFeedToasts extends ConsumerWidget {
  const _HudFeedToasts();
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        BuildToasts(feed: ref.watch(buildFeedProvider)),
        LootToasts(feed: ref.watch(lootFeedProvider)),
      ]);
}

/// The unused-points notice: rebuilt only when what it shows changes.
class HudPointsToast extends HudPiece {
  const HudPointsToast({super.key, required super.hud});

  @override
  Object? keyOf(SessionView v) {
    final me = v.session.players[v.localId];
    return (
      hudUnused(v, controller),
      me?.profile.treeLevel,
      me?.profile.ascension.earned,
      v.session.mode == SessionMode.levelUp || v.panel != null,
    );
  }

  @override
  Widget buildPiece(BuildContext context, SessionView view) {
    final s = view.session;
    final me = s.players[view.localId];
    return Consumer(
      builder: (context, ref, _) => UnusedPointsToast(
        points: hudUnused(view, controller),
        treeLevel: me?.profile.treeLevel ?? 0,
        ascensionEarned: me?.profile.ascension.earned ?? 0,
        blocked: s.mode == SessionMode.levelUp || view.panel != null,
        reduceMotion:
            ref.watch(gameSettingsProvider.select((g) => g.reduceMotion)),
        duration: ref
            .watch(gameSettingsProvider.select((g) => g.noticeDuration))
            .scale(UnusedPointsToast.shown),
        dismissSignal: ref.watch(noticeDismissProvider),
      ),
    );
  }
}

class HudNotices extends HudPiece {
  const HudNotices({super.key, required super.hud});

  @override
  Object? keyOf(SessionView v) => Object();

  @override
  Widget buildPiece(BuildContext context, SessionView view) {
    final s = view.session;
    final me = s.players[view.localId];
    return Stack(
      children: [
        // Arriba al centro: lo que espera respuesta.
        Positioned(
          top: DsSpace.sm,
          left: 0,
          right: 0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Hay versión nueva (update_notice.md).
              const UpdateNotice(),
              // In bed waiting for the others (player_house.md § 4).
              if (controller.sleepWaitText case final wait?)
                DsToast(wait,
                    key: const ValueKey('home-sleep-wait'),
                    closeFocusable: false),
              if (_voteBox(view) case final vote?) vote,
              // Tutorial invite (combat_tutorial.md § 1.1): never blocks
              // input.
              if (_inviteBox(context, view) case final invite?)
                ConstrainedBox(
                  constraints: BoxConstraints(
                      maxWidth: RetroType.width(context, 360)),
                  child: invite,
                ),
            ],
          ),
        ),
        // Abajo a la izquierda: el registro de loot (`Ana encontró: ...`).
        Positioned(
          left: DsSpace.sm,
          bottom: DsSpace.sm,
          child: const _HudLootLog(),
        ),
        // Abajo al centro: avisos y el cartel de la acción.
        Positioned(
          left: 0,
          right: 0,
          bottom: DsSpace.sm,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.bottomCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Avances del plan de build (build_planner.md § 5) y loot.
                const _HudFeedToasts(),
                // Aviso al subir de nivel con puntos de árbol sin usar.
                HudPointsToast(hud: hud),
                for (final line in _banners(context, view))
                  Padding(
                    padding: EdgeInsets.only(top: DsSpace.sm),
                    child: DsToast(retroText(line),
                        key: const ValueKey('hud-banner'),
                        kind: DsToastKind.reward),
                  ),
                ..._prompt(context, view),
                // What the held tool does and the answer to the last
                // action.
                Consumer(
                  builder: (context, ref, _) => ActionNotice(
                    notice: controller.actionNotice,
                    duration: ref
                        .watch(gameSettingsProvider
                            .select((g) => g.noticeDuration))
                        .scale(ActionNotice.shown),
                    dismissSignal: ref.watch(noticeDismissProvider),
                  ),
                ),
                if (me != null && controller.activeTool != null)
                  ToolPrompt(
                      key: ValueKey('hud-tool-prompt-${me.id}'),
                      controller: controller),
              ],
            ),
          ),
        ),
        if (s.mode == SessionMode.levelUp) _LevelUpBanner(session: s),
        if (s.mode == SessionMode.lobby)
          Positioned(
            left: 0,
            right: 0,
            top: 96,
            child: Center(child: TradeEventBanner(controller: controller)),
          ),
      ],
    );
  }

  /// `[E] ...`: caja `#000a` y texto dorado (sello violeta). Pesca y
  /// huerta: el aviso va en el HUD de herramienta. Ayudante con la barra
  /// de herramienta abierta: ya lo dice la barra (no repetirlo).
  List<Widget> _prompt(BuildContext context, SessionView view) {
    final s = view.session;
    if (view.prompt == WorldPrompt.fishing ||
        view.prompt == WorldPrompt.farm ||
        (view.prompt == WorldPrompt.helper && controller.toolPrompt != null)) {
      return const [];
    }
    if (view.prompt == WorldPrompt.spent) {
      if (_pickPrompt(context, view) case final text?) {
        return [_pickLabel(text)];
      }
    }
    final label = view.promptText ??
        switch (view.prompt) {
          final p? => context.t(p.key),
          null => null,
        };
    if (label != null) {
      final ring = controller.contextRing;
      final prompt = _CanvasLabel(label,
          key: const ValueKey('hud-prompt'),
          fontSize: label.startsWith('[E') ? RetroType.title : RetroType.small,
          color: view.prompt == WorldPrompt.seal
              ? ProtoColors.violet
              : view.prompt == WorldPrompt.spent
                  ? ProtoColors.dim
                  : label.startsWith('[E')
                      ? ProtoColors.gold
                      : ProtoColors.sky);
      if (ring.isEmpty) {
        return [
          Padding(padding: EdgeInsets.only(top: DsSpace.sm), child: prompt)
        ];
      }
      // Contextual [E] ring (decision 9): the object's other 1–4 actions
      // grouped around the prompt, half on each side.
      Widget side(Iterable<(String, void Function())> acts) =>
          IntrinsicWidth(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (k, run) in acts)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: DsSpace.xs / 2),
                  child: DsButton(context.t(k),
                      key: ValueKey('hud-ring-$k'),
                      size: DsButtonSize.compact,
                      onPressed: run),
                ),
            ],
          ));
      final half = (ring.length + 1) ~/ 2;
      return [
        Padding(
          key: const ValueKey('hud-ring'),
          padding: EdgeInsets.only(top: DsSpace.sm),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              side(ring.take(half)),
              SizedBox(width: DsSpace.sm),
              Flexible(child: prompt),
              SizedBox(width: DsSpace.sm),
              if (ring.length > half) side(ring.skip(half)),
            ],
          ),
        ),
      ];
    }
    if (s.mode == SessionMode.battle) return const [];
    if (_pickPrompt(context, view) case final text?) return [_pickLabel(text)];
    return const [];
  }

  Widget _pickLabel(String text) => Padding(
        padding: EdgeInsets.only(top: DsSpace.sm),
        child: _CanvasLabel(text,
            key: const ValueKey('hud-pickup-prompt'),
            fontSize: RetroType.title,
            color: ProtoColors.gold),
      );

  /// Lo que el jugador local ve del piso (con Alt, también lo oculto).
  List<LootOnFloor> _floor(SessionView view) {
    final s = view.session;
    final me = s.players[view.localId];
    if (me == null ||
        (s.mode != SessionMode.field && s.mode != SessionMode.lobby)) {
      return const [];
    }
    return visibleLoot(
        s,
        view.localId,
        (d) => controller.engine
            .lootVerdict(me.profile, d, wants: controller.localWants),
        showAll: MapGame.altHeld());
  }

  /// `[E] Recoger <objeto>` a <= 24 px de algo dibujado (sin otra
  /// interacción a mano; ver `MapGame.tryPickUp`).
  String? _pickPrompt(BuildContext context, SessionView view) {
    if (view.panel != null) return null;
    final l =
        nearestPickable(_floor(view), controller.local.x, controller.local.y);
    if (l == null) return null;
    return context.t('ui.world.hud.pick_up',
        {'item': MapGame.lootName(controller, l.ground.drop)});
  }

  /// Votación en curso (`renderVote`), solo en el lobby.
  Widget? _voteBox(SessionView view) {
    final s = view.session;
    final v = s.vote;
    if (s.mode != SessionMode.lobby || v == null) return null;
    final m = controller.engine.missionOf(s, v.missionId);
    return VotePanel(
      proposedBy: v.proposedBy,
      missionName: m?.name ?? v.missionId,
      rank: m?.rank ?? '?',
      players: [
        for (final p in s.playerList)
          VoteEntry(p.name, yes: v.yes.contains(p.id)),
      ],
      voted: v.yes.contains(view.localId),
      onVote: controller.vote,
    );
  }

  /// Out of missions, and hidden once declined (the board still has it).
  Widget? _inviteBox(BuildContext context, SessionView view) {
    final s = view.session;
    return s.mode != SessionMode.lobby || s.vote != null
        ? null
        : s.tutorialInvite?.no.contains(view.localId) ?? true
            ? tourneyCallCard(context, controller, view)
            : tutorialInviteCard(controller, view);
  }

  /// Avisos de una línea: barrera abierta (escalera o jefe).
  List<String> _banners(BuildContext context, SessionView view) {
    final s = view.session;
    final out = <String>[];
    final m = s.mission;
    final f = MapGame.currentFloor(view);
    if (m != null && f != null && !f.last) {
      final d = f.stairsDown;
      if (s.mode == SessionMode.field &&
          s.gateOpen &&
          d != null &&
          WorldRules.distance(
                  controller.local.x, controller.local.y, d.x, d.y) >
              140) {
        out.add(context.t('ui.world.hud.stairs_open', {'floor': m.floor + 2}));
      }
      return out;
    }
    final boss = f?.boss ?? view.map.boss;
    if (s.mode == SessionMode.field &&
        s.gateOpen &&
        boss != null &&
        WorldRules.distance(
                controller.local.x, controller.local.y, boss.x, boss.y) >
            140) {
      out.add(context.t('ui.world.hud.barrier_open'));
    }
    return out;
  }
}

/// `Turnos: sin límite (anfitrión)`: el tiempo de turno de la sala en el
/// pueblo y la preparación, si no es el normal; `null` si no hay que
/// decir nada.
String? turnTimerNote(SessionView view) {
  final s = view.session;
  if (s.turnTimer == TurnTimer.normal) return null;
  if (s.mode != SessionMode.lobby && s.mode != SessionMode.prep) return null;
  final host = view.roomCode != null ? ' (anfitrión)' : '';
  return 'Turnos: ${s.turnTimer.label}$host';
}


/// Texto dibujado en el canvas del prototipo sobre una caja `#000a`.
class _CanvasLabel extends StatelessWidget {
  const _CanvasLabel(this.text,
      {super.key, required this.color, this.fontSize = RetroType.small});

  final String text;
  final Color color;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Container(
        color: ProtoColors.scrim(),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(retroText(text),
            style: RetroType.style(fontSize, color: color)),
      );
}

/// Zoom del minimapa del HUD (1..3) guardado en los ajustes.
void setMinimapZoom(WidgetRef ref, int zoom) {
  final s = ref.read(gameSettingsProvider);
  unawaited(ref
      .read(gameSettingsProvider.notifier)
      .update(s.copyWith(minimapZoom: zoom)));
}

/// Tamaño (px) por defecto de la ventana del minimapa (en la banda del
/// costado manda su ancho y la perilla `minimap_size`): con zoom 1 el
/// piso entero se encoge para caber (biome_exploration.md § 11.3). Para
/// ver más está el mapa grande (M).
const kMinimapWindow = Size(168, 118);

/// The overworld map layer (biome_exploration.md § 11) when the party is
/// in a biome exterior; `null` in town, dungeons and the world map.
OverworldOverlay? overworldOverlayFor(
    SessionView view, SessionController controller) {
  final s = view.session;
  if (s.mode != SessionMode.lobby) return null;
  final lay = biomeLayout(s.place);
  if (lay == null || view.map.place != lay.id) return null;
  final town = s.town;
  return OverworldOverlay(
    known: MapDiscoveryRules.known(town, lay),
    cacheKey: (lay.id, lay.seed, town.discovery[lay.id] ?? ''),
    marks: [
      ...MapDiscoveryRules.marks(lay),
      for (final (x, y) in controller.rumorSpots)
        OverworldMark(OverworldMarkKind.rumor, x, y),
      for (final (x, y) in controller.tradeMarkSpots(lay.id))
        OverworldMark(OverworldMarkKind.rumor, x, y),
    ],
    entranceOpen: _entranceOpen(view, controller),
    waystoneActive: controller.waystoneActive,
  );
}

/// The dungeon map layer (biome_exploration.md § 11.8) on a mission
/// floor; `null` in town, biomes and the world map.
DungeonOverlay? dungeonOverlayFor(SessionView view) {
  final s = view.session;
  final m = s.mission;
  if (m == null || s.mode == SessionMode.lobby) return null;
  final map = view.map;
  return DungeonOverlay(
    mask: DiscoveryMask(
      known: DungeonDiscoveryRules.known(m, map),
      cols: DungeonDiscoveryRules.cols(map),
      rows: DungeonDiscoveryRules.rows(map),
      cacheKey: (m.missionId, m.seed, m.discoveryRev, identityHashCode(map)),
    ),
    goals: DungeonDiscoveryRules.goals(map, m.floor),
  );
}

/// The minimap zoom the player picked in biome exteriors this session
/// (`null` = the framed default, [biomeMinimapCell]).
final biomeMinimapZoomProvider = StateProvider<int?>((ref) => null);

/// The biome exterior the party stands in, or `null`.
BiomeLayout? biomeExteriorOf(SessionView view) {
  final s = view.session;
  if (s.mode != SessionMode.lobby) return null;
  final lay = biomeLayout(s.place);
  if (lay == null || view.map.place != lay.id) return null;
  return lay;
}

/// Cell (px per tile) of zoom level [zoom] on [view]'s map.
double hudMinimapCell(SessionView view, int zoom,
    {Size window = kMinimapWindow}) {
  final area = MapGame.currentFloor(view)?.bounds ??
      TileRect(0, 0, view.map.width, view.map.height);
  return zoom <= 1
      ? [
          Minimap.baseCell,
          window.width / area.w,
          window.height / area.h,
        ].reduce((a, b) => a < b ? a : b)
      : Minimap.baseCell * zoom;
}

/// Default minimap cell in a biome exterior: the box from the arrival to
/// the zone portals (plus a margin) fills the window, clamped between
/// the whole-biome fit and the closest level. It does not change as
/// more is discovered.
double biomeMinimapCell(BiomeLayout lay,
    {int margin = 3, Size window = kMinimapWindow}) {
  final pts = <(int, int)>[
    (lay.mainPath.first.$1, BiomeLayout.height - 3),
    for (final (_, x, y) in lay.entrances) (x, y),
  ];
  var x0 = pts.first.$1, x1 = x0, y0 = pts.first.$2, y1 = y0;
  for (final (x, y) in pts) {
    if (x < x0) x0 = x;
    if (x > x1) x1 = x;
    if (y < y0) y0 = y;
    if (y > y1) y1 = y;
  }
  final bw = (x1 - x0 + 1 + 2 * margin).toDouble();
  final bh = (y1 - y0 + 1 + 2 * margin).toDouble();
  final need = [window.width / bw, window.height / bh]
      .reduce((a, b) => a < b ? a : b);
  final fit = [
    Minimap.baseCell,
    window.width / BiomeLayout.width,
    window.height / BiomeLayout.height,
  ].reduce((a, b) => a < b ? a : b);
  return need.clamp(fit, Minimap.baseCell * GameSettings.minimapZooms);
}

/// The zoom level a [cell] is closest to (for the `-` / `+` buttons).
int biomeMinimapLevel(SessionView view, double cell,
    {Size window = kMinimapWindow}) {
  var best = 1;
  for (var z = 1; z <= GameSettings.minimapZooms; z++) {
    if (hudMinimapCell(view, z, window: window) <= cell + 1e-6) best = z;
  }
  return best;
}

/// El minimapa del HUD con el zoom [zoom]: 1 = el piso entero; 2 y 3 =
/// ventana de [kMinimapWindow] centrada en el jugador (exploration.md §
/// "HUD").
Minimap hudMinimap(SessionView view, SessionController controller,
    {int zoom = 1, double? cell, Size window = kMinimapWindow}) {
  // Zoom 1: the whole floor, shrunk to fit the window (§ 11.3); the
  // window is the side band's (ui_reform.md § 4.1).
  final fit = hudMinimapCell(view, 1, window: window);
  cell ??= hudMinimapCell(view, zoom, window: window);
  return Minimap(
    key: const ValueKey('hud-minimap'),
    map: view.map,
    session: view.session,
    localId: view.localId,
    localX: controller.local.x,
    localY: controller.local.y,
    time: view.session.time,
    loot: minimapLootFor(view, controller),
    bounds: MapGame.currentFloor(view)?.bounds,
    entranceOpen: _entranceOpen(view, controller),
    fog: controller.fog,
    overworld: overworldOverlayFor(view, controller),
    dungeon: dungeonOverlayFor(view),
    exit: switch (MapGame.dungeonExitAt(view,
        freeMovement: controller.engine.freeMovement, run: controller.isRun)) {
      (final x, final y) => Offset(x, y),
      null => null,
    },
    cell: cell,
    view: cell <= fit + 1e-6
        ? null
        : Size(window.width / cell, window.height / cell),
  );
}

bool Function(int) _entranceOpen(
    SessionView view, SessionController controller) {
  final world =
      view.session.mode == SessionMode.lobby && view.map.entrances.isNotEmpty;
  final zones = world
      ? {for (final z in controller.zones) z.zone.index: z.open}
      : const <int, bool>{};
  return (z) => zones[z] ?? false;
}

/// Íconos de minimapa que pide el filtro (`Icono`), de lo visible.
List<MinimapLoot> minimapLootFor(
    SessionView view, SessionController controller) {
  final s = view.session;
  final me = s.players[view.localId];
  if (me == null) return const [];
  return [
    for (final g in s.groundFor(view.localId))
      if (controller.engine
              .lootVerdict(me.profile, g.drop, wants: controller.localWants)
          case FilterVerdict(visible: true, :final style)
          when style.icon != null)
        MinimapLoot(g.x, g.y, style.icon!),
  ];
}

/// Name of the place on the map: the biome, the mission (with its floor)
/// or the world map. Shared by the big map and the minimap.
String mapPlaceTitle(
    SessionView view, SessionController controller, Strings str) {
  final s = view.session;
  final m = s.mission;
  final biome = view.map.place == null
      ? null
      : kBiomes.where((b) => b.id == view.map.place).firstOrNull?.name;
  if (biome != null) return biome;
  if (m == null || s.mode == SessionMode.lobby) {
    return str.t('ui.missions.hud.world_map');
  }
  final name = missionNameOf(controller, s, str);
  return m.floors > 1 ? floorLabelText(str, name, m.floor, m.floors) : name;
}

/// El mapa en grande (tecla M; panel `WorldPanel.map`).
Widget fullMapPanel(SessionView view, SessionController controller,
    {bool reduceMotion = false, Strings? strings}) {
  final s = view.session;
  final str = strings ?? worldFallbackStrings();
  final overworld = overworldOverlayFor(view, controller);
  final title = mapPlaceTitle(view, controller, str);
  return FullMap(
    key: const ValueKey('panel-map'),
    title: title,
    map: view.map,
    session: s,
    localId: view.localId,
    localX: controller.local.x,
    localY: controller.local.y,
    time: s.time,
    loot: minimapLootFor(view, controller),
    bounds: MapGame.currentFloor(view)?.bounds,
    entranceOpen: _entranceOpen(view, controller),
    fog: controller.fog,
    overworld: overworld,
    dungeon: overworld == null ? dungeonOverlayFor(view) : null,
    exit: MapGame.dungeonExitAt(view,
            freeMovement: controller.engine.freeMovement,
            run: controller.isRun) !=
        null,
    waystones: _seenWaystones(view, controller),
    destinations: controller.travelDestinations,
    originId: controller.travelOrigin?.id,
    onTravel: controller.travelTo,
    reduceMotion: reduceMotion,
    onClose: controller.closePanel,
  );
}

/// Piedras de paso descubiertas del piso actual (§ 11.7), activada o no.
List<(MapPoi, bool)> _seenWaystones(
    SessionView view, SessionController controller) {
  // Overworld: the activated ones and those in discovered ground (§ 11.4).
  if (overworldOverlayFor(view, controller) case final ow?) {
    return [
      for (final m in ow.marks)
        if (m.kind == OverworldMarkKind.waystone)
          if (controller.waystoneActive(m.index!) || ow.knownTile(m.x, m.y))
            (
              MapPoi(id: m.index!, kind: PoiKind.waystone, tx: m.x, ty: m.y),
              controller.waystoneActive(m.index!)
            ),
    ];
  }
  final m = view.session.mission;
  final f = MapGame.currentFloor(view);
  if (m == null || f == null || view.session.mode != SessionMode.field) {
    return const [];
  }
  return [
    for (final p in f.pois)
      if (p.kind == PoiKind.waystone && m.poiSeen.contains(p.id))
        (p, m.poiUsed.contains(p.id)),
  ];
}

/// Despliega / compacta las cajas del grupo del HUD y lo guarda (tecla H
/// o clic en una caja; docs/specs/exploration.md § "HUD").
void togglePartyBoxes(WidgetRef ref) {
  final s = ref.read(gameSettingsProvider);
  unawaited(ref
      .read(gameSettingsProvider.notifier)
      .update(s.copyWith(partyExpanded: !s.partyExpanded)));
}

/// Pliega / despliega la caja de objetivos y lo guarda (tecla O o clic en
/// la cabecera; docs/specs/exploration.md § "HUD").
void toggleObjectives(WidgetRef ref) {
  final s = ref.read(gameSettingsProvider);
  unawaited(ref
      .read(gameSettingsProvider.notifier)
      .update(s.copyWith(objectivesCollapsed: !s.objectivesCollapsed)));
}

/// Resumen de una línea de la caja plegada: `Piso 1/4 · Grupos 4/4 ·
/// Opcional 1/2` (y `★ JEFE` con la barrera abierta).
String objectivesSummaryText(MissionRun m, MapFloor? floor, [Strings? str]) {
  final s = str ?? worldFallbackStrings();
  final floors = m.floors > 1;
  final f = m.floor;
  final parts = <String>[];
  if (floors) {
    final goal = f < m.floorGoals.length ? m.floorGoals[f] : 0;
    parts
      ..add(s.t('ui.missions.hud.floor', {'floor': f + 1, 'floors': m.floors}))
      ..add('${objectiveShortText(s, ObjectiveKind.kills)} '
          '${m.floorKills(f).clamp(0, goal)}/$goal');
  }
  for (final o in m.objectives) {
    if (floors && o.kind == ObjectiveKind.kills) continue;
    parts.add('${objectiveShortText(s, o.kind)} '
        '${o.count.clamp(0, o.goal)}/${o.goal}');
  }
  if (optionalSummary(m, floor) case final opt?) parts.add(opt);
  if (m.open && (!floors || m.isLastFloor)) {
    parts.add(s.t('ui.missions.hud.boss_star'));
  }
  return parts.join(' · ');
}

/// Caja de objetivos (`drawObjectives`) en la banda del costado: la
/// cabecera (zona · piso, plegable con J o clic) y hasta [maxLines]
/// líneas de una línea (cortadas: el texto entero en su tooltip). Doble
/// clic abre el DIARIO.
class _Objectives extends StatelessWidget {
  const _Objectives({
    required this.mission,
    this.zoneName = '',
    this.floorLevel,
    this.floor,
    this.time = 0,
    this.collapsed = false,
    this.maxLines = 4,
    this.onToggle,
    this.onOpen,
  });

  final MissionRun mission;

  /// Piso actual y reloj de la sala (exploración v0.6).
  final MapFloor? floor;
  final double time;

  /// Nombre de la zona (cabecera `<zona> · Piso N/F`).
  final String zoneName;

  /// Nivel de los enemigos del piso actual.
  final int? floorLevel;

  /// Plegada: una sola fila con el resumen y `[+]`.
  final bool collapsed;

  /// Lines shown (the `objective_lines` knob).
  final int maxLines;
  final VoidCallback? onToggle;

  /// Double click: the quest panel.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final str = worldStrings(context);
    final floors = mission.floors > 1;
    final f = mission.floor;
    final goal =
        floors && f < mission.floorGoals.length ? mission.floorGoals[f] : 0;
    final floorDone = floors && mission.floorKills(f) >= goal;
    final title = floors
        ? '${floorLabelText(str, zoneName, f, mission.floors)}'
            '${floorLevel == null ? '' : ' · Lv $floorLevel'}'
        : zoneName;
    final header = ActionLink(
      key: const ValueKey('hud-objectives-header'),
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.only(bottom: kObjectiveLineGap),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Plegada, la cabecera ES el resumen.
            Expanded(
              child: collapsed
                  ? DsTruncatedText(
                      retroText(objectivesSummaryText(mission, floor, str)),
                      key: const ValueKey('hud-objectives-summary'),
                      style: const TextStyle(color: DsColors.textPrimary))
                  : DsTruncatedText(retroText(title),
                      key: ValueKey(
                          floors ? 'hud-floor' : 'hud-objectives-title'),
                      style: const TextStyle(color: DsColors.textTitle)),
            ),
            SizedBox(width: DsSpace.xs),
            Text(collapsed ? '[+]' : '[-]',
                key: const ValueKey('hud-objectives-toggle'),
                style: const TextStyle(color: DsColors.textSecondary)),
          ],
        ),
      ),
    );
    final lines = <Widget>[
      if (floors) ...[
        if (mission.isLastFloor)
          objectiveLine(str.t('ui.missions.hud.boss_floor'),
              mark: '',
              color: ProtoColors.crimson,
              key: const ValueKey('hud-boss-floor')),
        objectiveLine(
            str.t('ui.missions.hud.floor_groups',
                {'n': '${mission.floorKills(f).clamp(0, goal)}/$goal'}),
            done: floorDone),
        if (!mission.isLastFloor)
          mission.floorOpen(f)
              ? objectiveLine(str.t('ui.missions.hud.stairs_open'),
                  mark: '>', color: ProtoColors.green)
              : objectiveLine(str.t('ui.missions.hud.stairs_closed')),
      ],
      for (final o in mission.objectives)
        if (!floors || o.kind != ObjectiveKind.kills)
          objectiveLine(
              '${objectiveLongText(str, o.kind)} '
              '${o.count.clamp(0, o.goal)}/${o.goal}',
              done: o.done),
      if (!floors || mission.isLastFloor)
        mission.open
            ? objectiveLine(str.t('ui.missions.hud.go_boss'),
                mark: '★', color: ProtoColors.gold)
            : objectiveLine(str.t('ui.missions.hud.boss_locked')),
      ...explorationLines(mission, floor, time),
    ];
    return GestureDetector(
      onDoubleTap: onOpen,
      // Lines that do not fit are cut (never overflow): the full text is
      // in each line's tooltip and in the quest panel.
      child: ClipRect(
        key: const ValueKey('hud-objectives'),
        child: OverflowBox(
          alignment: Alignment.topCenter,
          maxHeight: double.infinity,
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            header,
            if (!collapsed) ...lines.take(maxLines),
          ],
        ),
        ),
      ),
    );
  }
}

class _MessageLog extends StatelessWidget {
  const _MessageLog({required this.messages, this.lines = 2});

  final List<String> messages;
  final int lines;

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) return const SizedBox.shrink();
    final last = messages.length > lines
        ? messages.sublist(messages.length - lines)
        : messages;
    return ClipRect(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          for (final m in last)
            Text(retroText('» $m'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: DsColors.textSubtitle)),
        ],
      ),
    );
  }
}

class _LevelUpBanner extends StatelessWidget {
  const _LevelUpBanner({required this.session});

  final GameSession session;

  @override
  Widget build(BuildContext context) {
    final waiting = session.playerList
        .where((p) => p.levelUpPending && p.profile.points > 0)
        .map((p) => p.name)
        .join(', ');
    return Positioned(
      left: 0,
      right: 0,
      top: 96,
      child: Center(
        child: DsAnnounceBanner(
          title: context.t('ui.world.hud.level_up'),
          color: DsColors.textTitle,
          body: retroText(
              context.t('ui.world.hud.waiting', {'names': waiting})),
        ),
      ),
    );
  }
}
