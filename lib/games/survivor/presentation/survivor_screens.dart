import 'dart:async';
import 'dart:io' show exit;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart' hide Element;
import 'package:flutter/gestures.dart' show kMiddleMouseButton;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../../app/design/ds_button.dart';
import '../../../app/design/ds_components.dart';
import '../../../app/theme/proto_colors.dart';
import '../../../app/theme/retro_theme.dart';
import '../../../core/i18n/strings.dart';
import '../../../core/update/update_service.dart';
import '../data/survivor_save.dart';
import '../engine/survivor_achievements.dart';
import '../engine/survivor_catalog.dart';
import '../engine/survivor_engine.dart';
import '../engine/survivor_view.dart';
import '../net/survivor_session.dart';
import '../../../features/world/presentation/map/tile_cache.dart';
import '../../../features/world/presentation/map/tile_painter.dart';
import 'survivor_audio.dart';
import 'survivor_options.dart';
import 'survivor_painter.dart';
import 'survivor_sprites.dart';
import 'survivor_update_badge.dart';

/// Everything the screens need, built by the composition root
/// (`app/flavors/main_survivor.dart`).
class SurvivorDeps {
  const SurvivorDeps(
      {required this.strings,
      required this.sprites,
      required this.store,
      required this.transport,
      this.updates,
      this.audio});
  final Strings strings;
  final SurvivorSprites sprites;
  final SurvivorSaveStore store;

  /// `null` = this build has no P2P (no Firebase): solo only.
  final SurvivorTransport Function()? transport;

  /// Update check on the `vigil-v` release channel
  /// (docs/specs/vigil_distribution.md); `null` = no update line.
  final UpdateService? updates;

  /// Music and sound (`null` = silent, tests).
  final SurvivorAudio? audio;

  String t(String key, [Map<String, Object?> args = const {}]) =>
      strings.t('ui.survivor.$key', args);
}

class SurvivorApp extends StatelessWidget {
  const SurvivorApp({super.key, required this.deps});
  final SurvivorDeps deps;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: deps.t('title.sub'),
        theme: RetroTheme.build(),
        // Everything (text, panels, buttons) grows with the window (§ 13.17).
        builder: (context, child) {
          final size = MediaQuery.sizeOf(context);
          final k = survivorUiScale(size);
          if (child == null || k == 1) return child ?? const SizedBox();
          return FittedBox(
            fit: BoxFit.fill,
            child: SizedBox(
                width: size.width / k, height: size.height / k, child: child),
          );
        },
        home: SurvivorTitleScreen(deps: deps),
      );
}

/// UI scale for a window: the screens are laid out for 1480×830 and the
/// whole UI shrinks a little below that (1280×720 fits, § 13.22) and
/// grows above it (1.3 at 1920×1080).
double survivorUiScale(Size window) =>
    math.min(window.width / 1480, window.height / 830).clamp(0.8, 2.5);

/// Width of the HUD's safe zone (§ 13.22): at most 16:9, centred. On an
/// ultra-wide screen the map is wider but the panels stay near the
/// middle.
double survivorSafeWidth(Size logical) =>
    math.min(logical.width, logical.height * 16 / 9);

String formatClock(double seconds) {
  final s = seconds.floor();
  return '${(s ~/ 60).toString().padLeft(2, '0')}:'
      '${(s % 60).toString().padLeft(2, '0')}';
}

TextStyle _title(double size, [Color color = ProtoColors.cream]) =>
    RetroType.titleStyle(size, color: color, shadows: const [
      Shadow(color: ProtoColors.titleShadow, offset: Offset(2, 2))
    ]);

TextStyle _body([Color color = RetroPalette.ink]) =>
    _read(RetroType.body, color: color);

/// Reading text of Vigil (small/body sizes, reading font) a notch bigger:
/// the shared sizes read too small on its dense cards.
const survivorReadScale = 1.3;

TextStyle _read(double size, {Color? color}) => RetroType.style(size, color: color)
    .copyWith(fontSize: size * survivorReadScale);

TextStyle _muted() => _read(RetroType.small, color: RetroPalette.muted);

/// Pixel-art image, nearest-neighbour.
class _Pix extends StatelessWidget {
  const _Pix(this.image, {this.size = 32, this.opacity = 1, this.tint});
  final ui.Image? image;
  final double size;
  final double opacity;
  final Color? tint;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: image == null
            ? null
            : Opacity(
                opacity: opacity,
                child: RawImage(
                    image: image,
                    color: tint,
                    colorBlendMode: tint == null ? null : BlendMode.modulate,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.none)),
      );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.padding = 12, this.highlight});
  final Widget child;
  final double padding;
  final Color? highlight;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.all(padding),
        decoration: BoxDecoration(
          color: RetroPalette.panel.withValues(alpha: 0.92),
          border: Border.all(
              color: highlight ?? RetroPalette.panelDark,
              width: 2),
        ),
        child: child,
      );
}

// ======================================================================
// Title: heroes, room buttons and the altar (meta shop)
// ======================================================================

class SurvivorTitleScreen extends StatefulWidget {
  const SurvivorTitleScreen({super.key, required this.deps});
  final SurvivorDeps deps;

  @override
  State<SurvivorTitleScreen> createState() => _TitleState();
}

class _TitleState extends State<SurvivorTitleScreen> {
  late SurvivorSave save = widget.deps.store.load();
  late final _name = TextEditingController(text: save.name);
  final _code = TextEditingController();
  String? _error;
  bool _busy = false;

  SurvivorDeps get d => widget.deps;

  @override
  void initState() {
    super.initState();
    d.audio?.title();
  }

  LocalPlayer get _local => LocalPlayer(
      name: _name.text.trim(),
      heroId: save.heroId,
      meta: save.runMeta(),
      locked: save.lockedWeapons);

  void _persist() {
    save.name = _name.text.trim();
    d.store.save(save);
  }

  Future<void> _go(Future<SurvivorSession> Function() make) async {
    if (_busy) return;
    _persist();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final session = await make();
      if (!mounted) {
        await session.leave();
        return;
      }
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => SurvivorGameScreen(deps: d, session: session)));
      d.audio?.title();
      setState(() => save = d.store.load());
    } on SurvivorNetError catch (e) {
      setState(() => _error = d.t(e.key.replaceFirst('ui.survivor.', ''),
          {'error': e.detail}));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int get _map => SurvivorCatalog.mapIndex(save.mapId);

  /// The vigil level picked, never above what's open on the map.
  int get _tier => save.tier.clamp(0, math.max(0, save.maxTierOpen(_map)));

  /// Solo also goes through the room: hero and altar are there.
  Future<SurvivorSession> _solo() async => SurvivorHost(_local)
    ..chooseMap(_map)
    ..chooseTier(_tier);

  Future<SurvivorSession> _create() async {
    final host = SurvivorHost(_local, transport: d.transport!());
    await host.open();
    host
      ..chooseMap(_map)
      ..chooseTier(_tier);
    return host;
  }

  Future<SurvivorSession> _join() async {
    final client = SurvivorClient(_local, d.transport!());
    await client.join(_code.text);
    return client;
  }

  @override
  Widget build(BuildContext context) {
    final p2p = d.transport != null;
    return Scaffold(
      backgroundColor: RetroPalette.night,
      body: Stack(children: [
        Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(d.t('title.name'), style: _title(RetroType.title)),
                const SizedBox(height: 6),
                Text(d.t('title.sub'),
                    style: _title(RetroType.display, ProtoColors.gold)),
                const SizedBox(height: 8),
                Text(d.t('title.tagline'), style: _muted()),
                const SizedBox(height: 20),
                // Heroes and the altar live in the room now (§ 13.22):
                // here you only pick where and how to play.
                SizedBox(width: 420, child: _play(p2p)),
                const SizedBox(height: 12),
                Text(
                    d.t('title.records', {
                      'time': formatClock(save.bestSeconds),
                      'kills': save.bestKills,
                      'wins': save.wins,
                    }),
                    style: _muted()),
                const SizedBox(height: 8),
                Text(d.t('title.controls'), style: _muted()),
              ],
            ),
          ),
        ),
      ),
        // Version and updates, always in sight (the grid can fill the page).
        if (d.updates case final updates?)
          Positioned(
              top: 12,
              right: 16,
              child: SurvivorUpdateBadge(service: updates, t: d.t)),
      ]),
    );
  }

  Widget _maps() => GridView.count(
        crossAxisCount: SurvivorCatalog.maps.length,
        shrinkWrap: true,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        childAspectRatio: 0.8,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (var i = 0; i < SurvivorCatalog.maps.length; i++)
            _mapTile(i, save.mapOpen(i), save.mapId == SurvivorCatalog.maps[i].id,
                () => setState(() {
                      save.mapId = SurvivorCatalog.maps[i].id;
                      _persist();
                    }),
                beaten: save.beaten.contains(SurvivorCatalog.maps[i].id)),
        ],
      );

  Widget _mapTile(int i, bool open, bool sel, VoidCallback onTap,
      {bool beaten = false}) {
    final m = SurvivorCatalog.maps[i];
    final prev = i == 0 ? null : SurvivorCatalog.maps[i - 1];
    return DsTooltip(
      card: DsTooltipCard.text(
          open
              ? d.t('map.${m.id}.desc')
              : d.t('map.locked', {
                  'boss': d.t('boss.${prev!.finalBoss}'),
                  'map': d.t('map.${prev.id}.name'),
                }),
          isKey: !open),
      child: InkWell(
        onTap: open ? onTap : null,
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: Color(m.ground).withValues(alpha: open ? 1 : 0.3),
            border: Border.all(
                color: sel ? ProtoColors.gold : RetroPalette.panelDark, width: 2),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            _Pix(d.sprites.foes[m.finalBoss], size: 26, opacity: open ? 1 : 0.25),
            Text(d.t('map.${m.id}.name'),
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: _read(RetroType.small,
                    color: open
                        ? (beaten ? ProtoColors.gold : ProtoColors.cream)
                        : RetroPalette.muted)),
          ]),
        ),
      ),
    );
  }

  Widget _play(bool p2p) => _Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              maxLength: 14,
              style: _body(),
              decoration: InputDecoration(
                  hintText: d.t('title.name_hint'), counterText: ''),
              onChanged: (_) => _persist(),
            ),
            const SizedBox(height: 12),
            Text(d.t('title.map'), style: _title(RetroType.label)),
            const SizedBox(height: 6),
            _maps(),
            const SizedBox(height: 4),
            Text(d.t('map.${SurvivorCatalog.maps[_map].id}.desc'), style: _muted()),
            const SizedBox(height: 6),
            TierRow(
                t: d.t,
                current: _tier,
                maxOpen: save.maxTierOpen(_map),
                onPick: (i) => setState(() {
                      save.tier = i;
                      _persist();
                    })),
            const SizedBox(height: 12),
            DsButton(d.t('title.solo'),
                kind: DsButtonKind.primary,
                onPressed: _busy ? null : () => _go(_solo)),
            const SizedBox(height: 8),
            DsButton(d.t('title.create'),
                onPressed: !p2p || _busy ? null : () => _go(_create)),
            const SizedBox(height: 12),
            TextField(
              controller: _code,
              enabled: p2p,
              textCapitalization: TextCapitalization.characters,
              style: _body(),
              decoration: InputDecoration(hintText: d.t('title.code_hint')),
              onSubmitted: (_) => p2p ? _go(_join) : null,
            ),
            const SizedBox(height: 8),
            DsButton(d.t('title.join'),
                onPressed: !p2p || _busy ? null : () => _go(_join)),
            const SizedBox(height: 8),
            DsButton(d.t('ach.title'),
                onPressed: () => showDialog<void>(
                    context: context,
                    barrierColor: const Color(0xAA000000),
                    builder: (_) => _AchievementsDialog(d: d, save: save))),
            const SizedBox(height: 8),
            DsButton(d.t('book.title'),
                onPressed: () => showDialog<void>(
                    context: context,
                    barrierColor: const Color(0xCC000000),
                    builder: (_) => _RecipeBook(d: d, save: save))),
            if (d.audio case final au?) ...[
              const SizedBox(height: 8),
              DsButton(d.t('options.title'),
                  onPressed: () => SurvivorOptionsDialog.open(context, au, d.t)),
            ],
            const SizedBox(height: 8),
            // Closes the game; the save is already on disk.
            DsButton(d.t('title.quit'), onPressed: () {
              _persist();
              exit(0);
            }),
            if (!p2p) ...[
              const SizedBox(height: 8),
              Text(d.t('title.no_p2p'), style: _muted()),
            ],
            if (_busy) ...[
              const SizedBox(height: 12),
              const Center(child: CircularProgressIndicator()),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: _body(ProtoColors.red)),
            ],
          ],
        ),
      );

}

// ======================================================================
// Lobby + run
// ======================================================================

class SurvivorGameScreen extends StatefulWidget {
  const SurvivorGameScreen(
      {super.key, required this.deps, required this.session});
  final SurvivorDeps deps;
  final SurvivorSession session;

  @override
  State<SurvivorGameScreen> createState() => _GameState();
}

/// The aim/place cursor, 16 px art at four times its size (§ 13.36).
const _cursorSize = 64.0;

class _GameState extends State<SurvivorGameScreen>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _focus = FocusNode();
  final _fx = SurvivorFx();

  /// The world's tile layer, drawing the run's biome (§ 13.3).
  late final _tiles =
      TileLayerCache(TilePainter()..vegetation = d.sprites.vegetation);
  Duration _last = Duration.zero;
  double _clock = 0;

  /// Where the mouse is over the run, for the aim/place cursor (§ 13.36).
  final _mouse = ValueNotifier<Offset?>(null);

  /// Ticks every frame: the world repaints on it alone. The HUD rebuilds
  /// only when what it shows changes ([_hudPrint]), so a crowded screen
  /// doesn't rebuild every panel sixty times a second.
  final _frame = ValueNotifier<int>(0);
  String? _hudSeen;
  bool _recorded = false;
  int _earned = 0;

  /// Mastery the run gave (§ 13.33): hero, experience, level before and
  /// after.
  (String, int, int, int)? _mastery;
  bool _copied = false;
  String? _unlockedMap;
  List<Achievement> _achieved = const [];
  int? _tierOpened;

  SurvivorDeps get d => widget.deps;
  SurvivorSession get s => widget.session;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _focus.dispose();
    _tiles.dispose();
    _mouse.dispose();
    _frame.dispose();
    unawaited(s.leave());
    super.dispose();
  }

  void _tick(Duration now) {
    final dt = _last == Duration.zero
        ? 1 / 60
        : ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _last = now;
    _clock += dt;
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    bool any(List<LogicalKeyboardKey> k) => k.any(keys.contains);
    final x = (any([LogicalKeyboardKey.keyD, LogicalKeyboardKey.arrowRight]) ? 1.0 : 0.0) -
        (any([LogicalKeyboardKey.keyA, LogicalKeyboardKey.arrowLeft]) ? 1.0 : 0.0);
    final y = (any([LogicalKeyboardKey.keyS, LogicalKeyboardKey.arrowDown]) ? 1.0 : 0.0) -
        (any([LogicalKeyboardKey.keyW, LogicalKeyboardKey.arrowUp]) ? 1.0 : 0.0);
    s.setInput(x, y);
    s.update(dt);
    final v = s.view;
    if (v != null) {
      _fx.absorb(v, s.localId);
      d.audio?.update(v, s.localId, dt);
      final me = v.hero(s.localId);
      final cx = me?.x ?? 0, cy = me?.y ?? 0;
      if (v.pausedBy == null) {
        _fx.particles.emit(
            v, dt, Rect.fromLTRB(cx - 520, cy - 340, cx + 520, cy + 340));
      }
      if (v.status == RunStatus.running) {
        _recorded = false;
      } else if (!_recorded) {
        _record(v);
      }
    }
    // Effects freeze with the room.
    if (s.view?.pausedBy == null) _fx.tick(dt);
    _learnRecipes(s.view?.hero(s.localId));
    _frame.value++;
    final hud = _hudPrint(s.view);
    if (hud == null || hud != _hudSeen) {
      _hudSeen = hud;
      setState(() {});
    }
  }

  /// What the HUD shows, as one string: the view without the world (foes,
  /// shots, gems, marks, places of heroes), the clock in whole seconds.
  /// What moves by itself lives in [_live]. Null with cards, pause or the
  /// end screen up: those rebuild every frame, as before.
  String? _hudPrint(SurvivorView? v) {
    if (v == null ||
        v.status != RunStatus.running ||
        v.pausedBy != null ||
        v.pickWait > 0) {
      return null;
    }
    // The clock and the dawn countdown show whole seconds.
    final b = StringBuffer()
      ..write(s.phase.index)
      ..write(s.seats.length)
      ..write(formatClock(v.time))
      ..write(formatClock(SurvivorCatalog.runSeconds - v.time));
    for (final e in v.json.entries) {
      if (_worldKeys.contains(e.key)) continue;
      if (e.key == 'p' && e.value is List) {
        for (final r in e.value as List) {
          if (r is! List) continue;
          for (var i = 0; i < r.length; i++) {
            // Place, facing, hurt flash and dash: drawn by the world.
            if (i == 2 || i == 3 || i == 13 || i == 14 || i == 23) continue;
            b..write(r[i])..write('|');
          }
          b.write(';');
        }
        continue;
      }
      b..write(e.key)..write('=')..write(e.value)..write(';');
    }
    // The boss bar reads its foe's life.
    for (final f in v.foes) {
      if (f.def.boss) b..write('B')..write(f.uid)..write(':')..write(f.hp);
    }
    return b.toString();
  }

  static const _worldKeys = {
    'e', 'e2', 'pr', 'g', 'g2', 'ec', 'm', 'm0', 'mc', 'q', 'hz', 'ln', 'pl',
    'tm',
  };

  /// "Next unlock" line of the end screen (§ 9): what the essence buys
  /// now, or how much is missing for the cheapest thing.
  String? _goal;

  String? _nextGoal(SurvivorSave save) {
    final options = <(int, String)>[
      for (final h in SurvivorCatalog.heroes)
        if (!save.owns(h.id))
          (h.cost, d.t('hero.${h.id}')),
      for (final p in MetaPerk.values)
        if (save.perk(p) < p.maxLevel)
          (p.cost(save.perk(p)), d.t('perk.${p.name}.name')),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    if (options.isEmpty) return null;
    final (cost, name) = options.first;
    return save.essence >= cost
        ? d.t('end.can_buy', {'name': name})
        : d.t('end.missing', {'n': cost - save.essence, 'name': name});
  }

  void _record(SurvivorView v) {
    _recorded = true;
    final me = v.hero(s.localId);
    final save = d.store.load();
    final next = v.map + 1;
    final wasOpen = next >= SurvivorCatalog.maps.length || save.mapOpen(next);
    final tierWas = save.maxTierOpen(v.map);
    _earned = save.recordRun(
        kills: me?.kills ?? 0,
        seconds: v.time,
        bosses: v.bossesKilled,
        victory: v.status == RunStatus.victory,
        map: v.map,
        tier: v.tier,
        level: v.level,
        combos: me?.combos ?? 0,
        revives: me?.revivesGiven ?? 0,
        events: v.eventsWon,
        evolutions: me == null
            ? 0
            : me.weapons.values.where((l) => l >= SurvivorCatalog.evoLevel).length);
    _achieved = save.lastAchieved;
    _tierOpened = save.maxTierOpen(v.map) > tierWas && tierWas >= 0
        ? save.maxTierOpen(v.map)
        : null;
    _unlockedMap = !wasOpen && save.mapOpen(next)
        ? d.t('map.${SurvivorCatalog.maps[next].id}.name')
        : null;
    if (save.lastMastery case (final hero, final xp, final before)) {
      _mastery = (hero, xp, before, save.masteryLevel(hero));
    }
    d.store.save(save);
    _goal = _nextGoal(save);
    // New unlocks count from the next run, in this same room.
    _save = save;
    s.refreshMe(save.runMeta(), save.lockedWeapons);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.escape ||
        e.logicalKey == LogicalKeyboardKey.keyP) {
      final v = s.view;
      if (v != null && v.status == RunStatus.running) {
        s.setPaused(v.pausedBy == null);
      }
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.space) {
      s.useActive();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.keyR) {
      s.reroll();
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.keyQ) {
      s.drinkPotion();
      return KeyEventResult.handled;
    }
    final i = switch (e.logicalKey) {
      LogicalKeyboardKey.digit1 || LogicalKeyboardKey.numpad1 => 0,
      LogicalKeyboardKey.digit2 || LogicalKeyboardKey.numpad2 => 1,
      LogicalKeyboardKey.digit3 || LogicalKeyboardKey.numpad3 => 2,
      LogicalKeyboardKey.digit4 || LogicalKeyboardKey.numpad4 => 3,
      LogicalKeyboardKey.digit5 || LogicalKeyboardKey.numpad5 => 4,
      LogicalKeyboardKey.digit6 || LogicalKeyboardKey.numpad6 => 5,
      LogicalKeyboardKey.digit7 || LogicalKeyboardKey.numpad7 => 6,
      _ => -1,
    };
    if (i < 0) return KeyEventResult.ignored;
    s.pick(i);
    return KeyEventResult.handled;
  }

  Map<String, String> get _names => {
        for (final seat in s.seats)
          seat.id: seat.name.isEmpty ? seat.id : seat.name
      };

  @override
  Widget build(BuildContext context) {
    final v = s.view;
    return Scaffold(
      backgroundColor: RetroPalette.night,
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: s.phase == SessionPhase.closed && s.error != null
            ? _closed()
            : (v == null ? _lobby() : _run(v)),
      ),
    );
  }

  Widget _closed() => Center(
        child: _Panel(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(d.t(s.error!.replaceFirst('ui.survivor.', '')),
                style: _body(ProtoColors.red)),
            const SizedBox(height: 12),
            DsButton(d.t('end.exit'), onPressed: () => Navigator.pop(context)),
          ]),
        ),
      );

  // ---------------------------------------------------------------- lobby

  /// The room (§ 13.22): the party on the left (code, seats with their
  /// READY, map and level), the shop on the right (heroes and altar,
  /// each a grid with its detail). Everyone spends their own essence
  /// here without leaving.
  Widget _lobby() {
    final code = s.roomCode;
    final me = _mySeat;
    final ready = s.seats.where((x) => x.ready).length;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1360),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 380,
              child: _Panel(
                padding: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(code == null ? d.t('lobby.solo') : d.t('lobby.room', {'code': code}),
                        style: _title(RetroType.heading, ProtoColors.gold)),
                    if (code != null) ...[
                      const SizedBox(height: 6),
                      Row(children: [
                        Expanded(child: Text(d.t('lobby.share'), style: _muted())),
                        DsButton(_copied ? d.t('lobby.copied') : d.t('lobby.copy'),
                            size: DsButtonSize.compact, onPressed: () {
                          unawaited(Clipboard.setData(ClipboardData(text: code)));
                          setState(() => _copied = true);
                        }),
                      ]),
                    ],
                    const SizedBox(height: 12),
                    for (var i = 0; i < SurvivorCatalog.maxPlayers; i++)
                      if (code != null || i < s.seats.length)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: _seat(i < s.seats.length ? s.seats[i] : null),
                        ),
                    const SizedBox(height: 8),
                    Text(d.t('lobby.map', {
                      'map': d.t('map.${SurvivorCatalog.maps[s.mapIndex].id}.name')
                    }), style: _body(ProtoColors.mint)),
                    const SizedBox(height: 6),
                    if (s.isHost) ...[
                      GridView.count(
                        crossAxisCount: SurvivorCatalog.maps.length,
                        shrinkWrap: true,
                        mainAxisSpacing: 4,
                        crossAxisSpacing: 4,
                        childAspectRatio: 0.9,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          for (var i = 0; i < SurvivorCatalog.maps.length; i++)
                            _mapChip(i),
                        ],
                      ),
                      const SizedBox(height: 6),
                      TierRow(
                          t: d.t,
                          current: s.tier,
                          maxOpen: _save.maxTierOpen(s.mapIndex),
                          onPick: (i) => setState(() => s.chooseTier(i))),
                    ] else
                      Text(tierName(d.t, s.tier),
                          style: _body(s.tier > 0 ? ProtoColors.red : ProtoColors.cream)),
                    const SizedBox(height: 16),
                    if (s.isHost) ...[
                      if (code != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                              d.t('lobby.ready_count',
                                  {'n': ready, 'max': s.seats.length}),
                              textAlign: TextAlign.center,
                              style: _body(ready == s.seats.length
                                  ? ProtoColors.mint
                                  : RetroPalette.muted)),
                        ),
                      DsButton(d.t('lobby.start'),
                          kind: DsButtonKind.primary, onPressed: s.start),
                    ] else ...[
                      DsButton(
                          me?.ready == true
                              ? d.t('lobby.unready')
                              : d.t('lobby.ready_btn'),
                          kind: me?.ready == true
                              ? DsButtonKind.secondary
                              : DsButtonKind.primary,
                          onPressed: () => s.setReady(me?.ready != true)),
                      const SizedBox(height: 6),
                      Text(d.t('lobby.waiting'),
                          textAlign: TextAlign.center, style: _muted()),
                    ],
                    const SizedBox(height: 8),
                    DsButton(d.t('lobby.leave'), onPressed: () => Navigator.pop(context)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _Shop(
                d: d,
                save: _save,
                hero: me?.heroId ?? _save.heroId,
                onHero: (id) {
                  _save.heroId = id;
                  d.store.save(_save);
                  s.chooseHero(id);
                  setState(() {});
                },
                onChanged: () {
                  d.store.save(_save);
                  s.refreshMe(_save.runMeta(), _save.lockedWeapons);
                  setState(() {});
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }

  late SurvivorSave _save = d.store.load();

  /// Fusions this profile has made (§ 13.40): the cards show their result.
  late final Set<String> _recipes = {..._save.recipes};

  /// Writes down a fusion the local hero just made, the first time.
  void _learnRecipes(ViewHero? me) {
    if (me == null || me.fused.isEmpty) return;
    final fresh = [
      for (final f in me.fused.entries)
        if (!_recipes.contains(SurvivorSave.recipeKey(f.key, f.value.$1)))
          SurvivorSave.recipeKey(f.key, f.value.$1),
    ];
    if (fresh.isEmpty) return;
    _recipes.addAll(fresh);
    final save = d.store.load();
    save.recipes.addAll(fresh);
    d.store.save(save);
    _save.recipes.addAll(fresh);
  }

  /// The partner and elements of a carried weapon, when it is fused.
  (WeaponKind, (Element, Element))? _fusedOf(ViewHero me, String weapon) {
    final w = WeaponKind.byName(weapon);
    final f = w == null ? null : me.fused[w];
    return f == null ? null : (f.$1, (f.$2, f.$3));
  }

  Widget _mapChip(int i) {
    final m = SurvivorCatalog.maps[i];
    final open = _save.mapOpen(i);
    return InkWell(
      onTap: open
          ? () => setState(() {
                s.chooseMap(i);
                s.chooseTier(math.min(s.tier, math.max(0, _save.maxTierOpen(i))));
              })
          : null,
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: Color(m.ground).withValues(alpha: open ? 1 : 0.3),
          border: Border.all(
              color: s.mapIndex == i ? ProtoColors.gold : RetroPalette.panelDark,
              width: 2),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          _Pix(d.sprites.foes[m.finalBoss], size: 22, opacity: open ? 1 : 0.25),
          Text(d.t('map.${m.id}.name'),
              overflow: TextOverflow.ellipsis,
              style: _read(RetroType.small,
                  color: open ? ProtoColors.cream : RetroPalette.muted)),
        ]),
      ),
    );
  }

  LobbySeat? get _mySeat {
    for (final seat in s.seats) {
      if (seat.id == s.localId) return seat;
    }
    return null;
  }

  Widget _seat(LobbySeat? seat) => _Panel(
        padding: 6,
        highlight: seat?.id == s.localId ? ProtoColors.gold : null,
        child: SizedBox(
          height: 44,
          child: seat == null
              ? Center(child: Text(d.t('lobby.empty'), style: _muted()))
              : Row(children: [
                  _Pix(d.sprites.heroes[seat.heroId], size: 40),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(seat.name.isEmpty ? seat.id : seat.name,
                              style: _body(), overflow: TextOverflow.ellipsis),
                          Text(d.t('hero.${seat.heroId}'), style: _muted()),
                        ]),
                  ),
                  if (s.roomCode != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      color: (seat.ready || seat.id == SurvivorHost.hostId
                              ? ProtoColors.mint
                              : RetroPalette.muted)
                          .withValues(alpha: 0.25),
                      child: Text(
                          seat.id == SurvivorHost.hostId
                              ? d.t('lobby.host')
                              : seat.ready
                                  ? d.t('lobby.ready')
                                  : d.t('lobby.not_ready'),
                          style: _body(seat.ready || seat.id == SurvivorHost.hostId
                              ? ProtoColors.mint
                              : RetroPalette.muted)),
                    ),
                ]),
        ),
      );

  // ------------------------------------------------------------------ run

  Widget _run(SurvivorView v) {
    final me = v.hero(s.localId);
    final boss = v.foes.where((f) => f.def.boss).firstOrNull;
    // Heroes that aim or place with the mouse get their own cursor
    // (§ 13.36): a crosshair to aim, brackets to place.
    final trait = me?.def.trait;
    final cursor = switch (trait) {
      HeroTrait.volley => d.sprites.item('icon_crosshair'),
      HeroTrait.trapper || HeroTrait.engineering => d.sprites.item('icon_place'),
      _ => null,
    };
    return Stack(children: [
      Positioned.fill(
        child: MouseRegion(
          cursor: cursor == null ? MouseCursor.defer : SystemMouseCursors.none,
          onHover: (e) => _mouse.value = e.localPosition,
          onExit: (_) => _mouse.value = null,
          child: Listener(
          onPointerMove: (e) => _mouse.value = e.localPosition,
          // Mouse button 3 (wheel): point at a spot for the party.
          // Marksman (§ 13.33): its own weapon follows the mouse.
          onPointerHover: (e) {
            if (me == null || me.def.trait != HeroTrait.volley) return;
            final box = context.size;
            if (box == null) return;
            s.setAim(e.localPosition.dx - box.width / 2,
                e.localPosition.dy - box.height / 2);
          },
          onPointerDown: (e) {
            // Trapper and Engineer (§ 13.34): a click places what's ready.
            if (e.buttons & 0x01 != 0 &&
                me != null &&
                (me.def.trait == HeroTrait.trapper ||
                    me.def.trait == HeroTrait.engineering)) {
              final box = context.size;
              if (box == null) return;
              final z = SurvivorPainter.baseZoom /
                  survivorUiScale(MediaQuery.sizeOf(context));
              s.place((e.localPosition.dx - box.width / 2) / z,
                  (e.localPosition.dy - box.height / 2) / z);
              return;
            }
            // Where the hero stands now: the HUD may not have rebuilt.
            final now = s.view?.hero(s.localId);
            if (e.buttons & kMiddleMouseButton == 0 || now == null) return;
            final box = context.size;
            if (box == null) return;
            final z = SurvivorPainter.baseZoom / survivorUiScale(MediaQuery.sizeOf(context));
            s.ping(now.x + (e.localPosition.dx - box.width / 2) / z,
                now.y + (e.localPosition.dy - box.height / 2) / z);
          },
          child: ValueListenableBuilder<int>(
            valueListenable: _frame,
            builder: (context, _, __) => CustomPaint(
              painter: SurvivorPainter(
                  view: s.view ?? v,
                  sprites: d.sprites,
                  fx: _fx,
                  localId: s.localId,
                  clock: _clock,
                  names: _names,
                  tiles: _tiles,
                  zoom: SurvivorPainter.baseZoom /
                      survivorUiScale(MediaQuery.sizeOf(context))),
            ),
          ),
        ),
        ),
      ),
      // XP bar along the top edge, the whole width.
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: _Keep('${v.xp}/${v.xpToNext}',
            () => _bar(v.xp / v.xpToNext, ProtoColors.mint, height: 8)),
      ),
      // Everything else lives in a 16:9 safe zone (§ 13.22).
      Positioned.fill(
        child: LayoutBuilder(
          builder: (context, box) => Center(
            child: SizedBox(
              width: survivorSafeWidth(box.biggest),
              height: box.maxHeight,
              child: Stack(children: _hud(v, me, boss)),
            ),
          ),
        ),
      ),
      // Over everything: the aim/place cursor.
      if (cursor != null)
        // Positioned.fill: a loose child here would shrink the run's Stack.
        Positioned.fill(
          child: IgnorePointer(
            child: ValueListenableBuilder<Offset?>(
              valueListenable: _mouse,
              builder: (_, at, __) => Stack(children: [
                if (at != null)
                  Positioned(
                    left: at.dx - _cursorSize / 2,
                    top: at.dy - _cursorSize / 2,
                    child: RawImage(
                        image: cursor,
                        width: _cursorSize,
                        height: _cursorSize,
                        filterQuality: FilterQuality.none),
                  ),
              ]),
            ),
          ),
        ),
    ]);
  }

  /// The run's HUD (§ 13.22): clock plate at the top, party at the top
  /// left, weapons at the bottom left, life and ability at the bottom
  /// centre.
  List<Widget> _hud(SurvivorView v, ViewHero? me, ViewFoe? boss) => [
      Positioned(
        top: 14,
        left: 0,
        right: 0,
        child: Center(
            child: _Keep(
                '${formatClock(v.time)}|${formatClock(SurvivorCatalog.runSeconds - v.time)}'
                '|${v.level}|${me?.kills}|${v.tier}|${v.finalSpawned}|$_base',
                () => _clockPlate(v, me))),
      ),
      Positioned(
          top: 16,
          left: 12,
          child: _Keep('${_rows(v, const {2, 3, 12, 13, 14, 15, 23})}'
              '|${s.seats.map((e) => e.name).join(',')}|$_base', () => _party(v))),
      if (me != null && v.status == RunStatus.running)
        Positioned(
            bottom: 14,
            left: 12,
            child: _Keep(
                '${_rows(v, const {2, 3, 4, 7, 12, 13, 14, 15, 18, 19, 23}, only: s.localId)}|$_base',
                () => _kit(me))),
      if (boss != null)
        Positioned(
          top: 128,
          left: 0,
          right: 0,
          child: Center(
            child: _Keep('${boss.uid}|${boss.hp}|${v.json['bs']}|$_base', () => SizedBox(
              width: 420,
              child: Column(children: [
                Text(d.t('boss.${boss.def.id}'), style: _title(RetroType.label, ProtoColors.red)),
                const SizedBox(height: 4),
                _bar(boss.hp, ProtoColors.red, height: 10),
                if (v.bosses[boss.uid] case final b?) ...[
                  const SizedBox(height: 4),
                  _bossTraits(b),
                ],
              ]),
            )),
          ),
        ),
      _live(_banners),
      if (v.event >= 0 && v.status == RunStatus.running)
        Positioned(top: 120, right: 12, child: _eventHud(v)),
      _live(() => [
            if (_fx.eventBanner > 0 && _fx.eventShown >= 0)
              _banner(
                  _fx.eventResult == null
                      ? d.t('event.${_fx.eventShown}.name')
                      : d.t(_fx.eventResult! ? 'event.won' : 'event.lost'),
                  _fx.eventResult == false ? ProtoColors.red : ProtoColors.holy,
                  d.sprites.misc['icon_star'],
                  top: 170),
          ]),
      if (me != null && me.blessing > 0)
        Positioned(
          bottom: 112,
          left: 0,
          right: 0,
          child: Center(
            child: Text(d.t('event.blessed', {'n': me.blessing}),
                style: _body(ProtoColors.holy)),
          ),
        ),
      _live(() => [
            if (_fx.comboShow > 0 && _fx.lastCombo >= 0)
              Positioned(
                top: 200,
                left: 0,
                right: 0,
                child: Center(
                  child: Opacity(
                    opacity: _fx.comboShow.clamp(0.0, 1.0),
                    child: Text(d.t('combo.${Combo.values[_fx.lastCombo].name}'),
                        style: _title(RetroType.label, _comboColor(_fx.lastCombo))),
                  ),
                ),
              ),
          ]),
      if (me != null && v.status == RunStatus.running)
        Positioned(
            bottom: 14,
            left: 0,
            right: 0,
            child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              _Keep(
                  '${_rows(v, const {2, 3, 7, 12, 13, 14, 15, 18, 19, 23}, only: s.localId)}|$_base',
                  () => Column(mainAxisSize: MainAxisSize.min, children: [
                        if (_ruleTag(me) case final tag?) ...[tag, const SizedBox(height: 4)],
                        _life(me),
                      ])),
              const SizedBox(height: 6),
              _Keep(
                  '${_rows(v, const {2, 3, 4, 7, 12, 13, 14, 18, 19, 23}, only: s.localId)}|$_base',
                  () => _activeHud(me)),
            ]))),
      // Only the Chronomancer has echoes (§ 13.33).
      _live(() => [
            if ((s.view ?? v).time < 8 &&
                (s.view ?? v).status == RunStatus.running &&
                me?.def.trait == HeroTrait.chrono)
              _banner(d.t('hud.echo'), ProtoColors.mint, d.sprites.misc['eco'], top: 140),
          ]),
      if (me != null && me.downed && v.status == RunStatus.running)
        Positioned(
          bottom: 130,
          left: 0,
          right: 0,
          child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(d.t('hud.downed'), style: _body(ProtoColors.gold)),
            // Second chance (§ 13.32): up whenever the player wants.
            if (me.revives > 0) ...[
              const SizedBox(height: 8),
              DsButton(d.t('hud.self_revive', {'n': me.revives}),
                  kind: DsButtonKind.primary, onPressed: s.useActive),
            ],
          ])),
        ),
      if (v.pickWait > 0 && v.pausedBy == null && v.status == RunStatus.running)
        _picking(v, me),
      if (v.pausedBy != null && v.status == RunStatus.running) _pauseMenu(v),
      if (v.status != RunStatus.running) _end(v, me),
    ];

  /// What every HUD piece's key starts with: the strings it is written in.
  String get _base => '${identityHashCode(d.strings)}';

  /// The heroes' rows of the snapshot without the fields in [skip] (or
  /// only the row of [only]): a HUD piece's key, so it rebuilds when, and
  /// only when, something it shows changed.
  String _rows(SurvivorView v, Set<int> skip, {String? only}) {
    final b = StringBuffer();
    final p = v.json['p'];
    if (p is! List) return '';
    for (final r in p) {
      if (r is! List || r.isEmpty) continue;
      if (only != null && '${r[0]}' != only) continue;
      for (var i = 0; i < r.length; i++) {
        if (skip.contains(i)) continue;
        b..write(r[i])..write('|');
      }
      b.write(';');
    }
    return b.toString();
  }

  /// HUD pieces that move by themselves (banners, the combo's fade): they
  /// redraw every frame on their own, in their place in the HUD, so the
  /// rest of it needn't.
  Widget _live(List<Widget> Function() parts) => ValueListenableBuilder<int>(
        valueListenable: _frame,
        builder: (_, __, ___) =>
            Positioned.fill(child: Stack(children: parts())),
      );

  /// Clock, level, kills and the dawn on one plate under the XP bar.
  Widget _clockPlate(SurvivorView v, ViewHero? me) => _Panel(
        padding: 8,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(formatClock(v.time), style: _title(RetroType.heading)),
          const SizedBox(height: 2),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(d.t('hud.level', {'n': v.level}), style: _body(ProtoColors.mint)),
            if (me != null) ...[
              const SizedBox(width: 12),
              Text(d.t('hud.kills', {'n': me.kills}), style: _body()),
            ],
            if (v.tier > 0) ...[
              const SizedBox(width: 12),
              Text(tierName(d.t, v.tier), style: _body(ProtoColors.red)),
            ],
          ]),
          if (v.finalSpawned)
            Text(d.t('hud.final'), style: _body(ProtoColors.red))
          else
            Text(
                d.t('hud.final_in',
                    {'time': formatClock(SurvivorCatalog.runSeconds - v.time)}),
                style: _body(ProtoColors.gold)),
        ]),
      );

  /// Under the boss bar (§ 13.21): what hurts it, what it shrugs off,
  /// its ward and whether its altars still stand.
  Widget _bossTraits(ViewBoss b) {
    Widget chip(String text, Color c) => Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
              color: const Color(0xCC0B0A14), border: Border.all(color: c)),
          child: Text(text, style: _body(c)),
        );
    String el(Element e) => d.t('element.${e.name}');
    return Wrap(alignment: WrapAlignment.center, runSpacing: 4, children: [
      if (b.immune)
        chip(d.t('boss.immune'), ProtoColors.purple)
      else if (b.ward != Element.none)
        chip(d.t('boss.ward', {'element': el(b.ward)}), _elColor(b.ward))
      else ...[
        if (b.weak != Element.none)
          chip(d.t('boss.weak', {'element': el(b.weak)}), _elColor(b.weak)),
        if (b.resist != Element.none)
          chip(d.t('boss.resist', {'element': el(b.resist)}), ProtoColors.cream),
      ],
      if (b.phase >= 2) chip(d.t('boss.phase2'), ProtoColors.red),
    ]);
  }

  /// Weapons (32 px) and passives (24 px) with level pips; a weapon
  /// ready to evolve gets a gold frame (§ 13.22).
  Widget _kit(ViewHero me) => _Panel(
        padding: 8,
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (final w in me.weapons.entries)
                  _kitSlot(
                      d.sprites.misc[WeaponKind.byName(w.key)?.sprite ?? ''],
                      w.value,
                      SurvivorCatalog.maxWeaponLevel,
                      size: 32,
                      element: _weaponElement(me, w.key),
                      ready: w.value == SurvivorCatalog.maxWeaponLevel &&
                          !me.evoLater.contains(w.key) &&
                          _partnerMaxed(me, w.key),
                      rider: switch (_fusedOf(me, w.key)) {
                        (final r, _) => d.sprites.misc[r.sprite],
                        null => null,
                      },
                      tip: w.value >= SurvivorCatalog.evoLevel
                          ? d.t('weapon.${w.key}.evo')
                          : switch (_fusedOf(me, w.key)) {
                              (_, final els) =>
                                forgeName(d.t, WeaponKind.byName(w.key)!, els),
                              null => d.t('weapon.${w.key}.name'),
                            },
                      tipBody: switch (_fusedOf(me, w.key)) {
                        (final r, final els) =>
                          '${d.t('book.fires', {
                                'base': d.t('weapon.${w.key}.name'),
                                'rider': d.t('weapon.${r.name}.name'),
                              })} ${d.t('option.forge.element', {
                                'element': elementsText(d.t, els)
                              })}',
                        null => d.t('weapon.${w.key}.desc'),
                      },
                      marked: w.key == me.mainWeapon.name &&
                          me.weaponNodes.isNotEmpty,
                      extra: [
                        if (w.key == me.mainWeapon.name &&
                            me.weaponNodes.isNotEmpty)
                          _treeLine(me),
                        if (_rankLine(me, w.key) case final line?) line,
                        if (me.evoLater.contains(w.key))
                          Text(d.t('hud.evo_later'), style: _muted()),
                        if (w.value >= SurvivorCatalog.evoLevel)
                          ..._evoEffects(me, w.key)
                        else if (_evolvesWith(w.key) case final line?)
                          line,
                      ]),
              ]),
              // § 13.41: what it takes without asking; a click asks again.
              if (me.always case final o?) ...[
                const SizedBox(height: 6),
                DsTooltip(
                  card: DsTooltipCard(title: d.t('hud.always_on', {
                    'name': d.t('option.$o.name'),
                  }), children: [
                    Text(d.t('hud.always_off_tip'), style: _muted()),
                  ]),
                  child: DsButton(
                      d.t('hud.always_on', {'name': d.t('option.$o.name')}),
                      size: DsButtonSize.compact,
                      onPressed: () => s.setAlways(null)),
                ),
              ],
              if (me.fusionReady) ...[
                const SizedBox(height: 4),
                Text(d.t('hud.forge_ready'), style: _body(ProtoColors.holy)),
              ],
              const SizedBox(height: 6),
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (final p in me.passives.entries)
                  _kitSlot(d.sprites.misc[PassiveKind.byName(p.key)?.sprite ?? ''],
                      p.value, SurvivorCatalog.maxLevel,
                      size: 24,
                      tip: d.t('passive.${p.key}.name'),
                      tipBody: d.t('passive.${p.key}.desc'),
                      extra: [
                        if (_leadsTo(me, p.key) case final line?) line,
                      ]),
              ]),
            ]),
      );

  Widget _kitSlot(ui.Image? img, int lv, int max,
      {required double size,
      Element? element,
      bool ready = false,
      bool marked = false,
      required String tip,
      String? tipBody,
      ui.Image? rider,
      List<Widget> extra = const []}) {
    final evo = lv >= SurvivorCatalog.evoLevel;
    final frame = evo
        ? ProtoColors.holy
        : ready
            ? ProtoColors.gold
            : element == null || element == Element.none
                ? const Color(0xFF3A3550)
                : elementColor(element);
    return DsTooltip(
      card: DsTooltipCard(
        title: tip,
        subtitle: evo
            ? d.t('option.evo')
            : ready
                ? d.t('hud.evo_ready')
                : d.t('hud.level_of', {'n': lv, 'max': max}),
        children: [
          if (tipBody != null) Text(tipBody, style: _muted()),
          for (final x in extra) ...[const SizedBox(height: 4), x],
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: const Color(0xAA000000),
              border: Border.all(color: frame, width: ready || evo ? 2 : 1),
            ),
            child: Stack(clipBehavior: Clip.none, children: [
              _Pix(img, size: size),
              // § 13.40: the partner it carries, small in the corner.
              if (rider != null)
                Positioned(
                  left: -4,
                  bottom: -4,
                  child: Container(
                    padding: const EdgeInsets.all(1),
                    decoration: BoxDecoration(
                      color: const Color(0xEE000000),
                      border: Border.all(color: frame),
                    ),
                    child: _Pix(rider, size: size * 0.45),
                  ),
                ),
              // A tree node works on it (§ 13.31).
              if (marked)
                Positioned(
                  right: -3,
                  top: -3,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: ProtoColors.mint,
                      border: Border.all(color: const Color(0xFF1A1420)),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 2),
          // Level pips: lit up to the current level.
          SizedBox(
            width: size + 4,
            child: evo
                ? Center(
                    child: Text(d.t('hud.evo'),
                        style: RetroType.style(RetroType.label,
                            color: ProtoColors.holy)))
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                        for (var i = 0; i < max; i++)
                          Container(
                            width: (size + 4) / max - 1,
                            height: 3,
                            margin: const EdgeInsets.only(right: 1),
                            color: i < lv
                                ? (ready ? ProtoColors.gold : ProtoColors.mint)
                                : const Color(0x55FFFFFF),
                          ),
                      ]),
          ),
        ]),
      ),
    );
  }

  /// The tree nodes on the start weapon, and Soloist's bonus (§ 13.31).
  Widget _treeLine(ViewHero me) {
    final names = [
      for (final n in me.weaponNodes)
        if (n != 'lone') d.t('tree.$n.name'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (names.isNotEmpty)
        Text(d.t('hud.tree_on', {'names': names.join(', ')}),
            style: _read(RetroType.small, color: ProtoColors.mint)),
      if (me.weaponNodes.contains('lone'))
        Text(
            d.t('hud.lone_on', {
              'pct': me.lonePct,
              'n': (me.lonePct / (SurvivorCatalog.loneEach * 100)).round(),
            }),
            style: _read(RetroType.small, color: ProtoColors.gold)),
    ]);
  }

  /// The hero's own rule (§ 13.33): a label and a bar above the life.
  Widget? _ruleTag(ViewHero me) {
    final t = me.def.trait;
    final (double k, Color c) = switch (t) {
      HeroTrait.fury => (me.rule / SurvivorCatalog.streakMax, ProtoColors.red),
      HeroTrait.affinity => (me.rule / 100, kFrost),
      HeroTrait.bulwark || HeroTrait.elemental => (1.0, ProtoColors.holy),
      HeroTrait.bloodthirst => (me.rule / 110, ProtoColors.red),
      HeroTrait.trapper || HeroTrait.engineering =>
        (me.rule / SurvivorCatalog.chargeCap, ProtoColors.gold),
      HeroTrait.necromancy => (
          me.rule / SurvivorCatalog.soulsMax(false),
          ProtoColors.purple
        ),
      _ => (-1.0, ProtoColors.cream),
    };
    final noBar = t == HeroTrait.bulwark || t == HeroTrait.elemental;
    if (k < 0) return null;
    return DsTooltip(
      card: DsTooltipCard(
        title: d.t('trait.${t.name}.name'),
        children: [Text(d.t('trait.${t.name}.desc'), style: _muted())],
      ),
      child: SizedBox(
        width: 160,
        child: Column(children: [
          Text(d.t('hud.rule.${t.name}', {'n': me.rule}),
              style: _title(RetroType.label, c)),
          const SizedBox(height: 2),
          if (!noBar) _bar(k.clamp(0.0, 1.0), c, height: 4),
        ]),
      ),
    );
  }

  /// Life, big, above the ability (§ 13.22).
  Widget _life(ViewHero me) => SizedBox(
        width: 300,
        child: Stack(alignment: Alignment.center, children: [
          Container(
            height: 16,
            decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFF1A1420), width: 2)),
            child: _bar(me.hp / me.maxHp,
                me.hp / me.maxHp < 0.3 ? ProtoColors.red : ProtoColors.green,
                height: 12),
          ),
          Text('${me.hp.ceil()} / ${me.maxHp.round()}',
              style: RetroType.style(RetroType.label, color: ProtoColors.cream)
                  .copyWith(shadows: const [
                Shadow(color: Colors.black, offset: Offset(1, 1))
              ])),
        ]),
      );

  Widget _bar(double k, Color c, {double height = 6}) => Container(
        height: height,
        color: const Color(0xCC000000),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
            widthFactor: k.clamp(0.0, 1.0), child: Container(color: c)),
      );

  static Color _comboColor(int c) =>
      const [kFrost, kShock, kFrost, kEcho][c.clamp(0, 3)];

  List<Widget> _banners() {
    final b = _fx.banners;
    if (b.containsKey(MarkKind.evolve) &&
        _fx.lastEvolved >= 0 &&
        _fx.lastEvolved < WeaponKind.values.length) {
      final w = WeaponKind.values[_fx.lastEvolved];
      return [
        _banner(
            d.t('hud.evolved', {
              'weapon': d.t('weapon.${w.name}.name'),
              'evo': d.t('weapon.${w.name}.evo'),
            }),
            ProtoColors.gold,
            d.sprites.misc[w.sprite])
      ];
    }
    if (b.containsKey(MarkKind.fusion) &&
        _fx.lastFused >= 0 &&
        _fx.lastFused < WeaponKind.values.length) {
      final w = WeaponKind.values[_fx.lastFused];
      final me = s.view?.hero(s.localId);
      final els = me?.fusedElements(w);
      if (els != null) {
        return [
          _banner(d.t('hud.forged', {'name': forgeName(d.t, w, els)}),
              elementColor(els.$1), d.sprites.misc[w.sprite])
        ];
      }
    }
    final (key, color, icon) = b.containsKey(MarkKind.finalBoss)
        ? ('hud.final_boss', ProtoColors.red, null)
        : b.containsKey(MarkKind.bossSpawn)
            ? ('hud.boss_hint', ProtoColors.red, null)
            : b.containsKey(MarkKind.siege)
                ? ('hud.siege', ProtoColors.red, null)
                : b.containsKey(MarkKind.bossChest)
                    ? ('hud.chest', ProtoColors.gold, d.sprites.misc['cofre'])
                    : b.containsKey(MarkKind.chestOpen)
                        ? ('hud.map_chest', ProtoColors.gold, d.sprites.misc['cofre'])
                        : (null, ProtoColors.gold, null);
    if (key == null) return const [];
    return [_banner(d.t(key), color, icon)];
  }

  /// The hero's ability, bottom centre and big (§ 1.1): name, key,
  /// cooldown sweep and a tooltip that says what it does.
  Widget _activeHud(ViewHero me) {
    final ready = me.activeCd <= 0;
    final a = me.active;
    return DsTooltip(
      card: DsTooltipCard(
        title: d.t('active.${a.name}.name'),
        subtitle: d.t('hud.active_tip'),
        children: [Text(d.t('active.${a.name}.desc'), style: _muted())],
      ),
      child: _Panel(
        padding: 8,
        highlight: ready ? ProtoColors.holy : null,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 44,
            height: 44,
            child: Stack(children: [
              _Pix(d.sprites.misc[me.mainWeapon.sprite],
                  size: 44, opacity: ready ? 1 : 0.4),
              if (!ready)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                      heightFactor: me.activeCd.clamp(0.0, 1.0),
                      widthFactor: 1,
                      child: Container(color: const Color(0x99000000))),
                ),
            ]),
          ),
          const SizedBox(width: 10),
          Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(d.t('active.${a.name}.name'),
                    style: _title(RetroType.label,
                        ready ? ProtoColors.holy : RetroPalette.muted)),
                Text(ready ? d.t('hud.active_ready') : d.t('hud.active_wait'),
                    style: _body(ready ? ProtoColors.gold : RetroPalette.muted)),
              ]),
          if (me.revives > 0) ...[
            const SizedBox(width: 14),
            DsTooltip(
              card: DsTooltipCard(
                  title: d.t('perk.revival.name'),
                  children: [Text(d.t('perk.revival.desc'), style: _muted())]),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                _Pix(d.sprites.misc['eco'], size: 22),
                Text('${me.revives}', style: _body(ProtoColors.gold)),
              ]),
            ),
          ],
          // Kept potions (§ 13.24): Q or a click drinks one.
          if (me.potions > 0) ...[
            const SizedBox(width: 14),
            DsTooltip(
              card: DsTooltipCard(
                  title: d.t('option.potion.name'),
                  subtitle: d.t('hud.potion_key'),
                  children: [
                    Text(d.t('hud.potion_tip', {
                      'pct': (SurvivorCatalog.potionHeal * 100).round(),
                    }), style: _muted())
                  ]),
              child: InkWell(
                onTap: s.drinkPotion,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  _potion(26),
                  Text('${me.potions} · Q', style: _body(ProtoColors.gold)),
                ]),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  /// The event in course: name, what to do and the clock.
  Widget _eventHud(SurvivorView v) => DsTooltip(
        card: DsTooltipCard(
            title: d.t('event.${v.event}.name'),
            children: [Text(d.t('event.${v.event}.desc'), style: _muted())]),
        child: _Panel(
          padding: 8,
          highlight: ProtoColors.holy,
          child: SizedBox(
            width: 220,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${d.t('event.${v.event}.name')} · ${v.eventLeft} s',
                  style: _title(RetroType.label, ProtoColors.holy)),
              const SizedBox(height: 4),
              Text(d.t('event.${v.event}.goal'), style: _muted()),
              if (v.altar case final a?) ...[
                const SizedBox(height: 4),
                _bar(a.$3, ProtoColors.holy, height: 6),
              ],
            ]),
          ),
        ),
      );

  /// Level-up: the run is stopped until everyone picked (§ 13.7).
  Widget _picking(SurvivorView v, ViewHero? me) {
    final mine = me != null && me.picks > 0 && me.offer.isNotEmpty;
    return Positioned.fill(
      child: Container(
        color: const Color(0x88000000),
        alignment: Alignment.center,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (mine) _offer(me) else
            Text(d.t('hud.you_picked'), style: _title(RetroType.label, ProtoColors.mint)),
          const SizedBox(height: 18),
          // Who the room waits for, as a list (§ 13.32).
          _Panel(
            padding: 10,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(d.t('hud.waiting_title', {'n': v.pickWait}),
                  style: _title(RetroType.label, ProtoColors.gold)),
              const SizedBox(height: 6),
              Wrap(spacing: 14, runSpacing: 6, children: [
                for (final h in v.heroes)
                  if (h.picks > 0 && h.offer.isNotEmpty)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      _Pix(d.sprites.heroes[h.heroId], size: 22),
                      const SizedBox(width: 6),
                      Text(_names[h.id] ?? h.id,
                          style: _body(ProtoColors.cream)),
                    ]),
              ]),
            ]),
          ),
          // The room's own actions, apart from the cards (§ 13.32).
          if (mine && (me.rerolls > 0 || SurvivorEngine.canPass(me.offer))) ...[
            const SizedBox(height: 14),
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (me.rerolls > 0) ...[
                DsButton(d.t('hud.reroll', {'n': me.rerolls}),
                    onPressed: s.reroll),
                const SizedBox(width: 12),
              ],
              // Taking nothing (§ 13.31): keeps slots empty for Soloist.
              if (SurvivorEngine.canPass(me.offer))
                DsButton(d.t('hud.pass'),
                    onPressed: () => s.pick(SurvivorEngine.passIndex)),
            ]),
          ],
        ]),
      ),
    );
  }

  /// Pause (§ 13.7): anyone pauses the whole room, anyone resumes.
  Widget _pauseMenu(SurvivorView v) => Positioned.fill(
        child: Container(
          color: const Color(0xAA000000),
          alignment: Alignment.center,
          child: _Panel(
            padding: 24,
            highlight: ProtoColors.gold,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(d.t('pause.title'), style: _title(RetroType.display, ProtoColors.gold)),
              const SizedBox(height: 8),
              Text(d.t('pause.by', {'name': _names[v.pausedBy] ?? v.pausedBy}),
                  style: _body()),
              Text(d.t('pause.anyone'), style: _muted()),
              const SizedBox(height: 16),
              DsButton(d.t('pause.resume'),
                  kind: DsButtonKind.primary, onPressed: () => s.setPaused(false)),
              const SizedBox(height: 8),
              if (d.audio case final au?) ...[
                DsButton(d.t('options.title'),
                    onPressed: () => SurvivorOptionsDialog.open(context, au, d.t)),
                const SizedBox(height: 8),
              ],
              DsButton(d.t('pause.exit'), onPressed: () => Navigator.pop(context)),
              const SizedBox(height: 16),
              Text(d.t('title.controls'), style: _muted(), textAlign: TextAlign.center),
            ]),
          ),
        ),
      );

  Widget _party(SurvivorView v) => _Panel(
        padding: 8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final h in v.heroes)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  _Pix(d.sprites.heroes[h.heroId], size: 22, opacity: h.downed ? 0.4 : 1),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 110,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_names[h.id] ?? h.id,
                          style: _muted(), overflow: TextOverflow.ellipsis),
                      _bar(h.hp / h.maxHp, h.downed ? ProtoColors.red : ProtoColors.green),
                    ]),
                  ),
                ]),
              ),
          ],
        ),
      );

  Widget _banner(String text, Color color, ui.Image? icon, {double top = 120}) =>
      Positioned(
        top: top,
        left: 0,
        right: 0,
        child: Center(
          child: _Panel(
            padding: 10,
            highlight: color,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[_Pix(icon, size: 28), const SizedBox(width: 8)],
              Text(text, style: _title(RetroType.label, color)),
            ]),
          ),
        ),
      );

  Widget _offer(ViewHero me) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
              me.picks > 1
                  ? '${d.t('hud.pick')}  ·  ${d.t('hud.pending', {'n': me.picks})}'
                  : d.t('hud.pick'),
              style: _title(RetroType.label, ProtoColors.gold)),
          const SizedBox(height: 8),
          if (me.offer.firstWhere((o) => o.startsWith('d:'), orElse: () => '')
              case final o when o.isNotEmpty) ...[
            _swapHeader(me, o),
            const SizedBox(height: 8),
          ],
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < me.offer.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: _optionCard(me, i),
              ),
          ]),

        ],
      );

  /// A level-up option (§ 13.22): big icon, level now → next as pips,
  /// a NEW / EVOLUTION tag, what it does, and (small) what it evolves
  /// with. The card is as wide as its text needs.
  Widget _optionCard(ViewHero me, int i) {
    final o = me.offer[i];
    final String name, desc, tag;
    var evo = false;
    var have = 0, max = 0;
    String? hint, rankText;
    Widget? hintLine;
    Color? rankColor;
    Widget? rankWidget;
    Element? accentEl;
    var swap = false;
    String kindName(String kind, String id) =>
        d.t('${kind == 'w' ? 'weapon' : 'passive'}.$id.name');
    if (o.startsWith('x:') && o.split(':').length > 2) {
      // Swapping (§ 13.27): something new while the slots are full.
      final parts = o.split(':');
      swap = true;
      name = kindName(parts[1], parts[2]);
      tag = d.t('option.swap.tag');
      // What it does, as on a normal card; the swap is the small print.
      desc = d.t('${parts[1] == 'w' ? 'weapon' : 'passive'}.${parts[2]}.desc');
      hint = d.t('option.swap.desc');
      // What it evolves with, as on any other card (§ 13.27).
      hintLine = _swapEvo(me, parts[1], parts[2]);
    } else if (o.startsWith('d:') && o.split(':').length > 4) {
      final parts = o.split(':');
      swap = true;
      // The card is what goes out (§ 13.27); what comes in is the
      // header above the row, the same for every card.
      final weapon = parts[1] == 'w';
      name = kindName(parts[1], parts[2]);
      final had = (weapon ? me.weapons : me.passives)[parts[2]] ?? 1;
      tag = d.t('option.swap.out_level', {'n': math.min(had, weapon ? SurvivorCatalog.maxWeaponLevel : SurvivorCatalog.maxLevel)});
      desc = d.t('option.swap.result', {
        'name': kindName(parts[3], parts[4]),
        'n': math.max(1, (math.min(had, SurvivorCatalog.maxWeaponLevel) + 1) ~/ 2),
      });
      final losses = [
        if (weapon && had >= SurvivorCatalog.evoLevel)
          d.t('option.swap.loses_evo')
        else if (weapon && had >= SurvivorCatalog.maxWeaponLevel)
          d.t('option.swap.loses_progress'),
        if (weapon && (me.affinity[parts[2]] ?? 0) > 0 || me.leeches(parts[2]))
          d.t('option.swap.loses_affinity'),
      ];
      if (losses.isNotEmpty) hint = losses.join(' ');
      // Taking out the partner of a carried weapon costs its evolution.
      final lost = parts[1] == 'p' ? _leadsTo(me, parts[2]) : null;
      if (lost != null) {
        final w = WeaponKind.values.firstWhere((w) =>
            w.partner.name == parts[2] &&
            (me.weapons[w.name] ?? 0) > 0 &&
            (me.weapons[w.name] ?? 0) < SurvivorCatalog.evoLevel);
        hint = [
          if (hint != null) hint,
          d.t('option.swap.breaks_evo', {'name': d.t('weapon.${w.name}.name')}),
        ].join(' ');
      }
    } else if (o == 'back') {
      name = d.t('option.back.name');
      desc = d.t('option.back.desc');
      tag = '';
    } else if (o == 'heal') {
      name = d.t('option.heal.name');
      desc = d.t('option.heal.desc');
      tag = '';
    } else if (o == 'potion') {
      // § 13.24: kept for later, drunk on Q.
      name = d.t('option.potion.name');
      desc = d.t('option.potion.desc', {
        'pct': (SurvivorCatalog.potionHeal * 100).round(),
        'max': SurvivorCatalog.maxPotions,
      });
      tag = d.t('option.potion.tag', {'n': me.potions});
    } else if (o == 'surge') {
      name = d.t('option.surge.name');
      desc = d.t('option.surge.desc', {
        'pct': (SurvivorCatalog.surgeStep * 100).round(),
      });
      tag = me.surge == 0
          ? d.t('option.new')
          : d.t('option.level', {'n': me.surge + 1});
    } else if (o.startsWith('a:') && o.endsWith(':leech')) {
      // Life steal (§ 13.25): keeps its element, heals on every blow.
      final id = o.split(':')[1];
      final w = WeaponKind.byName(id);
      evo = true;
      accentEl = null;
      name = d.t('weapon.$id.name');
      tag = d.t('option.leech.tag');
      desc = d.t('option.leech.desc', {
        'element': d.t('element.${w?.element.name ?? 'none'}'),
      });
      rankText = _rankPreview(me, 'leech', SurvivorCatalog.leechAffinity, id);
      rankColor = _leechColor;
      if (w != null) {
        hintLine = _evolvesWith(w.name);
        hint = _fusionAt(w.element, w.evoElement);
      }
    } else if (o.startsWith('a:')) {
      // Affinity (§ 13.23): the weapon picks its element.
      final parts = o.split(':');
      final w = WeaponKind.byName(parts[1]);
      final el = Element.values
          .firstWhere((e) => e.name == parts.last, orElse: () => Element.none);
      evo = true;
      accentEl = el;
      name = d.t('weapon.${parts[1]}.name');
      tag = d.t('option.affinity', {'element': d.t('element.${el.name}')});
      desc = w != null && w.element == el
          ? d.t('option.affinity_same')
          : d.t('option.affinity_desc', {'element': d.t('element.${el.name}')});
      rankText = _rankPreview(me, el.name, el.index, parts[1]);
      rankColor = elementColor(el);
      if (w != null) {
        hintLine = _evolvesWith(w.name);
        hint = _fusionAt(el, w.evoElement);
      }
    } else if (o == SurvivorEngine.evolveLater) {
      name = d.t('option.forge.later.name');
      desc = d.t('option.evo_later.desc');
      tag = d.t('option.evo');
    } else if (o == SurvivorEngine.fusionLater) {
      name = d.t('option.forge.later.name');
      desc = d.t('option.forge.later.desc');
      tag = d.t('option.forge.tag');
    } else if (o.startsWith('f:') && o.split(':').length > 2) {
      // § 13.40: two weapons into one; the recipe book says what comes out.
      final parts = o.split(':');
      final a = WeaponKind.byName(parts[1])!, b = WeaponKind.byName(parts[2])!;
      final els = SurvivorCatalog.fusedElements(
          _weaponElement(me, a.name) ?? a.element,
          _weaponElement(me, b.name) ?? b.element);
      final known = _recipes.contains(SurvivorSave.recipeKey(a, b));
      evo = true;
      accentEl = known ? els.$1 : null;
      name = d.t('option.forge.name', {
        'a': d.t('weapon.${a.name}.name'),
        'b': d.t('weapon.${b.name}.name'),
      });
      tag = d.t('option.forge.tag');
      desc = d.t('option.forge.desc', {
        'base': d.t('weapon.${a.name}.name'),
        'rider': d.t('weapon.${b.name}.name'),
      });
      rankText = known
          ? '${d.t('option.forge.result', {'name': forgeName(d.t, a, els)})}\n'
              '${d.t('option.forge.element', {'element': elementsText(d.t, els)})}'
          : '${d.t('option.forge.unknown')}\n${d.t('option.forge.element_unknown')}';
      rankColor = known ? elementColor(els.$1) : ProtoColors.holy;
      hintLine = Row(mainAxisSize: MainAxisSize.min, children: [
        _Pix(d.sprites.misc[a.sprite], size: 20),
        Text(' + ', style: _body(ProtoColors.gold)),
        _Pix(d.sprites.misc[b.sprite], size: 20),
      ]);
      hint = d.t('option.forge.left', {
        'n': me.fusions,
        'max': SurvivorCatalog.maxWeapons,
      });
    } else if (o.startsWith('e:')) {
      final parts = o.split(':');
      final id = parts[1];
      final w = WeaponKind.byName(id);
      evo = true;
      name = d.t('weapon.$id.evo');
      // § 13.37: the form's name leads, so three cards read apart.
      tag = parts.length > 2 && EvoForm.byName(parts[2]) != null
          ? '${d.t('option.evo')} · ${d.t('option.form.${parts[2]}.name')}'
          : d.t('option.evo');
      if (parts.length > 2) {
        // Minions turn into a Legion (§ 13.30): say what that is.
        desc = id == 'minions'
            ? '${_evoChoice(parts[2])} ${d.t('weapon.minions.evo_desc')}'
            : _evoChoice(parts[2]);
        if (w != null) {
          final a = me.affinity[id];
          final base = a == null || a <= 0 || a >= Element.values.length
              ? w.element
              : Element.values[a];
          if (base != Element.none) {
            final f = fusionId(base, w.evoElement);
            hint = '${d.t('fusion.$f.name')}: ${d.t('fusion.$f.desc')}';
          }
        }
      } else {
        desc = d.t('option.evo_desc', {
          'element': d.t('element.${w?.evoElement.name ?? 'none'}'),
        });
      }
    } else {
      final weapon = o.startsWith('w:');
      final kind = weapon ? 'weapon' : 'passive';
      final id = o.substring(2);
      name = d.t('$kind.$id.name');
      desc = d.t('$kind.$id.desc');
      have = (weapon ? me.weapons : me.passives)[id] ?? 0;
      max = weapon ? SurvivorCatalog.maxWeaponLevel : SurvivorCatalog.maxLevel;
      tag = have == 0 ? d.t('option.new') : d.t('option.level', {'n': have + 1});
      hintLine = weapon ? _evolvesWith(id) : _leadsTo(me, id);
      if (weapon && me.rank(id) > 0) {
        // Leveling a weapon raises its affinity too (§ 13.26).
        final el = _weaponElement(me, id) ?? Element.none;
        final kind = me.leeches(id) ? 'leech' : el.name;
        final r = me.rank(id), next = me.rank(id, level: have + 1);
        rankWidget = _rankGrowth(
            kind, r, next, kind == 'leech' ? _leechColor : elementColor(el));
      }
    }
    final accent = swap
        ? ProtoColors.mint
        : accentEl != null
        ? elementColor(accentEl)
        : o.endsWith(':leech')
            ? _leechColor
            : evo
            ? ProtoColors.holy
            : ProtoColors.gold;
    final card = InkWell(
      onTap: () => s.pick(i),
      child: ConstrainedBox(
        // Five cards (affinity with life steal) need narrower ones.
        constraints: me.offer.length >= 6
            ? const BoxConstraints(minWidth: 150, maxWidth: 180, minHeight: 120)
            : me.offer.length >= 5
            ? const BoxConstraints(minWidth: 190, maxWidth: 230, minHeight: 150)
            : const BoxConstraints(minWidth: 220, maxWidth: 290, minHeight: 150),
        child: IntrinsicWidth(
          child: _Panel(
            padding: 10,
            highlight: accent,
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                          color: const Color(0xAA000000),
                          border: Border.all(color: accent, width: 1.5)),
                      child: o == 'heal' || o == 'potion'
                          ? _potion(40)
                          : _Pix(d.sprites.optionIcon(o), size: 40),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name, style: _title(RetroType.label, ProtoColors.cream)),
                            const SizedBox(height: 4),
                            if (tag.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 5, vertical: 1),
                                color: (evo || have == 0 ? accent : ProtoColors.mint)
                                    .withValues(alpha: 0.25),
                                child: Text(tag,
                                    style: _body(evo || have == 0
                                        ? accent
                                        : ProtoColors.mint)),
                              ),
                          ]),
                    ),
                    const SizedBox(width: 8),
                    Text('${i + 1}', style: _title(RetroType.label, ProtoColors.gold)),
                  ]),
                  if (max > 0) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      for (var k = 0; k < max; k++)
                        Container(
                          width: 14,
                          height: 5,
                          margin: const EdgeInsets.only(right: 2),
                          color: k < have
                              ? ProtoColors.mint
                              : k == have
                                  ? ProtoColors.gold
                                  : const Color(0x44FFFFFF),
                        ),
                    ]),
                  ],
                  const SizedBox(height: 8),
                  Text(desc, style: _body()),
                  if (rankWidget != null) ...[
                    const SizedBox(height: 6),
                    rankWidget,
                  ],
                  if (rankText != null) ...[
                    const SizedBox(height: 6),
                    Text(rankText, style: _body(rankColor ?? RetroPalette.ink)),
                  ],
                  if (hintLine != null) ...[
                    const SizedBox(height: 6),
                    hintLine,
                  ],
                  if (hint != null) ...[
                    const SizedBox(height: 6),
                    Text(hint, style: _muted()),
                  ],
                ]),
          ),
        ),
      ),
    );
    // Everything maxed: this one from now on, without asking (§ 13.41).
    if (SurvivorEngine.alwaysOptions.contains(o)) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        card,
        const SizedBox(height: 4),
        DsTooltip(
          card: DsTooltipCard(title: d.t('hud.always'), children: [
            Text(d.t(o == 'potion' ? 'hud.always_tip_potion' : 'hud.always_tip'),
                style: _muted()),
          ]),
          child: DsButton(d.t('hud.always'),
              size: DsButtonSize.compact, onPressed: () => s.setAlways(o)),
        ),
      ]);
    }
    // Throw it out for the rest of the run (§ 13.23).
    if (!(o.startsWith('w:') || o.startsWith('p:')) || me.banishes <= 0) return card;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      card,
      const SizedBox(height: 4),
      DsButton(d.t('hud.banish', {'n': me.banishes}),
          size: DsButtonSize.compact, onPressed: () => s.banish(i)),
    ]);
  }

  static const _leechColor = Color(0xFFE0485A);

  /// "Rank 3: burns 31% (39% on level up) of the blow per second." for
  /// a weapon with an affinity (§ 13.26); life steal gets its heart.
  Widget? _rankLine(ViewHero me, String weapon) {
    final r = me.rank(weapon);
    if (r == 0) return null;
    final leech = me.leeches(weapon);
    final el = _weaponElement(me, weapon) ?? Element.none;
    // The tooltip says what it does now; the level-up card says what
    // the next level adds.
    final kind = leech ? 'leech' : el.name;
    final text = d.t('hud.rank', {
      'name': _affinityName(kind),
      'effect': _rankEffect(kind, r, r),
    });
    return leech
        ? _iconLine(d.sprites.misc['icon_heart'], text, color: _leechColor)
        : Text(text, style: _body(elementColor(el)));
  }

  /// What rank [r] of an affinity does, each figure followed by what it
  /// becomes at rank [next] when that is higher (§ 13.26).
  String _rankEffect(String kind, int r, int next) {
    String pct(double Function(int) f) {
      String fmt(double x) {
        final v = x * 100;
        return v == v.roundToDouble() || v >= 10
            ? '${v.round()}'
            : v.toStringAsFixed(1);
      }

      final a = fmt(f(r)), b = fmt(f(next));
      return a == b ? '$a%' : d.t('hud.pct_from_to', {'a': a, 'b': b});
    }

    return switch (kind) {
      'fire' => d.t('rank.fire', {'burn': pct(SurvivorCatalog.burnPct)}),
      'frost' => d.t('rank.frost', {
          'slow': pct(SurvivorCatalog.slowPct),
          'freeze': pct(SurvivorCatalog.freezePct),
          'bite': pct(SurvivorCatalog.bitePct),
        }),
      'shock' => d.t('rank.shock', {'amp': pct(SurvivorCatalog.ampPct)}),
      'echo' => d.t('rank.echo', {'reson': pct(SurvivorCatalog.resonPct)}),
      'leech' => d.t('rank.leech', {
          'heal': pct(SurvivorCatalog.leechPct),
          'cap': pct(SurvivorCatalog.leechCapPct),
        }),
      _ => '',
    };
  }

  /// The figures of an affinity, as (label key, value by rank).
  static List<(String, double Function(int))> _rankStats(String kind) =>
      switch (kind) {
        'fire' => [('burn', SurvivorCatalog.burnPct)],
        'frost' => [
            ('slow', SurvivorCatalog.slowPct),
            ('freeze', SurvivorCatalog.freezePct),
            ('bite', SurvivorCatalog.bitePct),
          ],
        'shock' => [('amp', SurvivorCatalog.ampPct)],
        'echo' => [('reson', SurvivorCatalog.resonPct)],
        'leech' => [
            ('heal', SurvivorCatalog.leechPct),
            ('cap', SurvivorCatalog.leechCapPct),
          ],
        _ => const [],
      };

  static String _pctText(double x) {
    final v = x * 100;
    return v == v.roundToDouble() || v >= 10
        ? '${v.round()}%'
        : '${v.toStringAsFixed(1)}%';
  }

  /// The level-up card of a weapon with an affinity (§ 13.26): its name
  /// and one row per figure, "Frena 50% [up] 55%", the new value green.
  Widget _rankGrowth(String kind, int r, int next, Color color) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(d.t('option.rank_up', {'name': _affinityName(kind)}),
              style: _body(color)),
          for (final (key, f) in _rankStats(kind))
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${d.t('stat.$key')}  ', style: _muted()),
                Text(_pctText(f(r)), style: _body()),
                if (_pctText(f(next)) != _pctText(f(r))) ...[
                  const SizedBox(width: 4),
                  _Pix(d.sprites.misc['icon_up'], size: 12),
                  const SizedBox(width: 4),
                  Text(_pctText(f(next)), style: _body(ProtoColors.mint)),
                ],
              ]),
            ),
        ],
      );

  /// The line of an affinity card: what it does when picked, and that
  /// it grows with the weapon (§ 13.26).
  String _rankPreview(ViewHero me, String kind, int index, String weapon) {
    final r = (SurvivorCatalog.affinityRank(
                SurvivorCatalog.affinityLevel, me.sharing(index) + 1) +
            (me.rankBonus[weapon] ?? 0))
        .clamp(1, SurvivorCatalog.maxRank);
    final e = _rankEffect(kind, r, r);
    return d.t('option.rank_new',
        {'effect': e.isEmpty ? e : e[0].toUpperCase() + e.substring(1)});
  }

  /// "Escarcha", "Robo de vida": the affinity's name for its lines.
  String _affinityName(String kind) {
    final n = kind == 'leech' ? d.t('rank.leech_name') : d.t('element.$kind');
    return n.isEmpty ? n : n[0].toUpperCase() + n.substring(1);
  }

  /// The potion: its flask and the liquid tinted red, like the item.
  Widget _potion(double size) => Stack(children: [
        _Pix(d.sprites.misc['pocion'], size: size),
        _Pix(d.sprites.misc['pocion_acento'],
            size: size, tint: const Color(0xFFE0485A)),
      ]);

  /// A small pixel icon next to a muted line, so a hint names what to
  /// look for at the next level-up by its picture too (§ 13.24).
  Widget _iconLine(ui.Image? img, String text, {Color? color}) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        _Pix(img, size: 16),
        const SizedBox(width: 6),
        Flexible(
            child: Text(text,
                style: color == null ? _muted() : _body(color))),
      ]);

  /// Whether [weapon]'s partner passive is at its top level: only then
  /// is its evolution offered (§ 13.24).
  bool _partnerMaxed(ViewHero me, String weapon) {
    final partner = WeaponKind.byName(weapon)?.partner.name;
    return partner != null && (me.passives[partner] ?? 0) >= SurvivorCatalog.maxLevel;
  }

  /// What a swap brings in (§ 13.27), above the cards that choose what
  /// goes out: icon, name, what it does and what it evolves with.
  Widget _swapHeader(ViewHero me, String o) {
    final parts = o.split(':');
    final kind = parts[3], id = parts[4];
    final noun = kind == 'w' ? 'weapon' : 'passive';
    final evo = _swapEvo(me, kind, id);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: _Panel(
        padding: 10,
        highlight: ProtoColors.mint,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _Pix(d.sprites.optionIcon('$kind:$id'), size: 40),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(d.t('option.swap.in', {'name': d.t('$noun.$id.name')}),
                      style: _title(RetroType.label, ProtoColors.mint)),
                  const SizedBox(height: 4),
                  Text(d.t('$noun.$id.desc'), style: _body()),
                  if (evo != null) ...[const SizedBox(height: 4), evo],
                  const SizedBox(height: 4),
                  Text(d.t('option.swap.pick_out'), style: _body(ProtoColors.holy)),
                ]),
          ),
        ]),
      ),
    );
  }

  /// The evolution line of what a swap brings in: a weapon's partner
  /// passive, or the carried weapon a passive takes further.
  /// What the weapon's evolution adds, with what that fusion does.
  String _fusionAt(Element base, Element evo) {
    final f = fusionId(base, evo);
    return d.t('option.fusion_at', {
      'fusion': d.t('fusion.$f.name'),
      'desc': d.t('fusion.$f.desc'),
    });
  }

  Widget? _swapEvo(ViewHero me, String kind, String id) =>
      kind == 'w' ? _evolvesWith(id) : _leadsTo(me, id);

  /// "Evolves with [icon] Vitality maxed."
  Widget? _evolvesWith(String weapon) {
    final partner = WeaponKind.byName(weapon)?.partner;
    if (partner == null) return null;
    return _iconLine(d.sprites.misc[partner.sprite],
        d.t('option.evolves_with', {'name': d.t('passive.${partner.name}.name')}));
  }

  /// "Takes [icon] Sun Edge further." for a passive that is the partner
  /// of a weapon the hero carries and has not evolved yet.
  Widget? _leadsTo(ViewHero me, String passive) {
    final w = WeaponKind.values
        .where((w) =>
            w.partner.name == passive &&
            (me.weapons[w.name] ?? 0) > 0 &&
            (me.weapons[w.name] ?? 0) < SurvivorCatalog.evoLevel)
        .firstOrNull;
    if (w == null) return null;
    return _iconLine(d.sprites.misc[w.sprite],
        d.t('option.evolves', {'name': d.t('weapon.${w.name}.evo')}));
  }

  /// The text of an evolution choice: a form (§ 13.37) or an old axis.
  String _evoChoice(String c) => d.t(EvoForm.byName(c) != null
      ? 'option.form.$c'
      : 'option.axis.$c');

  /// The evolved weapon's tooltip names its form first (§ 13.37).
  String _evoLine(String c) => EvoForm.byName(c) != null
      ? '${d.t('option.form.$c.name')}: ${d.t('option.form.$c')}'
      : d.t('option.axis.$c');

  /// What an evolved weapon carries (§ 13.24): the base boost, the axis
  /// it picked and the fusion of its two elements.
  List<Widget> _evoEffects(ViewHero me, String weapon) {
    final w = WeaponKind.byName(weapon);
    if (w == null) return const [];
    final axis = me.evoAxis[weapon];
    final base = _weaponElement(me, weapon) ?? w.element;
    final fusion = base == Element.none ? null : fusionId(base, w.evoElement);
    return [
      Text(d.t('hud.evo_effects', {'element': d.t('element.${w.evoElement.name}')}),
          style: _body(ProtoColors.holy)),
      if (axis != null) Text(_evoLine(axis), style: _body(ProtoColors.cream)),
      if (fusion != null)
        Text('${d.t('fusion.$fusion.name')}: ${d.t('fusion.$fusion.desc')}',
            style: _muted()),
    ];
  }

  Widget _end(SurvivorView v, ViewHero? me) {
    final win = v.status == RunStatus.victory;
    return Positioned.fill(
      child: Container(
        color: const Color(0xAA000000),
        alignment: Alignment.center,
        child: _Panel(
          padding: 24,
          highlight: win ? ProtoColors.gold : ProtoColors.red,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(win ? d.t('end.victory') : d.t('end.defeat'),
                style: _title(RetroType.display, win ? ProtoColors.gold : ProtoColors.red)),
            const SizedBox(height: 8),
            Text(win ? d.t('end.victory_sub') : d.t('end.defeat_sub'), style: _muted()),
            const SizedBox(height: 12),
            Text(
                d.t('end.stats', {
                  'time': formatClock(v.time),
                  'kills': me?.kills ?? 0,
                  'level': v.level,
                }),
                style: _body()),
            Text(d.t('end.bosses', {'n': v.bossesKilled}), style: _muted()),
            const SizedBox(height: 8),
            Row(mainAxisSize: MainAxisSize.min, children: [
              _Pix(d.sprites.misc['icon_diamond'], size: 24, tint: ProtoColors.gold),
              const SizedBox(width: 6),
              Text(d.t('end.essence', {'n': _earned}), style: _title(RetroType.label, ProtoColors.gold)),
              // Mastery of the hero played (§ 13.33).
              if (_mastery case (final hero, final xp, final before, final after)) ...[
                const SizedBox(height: 4),
                Text(d.t('mastery.gain', {'hero': d.t('hero.$hero'), 'xp': xp}),
                    style: _body(ProtoColors.mint)),
                if (after > before)
                  Text(d.t('mastery.up', {'hero': d.t('hero.$hero'), 'n': after}),
                      style: _title(RetroType.label, ProtoColors.holy)),
              ],
            ]),
            if (_unlockedMap != null) ...[
              const SizedBox(height: 8),
              Text(d.t('end.map_unlocked', {'map': _unlockedMap}),
                  style: _title(RetroType.label, ProtoColors.gold)),
            ],
            if (_tierOpened != null) ...[
              const SizedBox(height: 8),
              Text(d.t('end.tier_unlocked', {'tier': tierName(d.t, _tierOpened!)}),
                  style: _title(RetroType.label, ProtoColors.red)),
            ],
            for (final a in _achieved) ...[
              const SizedBox(height: 8),
              Row(mainAxisSize: MainAxisSize.min, children: [
                _Pix(d.sprites.misc[a.sprite], size: 22),
                const SizedBox(width: 6),
                Text(d.t('end.achievement', {'name': d.t('ach.${a.id}.name')}),
                    style: _title(RetroType.label, ProtoColors.holy)),
              ]),
              Text(rewardText(d.t, a), style: _body(ProtoColors.mint)),
            ],
            if (_goal != null) ...[
              const SizedBox(height: 8),
              Text(_goal!, style: _body(ProtoColors.mint)),
            ],
            const SizedBox(height: 16),
            Row(mainAxisSize: MainAxisSize.min, children: [
              DsButton(d.t(s.isHost && s.seats.length > 1 ? 'end.close_room' : 'end.exit'),
                  onPressed: () => Navigator.pop(context)),
              const SizedBox(width: 12),
              if (s.isHost) ...[
                DsButton(d.t('end.to_room'), onPressed: s.backToLobby),
                const SizedBox(width: 12),
                DsButton(d.t('end.again'), kind: DsButtonKind.primary, onPressed: s.start),
              ] else
                Text(d.t('end.wait'), style: _muted()),
            ]),
          ]),
        ),
      ),
    );
  }
}


/// "Normal", "Vigilia I"… (§ 13.14).
String tierName(String Function(String, [Map<String, Object?>]) t, int tier) =>
    tier == 0 ? t('tier.normal') : t('tier.n', {'n': const ['I', 'II', 'III', 'IV', 'V'][(tier - 1).clamp(0, 4)]});

/// The element a hero's weapon hits with: its affinity or its own.
Color _elColor(Element e) => elementColor(e);

Element? _weaponElement(ViewHero me, String weapon) {
  if (WeaponKind.byName(weapon) case final w?) {
    if (me.fusedElements(w) case final f?) return f.$1;
  }
  final a = me.affinity[weapon];
  if (a != null && a > 0 && a < Element.values.length) return Element.values[a];
  return WeaponKind.byName(weapon)?.element;
}

/// A fused weapon's name (§ 13.40): its base and its mix.
String forgeName(String Function(String, [Map<String, Object?>]) t, WeaponKind base,
        (Element, Element) els) =>
    t('forge.name', {
      'weapon': t('weapon.${base.name}.name'),
      'mix': t('forge.mix.${SurvivorCatalog.mixKey(els)}'),
    });

/// An element pair as words: "agua", "fuego + rayo".
String elementsText(
        String Function(String, [Map<String, Object?>]) t, (Element, Element) els) =>
    els.$2 == Element.none || els.$2 == els.$1
        ? t('element.${els.$1.name}')
        : '${t('element.${els.$1.name}')} + ${t('element.${els.$2.name}')}';

/// What an achievement gives, as one line.
String rewardText(String Function(String, [Map<String, Object?>]) t, Achievement a) =>
    switch (a.reward) {
      RewardKind.weapon => t('ach.reward_weapon', {'name': t('weapon.${a.value}.name')}),
      RewardKind.hero => t('ach.reward_hero', {'name': t('hero.${a.value}')}),
      RewardKind.essence => t('ach.reward_essence', {'n': a.value}),
      RewardKind.passive => t('ach.reward_passive', {'name': t('passive.${a.value}.name')}),
    };

/// The vigil levels of a map: Normal and I–V; the ones not won yet are
/// grey with the reason on hover.
class TierRow extends StatelessWidget {
  const TierRow(
      {super.key,
      required this.t,
      required this.current,
      required this.maxOpen,
      required this.onPick});
  final String Function(String, [Map<String, Object?>]) t;
  final int current, maxOpen;
  final void Function(int) onPick;

  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i <= SurvivorCatalog.maxTier; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: DsTooltip(
                card: DsTooltipCard(
                    title: tierName(t, i),
                    children: [
                      Text(
                          i <= maxOpen || i == 0
                              ? (i == 0 ? t('tier.normal_desc') : t('tier.desc', {'n': i * 40, 'e': i * 30}))
                              : t('tier.locked'),
                          style: _read(RetroType.small, color: RetroPalette.muted)),
                      // The rule each level adds (§ 13.21), and the ones
                      // it keeps from below.
                      for (var k = 1; k <= i && i <= math.max(0, maxOpen); k++)
                        Text('· ${t('tier.rule$k')}',
                            style: _read(RetroType.small,
                                color: k == i ? ProtoColors.red : RetroPalette.muted)),
                    ]),
                child: InkWell(
                  onTap: i <= math.max(0, maxOpen) ? () => onPick(i) : null,
                  child: Container(
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i <= math.max(0, maxOpen)
                          ? (i == 0 ? const Color(0xFF1E2A4A) : Color.lerp(const Color(0xFF3A1E2A), const Color(0xFF7A1E2A), i / 5))
                          : const Color(0xFF2A2A2A),
                      border: Border.all(
                          color: current == i ? ProtoColors.gold : RetroPalette.panelDark,
                          width: 2),
                    ),
                    child: Text(i == 0 ? t('tier.short_normal') : const ['I', 'II', 'III', 'IV', 'V'][i - 1],
                        style: _read(RetroType.small,
                            color: i <= math.max(0, maxOpen) ? ProtoColors.cream : RetroPalette.muted)),
                  ),
                ),
              ),
            ),
          ),
      ]);
}

/// Every achievement in a grid: goal, progress and reward (§ 13.13).
class _AchievementsDialog extends StatefulWidget {
  const _AchievementsDialog({required this.d, required this.save});
  final SurvivorDeps d;
  final SurvivorSave save;

  @override
  State<_AchievementsDialog> createState() => _AchievementsDialogState();
}

class _AchievementsDialogState extends State<_AchievementsDialog> {
  SurvivorDeps get d => widget.d;
  SurvivorSave get save => widget.save;

  /// Subtab (§ 13.30): 0 weapons, 1 heroes, 2 the rest.
  int _tab = 0;

  static int _tabOf(Achievement a) => switch (a.reward) {
        RewardKind.weapon => 0,
        RewardKind.hero => 1,
        _ => 2,
      };

  @override
  Widget build(BuildContext context) => Center(
        child: SizedBox(
          width: 900,
          child: Material(
            type: MaterialType.transparency,
            child: _Panel(
              highlight: ProtoColors.gold,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(d.t('ach.title'), style: _title(RetroType.heading, ProtoColors.gold)),
                const SizedBox(height: 4),
                Text(d.t('ach.count', {
                  'n': save.done.length,
                  'max': Achievements.all.length,
                }), style: _muted()),
                const SizedBox(height: 8),
                DsTabBar(
                    tabs: [
                      for (final k in const ['weapons', 'heroes', 'other'])
                        DsTab(d.t('ach.tab.$k')),
                    ],
                    index: _tab,
                    onChanged: (i) => setState(() => _tab = i)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 420,
                  child: GridView.count(
                    crossAxisCount: 4,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                    childAspectRatio: 1.5,
                    children: [
                      for (final a in Achievements.all)
                        if (_tabOf(a) == _tab) _card(a),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                DsButton(d.t('options.close'),
                    kind: DsButtonKind.primary, onPressed: () => Navigator.pop(context)),
              ]),
            ),
          ),
        ),
      );

  Widget _card(Achievement a) {
    final done = save.achieved(a);
    final n = math.min(save.stat(a.stat), a.target);
    return _Panel(
      padding: 8,
      highlight: done ? ProtoColors.holy : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _Pix(d.sprites.misc[a.sprite], size: 20, opacity: done ? 1 : 0.5),
          const SizedBox(width: 6),
          Expanded(
            child: Text(d.t('ach.${a.id}.name'),
                overflow: TextOverflow.ellipsis,
                style: _body(done ? ProtoColors.holy : ProtoColors.cream)),
          ),
        ]),
        const SizedBox(height: 4),
        Expanded(child: Text(d.t('ach.${a.id}.desc', {'n': a.target}), style: _muted())),
        Container(
          height: 6,
          color: const Color(0xCC000000),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
              widthFactor: n / a.target,
              child: Container(color: done ? ProtoColors.holy : ProtoColors.gold)),
        ),
        const SizedBox(height: 2),
        Row(children: [
          Text('$n/${a.target}', style: _body(ProtoColors.gold)),
          const Spacer(),
          Flexible(
            child: Text(rewardText(d.t, a),
                overflow: TextOverflow.ellipsis,
                style: _body(done ? ProtoColors.mint : RetroPalette.muted)),
          ),
        ]),
      ]),
    );
  }
}

// ======================================================================
// Recipe book (§ 13.40)
// ======================================================================

/// The fusions this profile found: a grid filtered by weapon, the picked
/// recipe's detail on the right.
class _RecipeBook extends StatefulWidget {
  const _RecipeBook({required this.d, required this.save});
  final SurvivorDeps d;
  final SurvivorSave save;

  @override
  State<_RecipeBook> createState() => _RecipeBookState();
}

class _RecipeBookState extends State<_RecipeBook> {
  SurvivorDeps get d => widget.d;

  /// The weapon the grid is filtered by; null = all of them.
  WeaponKind? _filter;
  String? _picked;

  static final _weapons = [
    for (final w in WeaponKind.values)
      if (!SurvivorCatalog.unfusable.contains(w)) w,
  ];

  static int get _total => _weapons.length * (_weapons.length - 1) ~/ 2;

  List<(WeaponKind, WeaponKind)> get _found => [
        for (final r in widget.save.recipes.toList()..sort())
          if (r.split('+') case [final a, final b]
              when WeaponKind.byName(a) != null && WeaponKind.byName(b) != null)
            (WeaponKind.byName(a)!, WeaponKind.byName(b)!),
      ];

  @override
  Widget build(BuildContext context) {
    final all = _found;
    final shown = [
      for (final r in all)
        if (_filter == null || r.$1 == _filter || r.$2 == _filter) r,
    ];
    final pick = shown
        .where((r) => SurvivorSave.recipeKey(r.$1, r.$2) == _picked)
        .firstOrNull ??
        shown.firstOrNull;
    return Center(
      child: SizedBox(
        width: 980,
        child: Material(
          type: MaterialType.transparency,
          child: _Panel(
            highlight: ProtoColors.holy,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(d.t('book.title'), style: _title(RetroType.heading, ProtoColors.holy)),
              const SizedBox(height: 4),
              Text(d.t('book.count', {'n': all.length, 'total': _total}), style: _muted()),
              const SizedBox(height: 8),
              // The filter: every weapon that fuses, as a small icon.
              Wrap(spacing: 4, runSpacing: 4, alignment: WrapAlignment.center, children: [
                _chip(null),
                for (final w in _weapons) _chip(w),
              ]),
              const SizedBox(height: 8),
              SizedBox(
                height: 400,
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    flex: 3,
                    child: all.isEmpty || shown.isEmpty
                        ? Center(
                            child: Text(
                                d.t(all.isEmpty ? 'book.empty' : 'book.none_for'),
                                textAlign: TextAlign.center,
                                style: _muted()))
                        : GridView.count(
                            crossAxisCount: 3,
                            mainAxisSpacing: 6,
                            crossAxisSpacing: 6,
                            childAspectRatio: 2.4,
                            children: [for (final r in shown) _card(r, r == pick)],
                          ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 300,
                    child: pick == null
                        ? Center(child: Text(d.t('book.pick'), style: _muted()))
                        : _detail(pick),
                  ),
                ]),
              ),
              const SizedBox(height: 10),
              DsButton(d.t('options.close'),
                  kind: DsButtonKind.primary, onPressed: () => Navigator.pop(context)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _chip(WeaponKind? w) {
    final on = _filter == w;
    final body = w == null
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            child: Text(d.t('book.all'), style: _body(on ? ProtoColors.holy : ProtoColors.cream)),
          )
        : _Pix(d.sprites.misc[w.sprite], size: 22, opacity: on ? 1 : 0.7);
    final chip = InkWell(
      onTap: () => setState(() => _filter = w),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: const Color(0xAA000000),
          border: Border.all(color: on ? ProtoColors.holy : const Color(0xFF3A3550)),
        ),
        child: body,
      ),
    );
    return w == null
        ? chip
        : DsTooltip(card: DsTooltipCard(title: d.t('weapon.${w.name}.name')), child: chip);
  }

  (Element, Element) _els((WeaponKind, WeaponKind) r) =>
      SurvivorCatalog.fusedElements(r.$1.element, r.$2.element);

  Widget _card((WeaponKind, WeaponKind) r, bool picked) {
    final els = _els(r);
    return InkWell(
      onTap: () => setState(() => _picked = SurvivorSave.recipeKey(r.$1, r.$2)),
      child: _Panel(
        padding: 6,
        highlight: picked ? elementColor(els.$1) : null,
        child: Row(children: [
          _Pix(d.sprites.misc[r.$1.sprite], size: 24),
          _Pix(d.sprites.misc[r.$2.sprite], size: 16),
          const SizedBox(width: 6),
          Expanded(
            child: Text(forgeName(d.t, r.$1, els),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _body(elementColor(els.$1))),
          ),
        ]),
      ),
    );
  }

  Widget _detail((WeaponKind, WeaponKind) r) {
    final els = _els(r);
    final react = els.$2 == Element.none ? null : fusionId(els.$1, els.$2);
    return _Panel(
      padding: 10,
      highlight: elementColor(els.$1),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _Pix(d.sprites.misc[r.$1.sprite], size: 40),
          Text(' + ', style: _title(RetroType.label, ProtoColors.gold)),
          _Pix(d.sprites.misc[r.$2.sprite], size: 40),
        ]),
        const SizedBox(height: 8),
        Text(forgeName(d.t, r.$1, els), style: _title(RetroType.label, elementColor(els.$1))),
        const SizedBox(height: 4),
        Text(d.t('book.made_of', {
          'a': d.t('weapon.${r.$1.name}.name'),
          'b': d.t('weapon.${r.$2.name}.name'),
        }), style: _muted()),
        const SizedBox(height: 8),
        Text(d.t('option.forge.element', {'element': elementsText(d.t, els)}),
            style: _body(elementColor(els.$1))),
        if (els.$2 == Element.none && !Element.base.contains(els.$1)) ...[
          const SizedBox(height: 4),
          Text(d.t('status.${els.$1.name}'), style: _body()),
        ],
        if (react != null) ...[
          const SizedBox(height: 4),
          Text(d.t('book.on_hit', {
            'name': d.t('fusion.$react.name'),
            'desc': d.t('fusion.$react.desc'),
          }), style: _body()),
        ],
        const SizedBox(height: 8),
        Text(d.t('book.fires', {
          'base': d.t('weapon.${r.$1.name}.name'),
          'rider': d.t('weapon.${r.$2.name}.name'),
        }), style: _muted()),
      ]),
    );
  }
}

// ======================================================================
// Room shop (§ 13.22)
// ======================================================================

/// The room's shop: heroes and altar as tabs, each a grid with the
/// picked item's detail on the right. Spends this player's essence.
class _Shop extends StatefulWidget {
  const _Shop(
      {required this.d,
      required this.save,
      required this.hero,
      required this.onHero,
      required this.onChanged});
  final SurvivorDeps d;
  final SurvivorSave save;

  /// The hero this player has in the room.
  final String hero;
  final ValueChanged<String> onHero;

  /// Essence was spent: save and tell the room.
  final VoidCallback onChanged;

  @override
  State<_Shop> createState() => _ShopState();
}

class _ShopState extends State<_Shop> {
  int _tab = 0, _perkTab = 0;
  String? _heroShown;
  MetaPerk _perkShown = MetaPerk.values.first;
  TreeNode _nodeShown = TreeNode.edge;

  SurvivorDeps get d => widget.d;
  SurvivorSave get save => widget.save;

  @override
  Widget build(BuildContext context) => _Panel(
        padding: 16,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: DsTabBar(
                    tabs: [
                      DsTab(d.t('title.heroes')),
                      DsTab(d.t('tree.tab')),
                      DsTab(d.t('title.shop')),
                    ],
                    index: _tab,
                    onChanged: (i) => setState(() => _tab = i)),
              ),
              const SizedBox(width: 12),
              _essenceTip(Row(mainAxisSize: MainAxisSize.min, children: [
                Text(d.t('title.you_have'), style: _muted()),
                const SizedBox(width: 6),
                _Pix(d.sprites.misc['icon_diamond'], size: 24, tint: ProtoColors.gold),
                const SizedBox(width: 4),
                Text('${save.essence}', style: _title(RetroType.label, ProtoColors.gold)),
              ])),
            ]),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: switch (_tab) {
                0 => _heroGrid(),
                1 => _treeGrid(),
                _ => _perkGrid(),
              }),
              const SizedBox(width: 12),
              SizedBox(
                  width: 300,
                  child: switch (_tab) {
                    0 => _heroDetail(),
                    1 => _nodeDetail(),
                    _ => _perkDetail(),
                  }),
            ]),
          ],
        ),
      );

  // -------------------------------------------------------------- heroes

  Widget _heroGrid() => GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        childAspectRatio: 0.9,
        physics: const NeverScrollableScrollPhysics(),
        children: [for (final h in SurvivorCatalog.heroes) _heroTile(h)],
      );

  Widget _heroTile(HeroDef h) {
    final owned = save.owns(h.id);
    final picked = widget.hero == h.id;
    final shown = (_heroShown ?? widget.hero) == h.id;
    return InkWell(
      onTap: () => setState(() => _heroShown = h.id),
      onDoubleTap: owned ? () => widget.onHero(h.id) : null,
      child: _Panel(
        padding: 6,
        highlight: picked
            ? ProtoColors.gold
            : shown
                ? ProtoColors.cream
                : null,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          _Pix(d.sprites.heroes[h.id], size: 44, opacity: owned ? 1 : 0.35),
          const SizedBox(height: 4),
          Text(d.t('hero.${h.id}'),
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: _body(picked ? ProtoColors.gold : RetroPalette.ink)),
          if (!owned) ...[
            const SizedBox(height: 2),
            save.heroGated(h.id)
                ? _Pix(d.sprites.misc[Achievements.forHero(h.id)!.sprite], size: 14)
                : _cost(h.cost, label: false),
          ],
        ]),
      ),
    );
  }

  Widget _heroDetail() {
    final h = SurvivorCatalog.hero(_heroShown ?? widget.hero);
    final owned = save.owns(h.id);
    final picked = widget.hero == h.id;
    return _Panel(
      padding: 12,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _Pix(d.sprites.heroes[h.id], size: 56, opacity: owned ? 1 : 0.5),
          const SizedBox(width: 8),
          Expanded(
              child: Text(d.t('hero.${h.id}'),
                  style: _title(RetroType.label, ProtoColors.gold))),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          _Pix(d.sprites.misc[save.weaponOf(h.id).sprite], size: 22),
          const SizedBox(width: 6),
          Expanded(
              child: Text(
                  d.t('title.hero_stats', {
                    'hp': h.maxHp.round(),
                    'weapon': d.t('weapon.${save.weaponOf(h.id).name}.name'),
                  }),
                  style: _body())),
        ]),
        // The Marksman picks the weapon it aims by hand (§ 13.33).
        if (h.trait == HeroTrait.volley && owned) ...[
          const SizedBox(height: 8),
          Text(d.t('marksman.pick'), style: _body(ProtoColors.gold)),
          const SizedBox(height: 4),
          Row(children: [
            for (final w in SurvivorCatalog.marksmanWeapons) ...[
              DsTooltip(
                card: DsTooltipCard(
                  title: d.t('weapon.${w.name}.name'),
                  children: [
                    Text(d.t('weapon.${w.name}.desc'), style: _muted()),
                    if (save.lockedWeapons.contains(w.name))
                      Text(d.t('marksman.locked'), style: _body(ProtoColors.purple)),
                  ],
                ),
                child: InkWell(
                  onTap: save.lockedWeapons.contains(w.name)
                      ? null
                      : () {
                    save.startWeapon[h.id] = w.name;
                    widget.onChanged();
                    setState(() {});
                  },
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: const Color(0xAA000000),
                      border: Border.all(
                          color: save.weaponOf(h.id) == w
                              ? ProtoColors.gold
                              : const Color(0xFF3A3550),
                          width: save.weaponOf(h.id) == w ? 2 : 1),
                    ),
                    child: _Pix(d.sprites.misc[w.sprite],
                        size: 28,
                        opacity: save.lockedWeapons.contains(w.name) ? 0.35 : 1),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
          ]),
        ],
        const SizedBox(height: 8),
        Text(d.t('trait.${h.trait.name}.name'), style: _body(ProtoColors.mint)),
        Text(d.t('trait.${h.trait.name}.desc'), style: _muted()),
        const SizedBox(height: 6),
        Text(d.t('active.${h.active.name}.name'), style: _body(ProtoColors.holy)),
        Text(d.t('active.${h.active.name}.desc'), style: _muted()),
        const SizedBox(height: 12),
        if (owned)
          DsButton(picked ? d.t('lobby.chosen') : d.t('lobby.choose'),
              kind: DsButtonKind.primary,
              onPressed: picked ? null : () => widget.onHero(h.id))
        else if (save.heroGated(h.id))
          _gate(Achievements.forHero(h.id)!)
        else ...[
          _cost(h.cost),
          const SizedBox(height: 6),
          DsButton(d.t('title.unlock_short'),
              kind: DsButtonKind.primary,
              onPressed: save.canUnlock(h.id)
                  ? () {
                      save.unlock(h.id);
                      widget.onChanged();
                      widget.onHero(h.id);
                    }
                  : null),
        ],
      ]),
    );
  }

  /// "Needs achievement X", with its goal and progress on hover.
  Widget _gate(Achievement a) => DsTooltip(
        card: DsTooltipCard(
            title: d.t('ach.${a.id}.name'),
            subtitle: d.t('ach.locked_by'),
            children: [
              Text(d.t('ach.${a.id}.desc', {'n': a.target}), style: _muted()),
              Text(d.t('ach.progress',
                      {'n': math.min(save.stat(a.stat), a.target), 'max': a.target}),
                  style: _body(ProtoColors.gold)),
            ]),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          _Pix(d.sprites.misc[a.sprite], size: 16),
          const SizedBox(width: 3),
          Flexible(child: Text(d.t('ach.needs'), style: _body(ProtoColors.purple))),
        ]),
      );

  // --------------------------------------------------------------- altar

  /// The Altar's perks in three subtabs (§ 13.27): power, survival and
  /// the run.
  Widget _perkGrid() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DsTabBar(
              tabs: [
                for (final k in const ['power', 'survival', 'run'])
                  DsTab(d.t('title.perk_tab.$k')),
              ],
              index: _perkTab,
              onChanged: (i) => setState(() {
                    _perkTab = i;
                    _perkShown = MetaPerk.values.firstWhere((p) => p.tab == i);
                  })),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 5,
            shrinkWrap: true,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: 0.95,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final p in MetaPerk.values)
                if (p.tab == _perkTab) _perkTile(p),
            ],
          ),
        ],
      );

  // ---------------------------------------------------------------- tree

  String get _treeHero => _heroShown ?? widget.hero;

  /// The hero's skill tree (§ 13.27): three branches side by side, each
  /// node under the one it needs.
  Widget _treeGrid() {
    final h = SurvivorCatalog.hero(_treeHero);
    final active = save.activeOf(h.id);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        _Pix(d.sprites.heroes[h.id], size: 32),
        const SizedBox(width: 8),
        Expanded(
            child: Text(d.t('hero.${h.id}'),
                style: _title(RetroType.label, ProtoColors.gold))),
        _masteryTag(h.id),
        const SizedBox(width: 12),
        Text(d.t('tree.ability', {'name': d.t('active.${active.name}.name')}),
            style: _body(ProtoColors.holy)),
        if (active != h.active) ...[
          const SizedBox(width: 8),
          DsButton(d.t('tree.use_own'),
              size: DsButtonSize.compact,
              onPressed: () {
                save.actives.remove(h.id);
                widget.onChanged();
                setState(() {});
              }),
        ],
      ]),
      const SizedBox(height: 6),
      // A real tree (§ 13.31): the hero at the root, three branches
      // growing up and apart, rows and their minor nodes in between.
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        Text(d.t('tree.zoom_hint'), style: _muted()),
        const SizedBox(width: 8),
        for (final (label, f) in [('-', 1 / 1.25), ('+', 1.25)]) ...[
          DsButton(label,
              size: DsButtonSize.compact, onPressed: () => _zoomTree(f)),
          const SizedBox(width: 4),
        ],
        DsButton(d.t('tree.zoom_fit'),
            size: DsButtonSize.compact,
            onPressed: () => setState(() => _treeView.value = Matrix4.identity())),
      ]),
      const SizedBox(height: 4),
      // Zoom and drag only the tree (§ 13.32): it can keep growing.
      SizedBox(
        height: 470,
        child: ClipRect(
          child: LayoutBuilder(builder: (context, box) {
          _treeBox = box.biggest;
          return InteractiveViewer(
          transformationController: _treeView,
          minScale: 0.6,
          maxScale: 2.5,
          boundaryMargin: const EdgeInsets.all(200),
          child: SizedBox(
          width: box.maxWidth,
          height: 470,
          child: LayoutBuilder(builder: (context, c) {
          final pos = _treeLayout(c.maxWidth, 470);
          final root = Offset(c.maxWidth / 2, 470 - 22);
          final lines = <(Offset, Offset, int)>[];
          for (final n in TreeNode.values) {
            final at = pos[n]!;
            final froms = n.needs.isEmpty ? [null] : n.needs;
            for (final m in froms) {
              final from = m == null ? root : pos[m]!;
              final lit = save.hasNode(h.id, n);
              final open = save.nodeOpen(h.id, n);
              lines.add((from, at, lit ? 2 : open ? 1 : 0));
            }
          }
          return Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(child: CustomPaint(painter: _TreeLines(lines))),
            for (var b = 0; b < 3; b++)
              Positioned(
                left: pos[TreeNode.at(b, 4).first]!.dx - 60 + (b - 1) * 20,
                top: 0,
                width: 120,
                child: Text(
                    d.t('tree.branch.${const ['weapon', 'ability', 'essence'][b]}'),
                    textAlign: TextAlign.center,
                    style: _muted()),
              ),
            Positioned(
              left: root.dx - 18,
              top: root.dy - 18,
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xCC000000),
                  border: Border.all(color: ProtoColors.gold, width: 2),
                ),
                child: Center(child: _Pix(d.sprites.heroes[h.id], size: 26)),
              ),
            ),
            for (final n in TreeNode.values)
              Positioned(
                left: pos[n]!.dx - (n.minor ? 15 : 21),
                top: pos[n]!.dy - (n.minor ? 15 : 21),
                child: _nodeTile(h, n),
              ),
          ]);
        }),
          ),
          );
          }),
        ),
      ),
    ]);
  }

  final _treeView = TransformationController();
  Size _treeBox = Size.zero;

  /// Zooms the tree by [f] around the middle of its box.
  void _zoomTree(double f) {
    final k = (_treeView.value.getMaxScaleOnAxis() * f).clamp(0.6, 2.5);
    final now = _treeView.value.getMaxScaleOnAxis();
    final c = Offset(_treeBox.width / 2, _treeBox.height / 2);
    final m = _treeView.value.clone()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(k / now, k / now, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
    setState(() => _treeView.value = m);
  }

  /// The hero's mastery level and how far the next one is (§ 13.33).
  Widget _masteryTag(String hero) {
    final lv = save.masteryLevel(hero);
    final xp = save.masteryXp(hero);
    final from = SurvivorCatalog.masteryTotal(lv),
        to = SurvivorCatalog.masteryTotal(lv + 1);
    final maxed = lv >= SurvivorCatalog.maxMastery;
    return DsTooltip(
      card: DsTooltipCard(
        title: d.t('mastery.level', {'n': lv}),
        subtitle: maxed
            ? d.t('mastery.max')
            : d.t('mastery.bar', {'xp': xp - from, 'next': to - from, 'n': lv + 1}),
      ),
      child: SizedBox(
        width: 120,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d.t('mastery.level', {'n': lv}),
              style: _title(RetroType.label, ProtoColors.mint)),
          const SizedBox(height: 2),
          Container(
            height: 5,
            color: const Color(0xCC000000),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
                widthFactor: maxed ? 1 : ((xp - from) / (to - from)).clamp(0.0, 1.0),
                child: Container(color: ProtoColors.mint)),
          ),
        ]),
      ),
    );
  }

  /// Where each node of the tree sits in a [w] × [hgt] box: rows go up,
  /// each branch leaning outwards as it climbs (§ 13.31).
  static Map<TreeNode, Offset> _treeLayout(double w, double hgt) {
    const steps = 8;
    final bottom = hgt - 78, top = 40.0;
    Offset at(int branch, int step) => Offset(
        w / 2 + (branch - 1) * (w * 0.13 + step * w * 0.026),
        bottom - step * (bottom - top) / steps);
    return {
      for (final n in TreeNode.values)
        n: () {
          final step = n.minor ? n.tier * 2 + 1 : n.tier * 2;
          var o = at(n.branch, step);
          if (n.isChoice) {
            final first = TreeNode.at(n.branch, n.tier).first == n;
            o = o.translate(first ? -26 : 26, 0);
          }
          return o;
        }(),
    };
  }

  ui.Image? _nodeIcon(HeroDef h, TreeNode n) => switch (n) {
        TreeNode.edge || TreeNode.drill || TreeNode.signature =>
          d.sprites.misc[save.weaponOf(h.id).sprite],
        TreeNode.altA || TreeNode.altB => d.sprites.misc['icon_skill'],
        TreeNode.mastery => d.sprites.misc['icon_instant'],
        TreeNode.traitI || TreeNode.traitII => d.sprites.heroes[h.id],
        TreeNode.capstone => d.sprites.misc[h.capstone.sprite],
        _ => d.sprites.misc[_nodeSprites[n]],
      };

  static const _nodeSprites = {
    TreeNode.heavy: 'vida_gear_forja_martillo',
    TreeNode.swift: 'vida_gear_vivo_dagas',
    TreeNode.lone: 'vida_home_weapon_rack',
    TreeNode.freeEvo: 'vida_gem_chrono',
    TreeNode.quick: 'icon_delay',
    TreeNode.afterglow: 'vida_decor_glow_plant',
    TreeNode.bloodCharge: 'vida_rare_magma',
    TreeNode.twice: 'icon_dual',
    TreeNode.vanguard: 'vida_gear_vivo_espada_escudo',
    TreeNode.distance: 'vida_gear_vivo_arco',
    TreeNode.glass: 'vida_cosecha_flor_cristal',
    TreeNode.stone: 'vida_geode',
    TreeNode.sharpen: 'icon_attack',
    TreeNode.tempo: 'icon_delay',
    TreeNode.fury: 'vida_rare_magma',
    TreeNode.precision: 'icon_instant',
    TreeNode.focus: 'icon_skill',
    TreeNode.recover: 'vida_comida_caldo_invierno',
    TreeNode.gather: 'vida_camp_orb',
    TreeNode.zeal: 'vida_decor_glow_plant',
    TreeNode.vigor: 'vida_corazon',
    TreeNode.stride: 'vida_botas_viejas',
    TreeNode.hide: 'maza_escudo',
    TreeNode.mend: 'icon_heart',
  };

  String _nodeName(HeroDef h, TreeNode n) => switch (n) {
        TreeNode.altA => d.t('active.${h.alternates.$1.name}.name'),
        TreeNode.altB => d.t('active.${h.alternates.$2.name}.name'),
        TreeNode.capstone => d.t('capstone.${h.capstone.name}.name'),
        TreeNode.traitI || TreeNode.traitII =>
          d.t('trait_node.${h.trait.name}.${n.tier + 1}.name'),
        _ => d.t('tree.${n.name}.name'),
      };

  String _nodeDesc(HeroDef h, TreeNode n) => switch (n) {
        TreeNode.altA => d.t('active.${h.alternates.$1.name}.desc'),
        TreeNode.altB => d.t('active.${h.alternates.$2.name}.desc'),
        TreeNode.capstone => d.t('capstone.${h.capstone.name}.desc'),
        TreeNode.traitI || TreeNode.traitII =>
          d.t('trait_node.${h.trait.name}.${n.tier + 1}.desc'),
        _ => d.t('tree.${n.name}.desc',
            {'weapon': d.t('weapon.${save.weaponOf(h.id).name}.name')}),
      };

  Widget _nodeTile(HeroDef h, TreeNode n) {
    final owned = save.hasNode(h.id, n);
    final on = save.nodeOn(h.id, n);
    final open = save.nodeOpen(h.id, n) &&
        save.masteryLevel(h.id) >= n.needMastery;
    final rank = save.nodeRank(h.id, n);
    final size = n.minor ? 30.0 : 42.0;
    final border = _nodeShown == n
        ? ProtoColors.gold
        : on
            ? (n.minor && rank < n.maxRank ? ProtoColors.cream : ProtoColors.mint)
            : open
                ? const Color(0xFF8A7F9E)
                : const Color(0xFF3A3550);
    return DsTooltip(
      card: DsTooltipCard(
        title: _nodeName(h, n),
        subtitle: n.minor
            ? d.t('tree.rank', {'n': rank, 'max': n.maxRank})
            : owned
                ? d.t(on ? 'tree.owned' : 'tree.off')
                : null,
        children: [Text(_nodeDesc(h, n), style: _muted())],
      ),
      child: InkWell(
        onTap: () => setState(() => _nodeShown = n),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: n.minor ? BoxShape.circle : BoxShape.rectangle,
              color: const Color(0xDD0E0B16),
              border: Border.all(
                  color: border, width: _nodeShown == n || on ? 2 : 1),
            ),
            child: Center(
              child: _Pix(_nodeIcon(h, n),
                  size: size - 12,
                  opacity: on || (!owned && open) ? 1 : 0.35),
            ),
          ),
          // The rank on a dark tag, so the branches behind don't hide it.
          if (n.minor)
            Container(
              margin: const EdgeInsets.only(left: 3),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xF00E0B16),
                border: Border.all(color: border, width: 1),
              ),
              child: Text('$rank/${n.maxRank}',
                  style: RetroType.style(RetroType.label,
                      color: rank >= n.maxRank
                          ? ProtoColors.mint
                          : rank > 0
                              ? ProtoColors.cream
                              : const Color(0xFFB8B0CC))),
            ),
        ]),
      ),
    );
  }

  Widget _nodeDetail() {
    final h = SurvivorCatalog.hero(_treeHero);
    final n = _nodeShown;
    final owned = save.hasNode(h.id, n);
    final ability = switch (n) {
      TreeNode.altA => h.alternates.$1,
      TreeNode.altB => h.alternates.$2,
      _ => null,
    };
    final equipped = ability != null && save.activeOf(h.id) == ability;
    return _Panel(
      padding: 12,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _Pix(_nodeIcon(h, n), size: 36),
          const SizedBox(width: 8),
          Expanded(
              child: Text(_nodeName(h, n),
                  style: _title(RetroType.label, ProtoColors.gold))),
        ]),
        const SizedBox(height: 8),
        Text(_nodeDesc(h, n), style: _body()),
        if (n.minor) ...[
          const SizedBox(height: 6),
          Text(d.t('tree.rank', {'n': save.nodeRank(h.id, n), 'max': n.maxRank}),
              style: _title(RetroType.label, ProtoColors.mint)),
          Text(d.t('tree.minor_note'), style: _muted()),
        ],
        if (ability != null) ...[
          const SizedBox(height: 6),
          Text(d.t('tree.ability_note'), style: _muted()),
        ],
        if (n.isChoice) ...[
          const SizedBox(height: 6),
          Text(d.t('tree.choice_note', {'name': _nodeName(h, n.rival!)}),
              style: _body(ProtoColors.holy)),
        ],
        if (!save.nodeOpen(h.id, n)) ...[
          const SizedBox(height: 6),
          Text(
              d.t('tree.needs', {
                'name': [for (final m in n.needs) _nodeName(h, m)]
                    .join(d.t('tree.or')),
              }),
              style: _body(ProtoColors.purple)),
        ],
        if (!save.owns(h.id)) ...[
          const SizedBox(height: 6),
          Text(d.t('tree.locked_hero'), style: _body(ProtoColors.purple)),
        ],
        if (save.masteryLevel(h.id) < n.needMastery) ...[
          const SizedBox(height: 6),
          Text(d.t('mastery.needs', {'n': n.needMastery}),
              style: _body(ProtoColors.purple)),
        ],
        const SizedBox(height: 12),
        if (!owned || (n.minor && save.nodeRank(h.id, n) < n.maxRank)) ...[
          _cost(n.costAt(save.nodeRank(h.id, n))),
          const SizedBox(height: 6),
          DsButton(owned ? d.t('tree.upgrade') : d.t('title.buy_short'),
              kind: DsButtonKind.primary,
              onPressed: save.canBuyNode(h.id, n)
                  ? () {
                      save.buyNode(h.id, n);
                      widget.onChanged();
                      setState(() {});
                    }
                  : null),
        ] else if (n.isChoice && !save.nodeOn(h.id, n))
          DsButton(d.t('tree.switch_on'),
              kind: DsButtonKind.primary,
              onPressed: () {
                save.pickNode(h.id, n);
                widget.onChanged();
                setState(() {});
              })
        else if (ability != null)
          DsButton(equipped ? d.t('tree.equipped') : d.t('tree.equip'),
              kind: DsButtonKind.primary,
              onPressed: equipped
                  ? null
                  : () {
                      save.actives[h.id] = ability.name;
                      widget.onChanged();
                      setState(() {});
                    })
        else
          Text(d.t('tree.owned'), style: _body(ProtoColors.mint)),
      ]),
    );
  }

  Widget _perkTile(MetaPerk p) {
    final lv = save.perk(p);
    return InkWell(
      onTap: () => setState(() => _perkShown = p),
      child: _Panel(
        padding: 6,
        highlight: _perkShown == p ? ProtoColors.gold : null,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          _Pix(d.sprites.misc[p.sprite], size: 28),
          const SizedBox(height: 4),
          Text(d.t('perk.${p.name}.name'),
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: _body()),
          Text(d.t('title.level_of', {'n': lv, 'max': p.maxLevel}),
              style: _body(lv >= p.maxLevel ? ProtoColors.gold : ProtoColors.mint)),
        ]),
      ),
    );
  }

  Widget _perkDetail() {
    final p = _perkShown;
    final lv = save.perk(p);
    final maxed = lv >= p.maxLevel;
    return _Panel(
      padding: 12,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          _Pix(d.sprites.misc[p.sprite], size: 36),
          const SizedBox(width: 8),
          Expanded(
              child: Text(d.t('perk.${p.name}.name'),
                  style: _title(RetroType.label, ProtoColors.gold))),
        ]),
        const SizedBox(height: 8),
        Text(d.t('title.level_of', {'n': lv, 'max': p.maxLevel}),
            style: _body(ProtoColors.mint)),
        const SizedBox(height: 6),
        Text(d.t('perk.${p.name}.desc'), style: _body()),
        const SizedBox(height: 12),
        if (!maxed) ...[_cost(p.cost(lv)), const SizedBox(height: 6)],
        DsButton(maxed ? d.t('title.maxed') : d.t('title.buy_short'),
            kind: DsButtonKind.primary,
            onPressed: save.canBuy(p)
                ? () {
                    save.buy(p);
                    widget.onChanged();
                  }
                : null),
      ]),
    );
  }

  /// What essence is, on hover of any essence amount.
  Widget _essenceTip(Widget child) => DsTooltip(
        card: DsTooltipCard(
            title: d.t('title.essence_name'),
            children: [Text(d.t('title.essence_tip'), style: _muted())]),
        child: child,
      );

  /// A price: the essence icon and the amount (red if it's not enough).
  Widget _cost(int n, {bool label = true}) =>
      _essenceTip(Row(mainAxisSize: MainAxisSize.min, children: [
        if (label) ...[Text(d.t('title.cost'), style: _muted()), const SizedBox(width: 4)],
        _Pix(d.sprites.misc['icon_diamond'], size: 16, tint: ProtoColors.gold),
        const SizedBox(width: 2),
        Text('$n',
            style: _body(save.essence >= n ? ProtoColors.gold : ProtoColors.red)),
      ]));
}

/// The tree's branches (§ 13.31): lit where bought, faint where open.
class _TreeLines extends CustomPainter {
  _TreeLines(this.lines);
  final List<(Offset, Offset, int)> lines;

  @override
  void paint(Canvas canvas, Size size) {
    for (final (a, b, k) in lines) {
      final p = Paint()
        ..strokeWidth = k == 2 ? 3 : 2
        ..style = PaintingStyle.stroke
        ..color = switch (k) {
          2 => ProtoColors.mint,
          1 => const Color(0xFF8A7F9E),
          _ => const Color(0xFF2E2A40),
        };
      // A gentle curve, like a branch.
      final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(a.dx, mid.dy, b.dx, b.dy);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_TreeLines old) => true;
}

/// A HUD piece that builds again only when its [k] changes (§ 13.38):
/// with the same key it hands back the very widget it built, so the
/// whole piece is skipped.
class _Keep extends StatefulWidget {
  const _Keep(this.k, this.build);
  final String k;
  final Widget Function() build;

  @override
  State<_Keep> createState() => _KeepState();
}

class _KeepState extends State<_Keep> {
  String? _k;
  Widget? _w;

  @override
  Widget build(BuildContext context) {
    if (_w == null || _k != widget.k) {
      _k = widget.k;
      _w = widget.build();
    }
    return _w!;
  }
}
