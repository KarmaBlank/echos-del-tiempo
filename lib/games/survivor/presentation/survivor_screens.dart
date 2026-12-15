import 'dart:async';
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

/// UI scale for a window: 1 up to about 1480×830, then it grows (1.3 at
/// 1920×1080).
double survivorUiScale(Size window) =>
    math.min(window.width / 1480, window.height / 830).clamp(1.0, 2.5);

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
      meta: Map.of(save.perks),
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

  Future<SurvivorSession> _solo() async => SurvivorHost(_local)
    ..chooseMap(_map)
    ..chooseTier(_tier)
    ..start();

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
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: _heroes()),
                    const SizedBox(width: 16),
                    SizedBox(width: 300, child: _play(p2p)),
                    const SizedBox(width: 16),
                    Expanded(flex: 6, child: _altar()),
                  ],
                ),
                const SizedBox(height: 16),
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

  Widget _heroes() => _Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(d.t('title.heroes'), style: _title(RetroType.label)),
            const SizedBox(height: 10),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 0.52,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final h in SurvivorCatalog.heroes) _heroCard(h),
              ],
            ),
          ],
        ),
      );

  Widget _heroCard(HeroDef h) {
    final sel = save.heroId == h.id;
    final owned = save.owns(h.id);
    return DsTooltip(
      card: DsTooltipCard(
        title: d.t('hero.${h.id}'),
        subtitle: d.t('trait.${h.trait.name}.desc'),
        children: [
          Text(d.t('active.${h.active.name}.desc'), style: _muted()),
        ],
      ),
      child: InkWell(
        onTap: owned
            ? () => setState(() {
                  save.heroId = h.id;
                  _persist();
                })
            : null,
        child: _Panel(
          padding: 6,
          highlight: sel ? ProtoColors.gold : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                _Pix(d.sprites.heroes[h.id], size: 40, opacity: owned ? 1 : 0.35),
                _Pix(d.sprites.misc[h.weapon.sprite], size: 20),
              ]),
              const SizedBox(height: 2),
              Text(d.t('hero.${h.id}'),
                  textAlign: TextAlign.center,
                  style: _body(sel ? ProtoColors.gold : RetroPalette.ink)),
              Text(d.t('trait.${h.trait.name}.name'),
                  textAlign: TextAlign.center,
                  style: _read(RetroType.small, color: ProtoColors.mint)),
              Text(d.t('active.${h.active.name}.name'),
                  textAlign: TextAlign.center,
                  style: _read(RetroType.small, color: ProtoColors.holy)),
              Text(
                  d.t('title.hero_stats', {
                    'hp': h.maxHp.round(),
                    'weapon': d.t('weapon.${h.weapon.name}.name'),
                  }),
                  textAlign: TextAlign.center,
                  style: _muted()),
              if (!owned && save.heroGated(h.id)) ...[
                const Spacer(),
                _gate(Achievements.forHero(h.id)!),
              ] else if (!owned) ...[
                const Spacer(),
                _cost(h.cost),
                const SizedBox(height: 3),
                Row(children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: DsButton(d.t('title.unlock_short'),
                          size: DsButtonSize.compact,
                          onPressed: save.canUnlock(h.id)
                              ? () => setState(() {
                                    save.unlock(h.id);
                                    _persist();
                                  })
                              : null),
                    ),
                  ),
                ]),
              ],
            ],
          ),
        ),
      ),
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
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(d.t('ach.needs'), style: _body(ProtoColors.purple)),
            ),
          ),
        ]),
      );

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
            if (d.audio case final au?) ...[
              const SizedBox(height: 8),
              DsButton(d.t('options.title'),
                  onPressed: () => SurvivorOptionsDialog.open(context, au, d.t)),
            ],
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

  Widget _altar() => _Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(d.t('title.shop'), style: _title(RetroType.label))),
              _essenceTip(Row(mainAxisSize: MainAxisSize.min, children: [
                Text(d.t('title.you_have'), style: _muted()),
                const SizedBox(width: 6),
                _Pix(d.sprites.misc['icon_diamond'], size: 28, tint: ProtoColors.gold),
                const SizedBox(width: 4),
                Text('${save.essence}', style: _title(RetroType.label, ProtoColors.gold)),
              ])),
            ]),
            const SizedBox(height: 10),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 1.05,
              physics: const NeverScrollableScrollPhysics(),
              children: [for (final p in MetaPerk.values) _perkCard(p)],
            ),
            const SizedBox(height: 10),
            Text(
                d.t('title.records', {
                  'time': formatClock(save.bestSeconds),
                  'kills': save.bestKills,
                  'wins': save.wins,
                }),
                style: _muted()),
          ],
        ),
      );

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
        _Pix(d.sprites.misc['icon_diamond'], size: 18, tint: ProtoColors.gold),
        const SizedBox(width: 2),
        Text('$n',
            style: _body(save.essence >= n ? ProtoColors.gold : ProtoColors.red)),
      ]));

  Widget _perkCard(MetaPerk p) {
    final lv = save.perk(p);
    final maxed = lv >= p.maxLevel;
    return _Panel(
      padding: 8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            _Pix(d.sprites.misc[p.sprite], size: 20),
            const SizedBox(width: 6),
            Expanded(
                child: Text(d.t('perk.${p.name}.name'),
                    style: _body(), overflow: TextOverflow.ellipsis)),
            Text(d.t('title.level_of', {'n': lv, 'max': p.maxLevel}),
                style: _body(ProtoColors.gold)),
          ]),
          const SizedBox(height: 4),
          Expanded(child: Text(d.t('perk.${p.name}.desc'), style: _muted())),
          // Button and price on one line: the text gets the room.
          Row(children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: DsButton(
                  maxed ? d.t('title.maxed') : d.t('title.buy_short'),
                  size: DsButtonSize.compact,
                  onPressed: save.canBuy(p)
                      ? () => setState(() {
                            save.buy(p);
                            d.store.save(save);
                          })
                      : null,
                ),
              ),
            ),
            if (!maxed) ...[
              const SizedBox(width: 4),
              _cost(p.cost(lv), label: false),
            ],
          ]),
        ],
      ),
    );
  }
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
  bool _recorded = false;
  int _earned = 0;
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
    setState(() {});
  }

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
    d.store.save(save);
    _goal = _nextGoal(save);
    // New unlocks count from the next run, in this same room.
    _save = save;
    s.refreshMe(Map.of(save.perks), save.lockedWeapons);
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
    final i = switch (e.logicalKey) {
      LogicalKeyboardKey.digit1 || LogicalKeyboardKey.numpad1 => 0,
      LogicalKeyboardKey.digit2 || LogicalKeyboardKey.numpad2 => 1,
      LogicalKeyboardKey.digit3 || LogicalKeyboardKey.numpad3 => 2,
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

  Widget _lobby() {
    final code = s.roomCode;
    return Center(
      child: SizedBox(
        width: 760,
        child: _Panel(
          padding: 20,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(code == null ? d.t('lobby.solo') : d.t('lobby.room', {'code': code}),
                  style: _title(RetroType.heading, ProtoColors.gold)),
              const SizedBox(height: 6),
              Text(d.t('lobby.map', {
                'map': d.t('map.${SurvivorCatalog.maps[s.mapIndex].id}.name')
              }), style: _body(ProtoColors.mint)),
              if (s.isHost) ...[
                const SizedBox(height: 6),
                SizedBox(
                  width: 420,
                  child: GridView.count(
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
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: 420,
                  child: TierRow(
                      t: d.t,
                      current: s.tier,
                      maxOpen: _save.maxTierOpen(s.mapIndex),
                      onPick: (i) => setState(() => s.chooseTier(i))),
                ),
              ] else
                Text(tierName(d.t, s.tier),
                    style: _body(s.tier > 0 ? ProtoColors.red : ProtoColors.cream)),
              if (code != null) ...[
                const SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(d.t('lobby.share'), style: _muted()),
                  const SizedBox(width: 8),
                  DsButton(_copied ? d.t('lobby.copied') : d.t('lobby.copy'),
                      size: DsButtonSize.compact, onPressed: () {
                    unawaited(Clipboard.setData(ClipboardData(text: code)));
                    setState(() => _copied = true);
                  }),
                ]),
              ],
              const SizedBox(height: 16),
              Row(children: [
                for (var i = 0; i < SurvivorCatalog.maxPlayers; i++)
                  Expanded(child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: _seat(i < s.seats.length ? s.seats[i] : null),
                  )),
              ]),
              const SizedBox(height: 16),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (final h in SurvivorCatalog.heroes)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: InkWell(
                      onTap: _owned.contains(h.id) ? () => s.chooseHero(h.id) : null,
                      child: _Panel(
                        padding: 6,
                        highlight: _mySeat?.heroId == h.id ? ProtoColors.gold : null,
                        child: _Pix(d.sprites.heroes[h.id],
                            size: 40, opacity: _owned.contains(h.id) ? 1 : 0.3),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 16),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                DsButton(d.t('lobby.leave'), onPressed: () => Navigator.pop(context)),
                const SizedBox(width: 12),
                if (s.isHost)
                  DsButton(d.t('lobby.start'),
                      kind: DsButtonKind.primary, onPressed: s.start)
                else
                  Text(d.t('lobby.waiting'), style: _muted()),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  late SurvivorSave _save = d.store.load();
  Set<String> get _owned => _save.heroes;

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
        padding: 8,
        highlight: seat?.id == s.localId ? ProtoColors.gold : null,
        child: SizedBox(
          height: 96,
          child: seat == null
              ? Center(child: Text(d.t('lobby.empty'), style: _muted()))
              : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  _Pix(d.sprites.heroes[seat.heroId], size: 48),
                  Text(seat.name.isEmpty ? seat.id : seat.name,
                      style: _body(), overflow: TextOverflow.ellipsis),
                  Text(d.t('hero.${seat.heroId}'), style: _muted()),
                ]),
        ),
      );

  // ------------------------------------------------------------------ run

  Widget _run(SurvivorView v) {
    final me = v.hero(s.localId);
    final boss = v.foes.where((f) => f.def.boss).firstOrNull;
    return Stack(children: [
      Positioned.fill(
        child: Listener(
          // Mouse button 3 (wheel): point at a spot for the party.
          onPointerDown: (e) {
            if (e.buttons & kMiddleMouseButton == 0 || me == null) return;
            final box = context.size;
            if (box == null) return;
            final z = SurvivorPainter.baseZoom / survivorUiScale(MediaQuery.sizeOf(context));
            s.ping(me.x + (e.localPosition.dx - box.width / 2) / z,
                me.y + (e.localPosition.dy - box.height / 2) / z);
          },
          child: CustomPaint(
          painter: SurvivorPainter(
              view: v,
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
      // XP bar along the top edge.
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: _bar(v.xp / v.xpToNext, ProtoColors.mint, height: 8),
      ),
      Positioned(
        top: 14,
        left: 0,
        right: 0,
        child: Column(children: [
          Text(formatClock(v.time), style: _title(RetroType.heading)),
          Text(d.t('hud.level', {'n': v.level}), style: _body(ProtoColors.mint)),
          if (v.finalSpawned)
            Text(d.t('hud.final'), style: _body(ProtoColors.red))
          else
            Text(d.t('hud.final_in', {'time': formatClock(SurvivorCatalog.runSeconds - v.time)}),
                style: _muted()),
        ]),
      ),
      Positioned(top: 16, left: 12, child: _party(v)),
      if (me != null)
        Positioned(
          top: 16,
          right: 12,
          child: _Panel(
            padding: 8,
            child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(d.t('hud.kills', {'n': me.kills}), style: _body(ProtoColors.cream)),
              const SizedBox(height: 6),
              Row(children: [
                for (final w in me.weapons.entries) _slot(
                    d.sprites.misc[WeaponKind.byName(w.key)?.sprite ?? ''], w.value,
                    element: WeaponKind.byName(w.key)?.element,
                    tip: w.value >= SurvivorCatalog.evoLevel
                        ? d.t('weapon.${w.key}.evo')
                        : d.t('weapon.${w.key}.name'),
                    tipBody: d.t('weapon.${w.key}.desc'),
                    max: SurvivorCatalog.maxWeaponLevel),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                for (final p in me.passives.entries) _slot(
                    d.sprites.misc[PassiveKind.byName(p.key)?.sprite ?? ''], p.value,
                    size: 18,
                    tip: d.t('passive.${p.key}.name'),
                    tipBody: d.t('passive.${p.key}.desc'),
                    max: SurvivorCatalog.maxLevel),
              ]),
            ]),
          ),
        ),
      if (boss != null)
        Positioned(
          top: 84,
          left: 0,
          right: 0,
          child: Center(
            child: SizedBox(
              width: 420,
              child: Column(children: [
                Text(d.t('boss.${boss.def.id}'), style: _title(RetroType.label, ProtoColors.red)),
                const SizedBox(height: 4),
                _bar(boss.hp, ProtoColors.red, height: 10),
              ]),
            ),
          ),
        ),
      ..._banners(),
      if (v.event >= 0 && v.status == RunStatus.running)
        Positioned(top: 120, right: 12, child: _eventHud(v)),
      if (_fx.eventBanner > 0 && _fx.eventShown >= 0)
        _banner(
            _fx.eventResult == null
                ? d.t('event.${_fx.eventShown}.name')
                : d.t(_fx.eventResult! ? 'event.won' : 'event.lost'),
            _fx.eventResult == false ? ProtoColors.red : ProtoColors.holy,
            d.sprites.misc['icon_star'],
            top: 170),
      if (me != null && me.blessing > 0)
        Positioned(
          bottom: 84,
          left: 0,
          right: 0,
          child: Center(
            child: Text(d.t('event.blessed', {'n': me.blessing}),
                style: _body(ProtoColors.holy)),
          ),
        ),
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
      if (me != null && v.status == RunStatus.running)
        Positioned(
            bottom: 14, left: 0, right: 0, child: Center(child: _activeHud(me))),
      if (v.time < 8 && v.status == RunStatus.running)
        _banner(d.t('hud.echo'), ProtoColors.mint, d.sprites.misc['eco'], top: 140),
      if (me != null && me.downed && v.status == RunStatus.running)
        Positioned(
          bottom: 40,
          left: 0,
          right: 0,
          child: Center(child: Text(d.t('hud.downed'), style: _body(ProtoColors.gold))),
        ),
      if (v.pickWait > 0 && v.pausedBy == null && v.status == RunStatus.running)
        _picking(v, me),
      if (v.pausedBy != null && v.status == RunStatus.running) _pauseMenu(v),
      if (v.status != RunStatus.running) _end(v, me),
    ]);
  }

  Widget _bar(double k, Color c, {double height = 6}) => Container(
        height: height,
        color: const Color(0xCC000000),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
            widthFactor: k.clamp(0.0, 1.0), child: Container(color: c)),
      );

  Widget _slot(ui.Image? img, int lv,
      {double size = 24,
      Element? element,
      String? tip,
      String? tipBody,
      int max = 5}) {
    final evo = lv >= SurvivorCatalog.evoLevel;
    final slot = _slotBox(img, lv, size: size, element: element, evo: evo);
    if (tip == null) return slot;
    return DsTooltip(
      card: DsTooltipCard(
        title: tip,
        subtitle: evo
            ? d.t('option.evo')
            : d.t('hud.level_of', {'n': lv, 'max': max}),
        children: [if (tipBody != null) Text(tipBody, style: _muted())],
      ),
      child: slot,
    );
  }

  Widget _slotBox(ui.Image? img, int lv,
      {required double size, Element? element, required bool evo}) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Container(
        decoration: BoxDecoration(
          border: Border(
              bottom: BorderSide(
                  color: element == null || element == Element.none
                      ? Colors.transparent
                      : elementColor(element),
                  width: 2)),
          color: evo ? ProtoColors.purple.withValues(alpha: 0.4) : null,
        ),
        child: Stack(clipBehavior: Clip.none, children: [
          _Pix(img, size: size),
          Positioned(
            right: -2,
            bottom: -4,
            child: Text(evo ? d.t('hud.evo') : '$lv',
                style: RetroType.style(RetroType.label,
                    color: evo ? ProtoColors.holy : ProtoColors.gold)),
          ),
        ]),
      ),
    );
  }

  static Color _comboColor(int c) =>
      const [kFrost, kShock, kFrost, kEcho][c.clamp(0, 3)];

  List<Widget> _banners() {
    final b = _fx.banners;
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
    final a = me.def.active;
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
              _Pix(d.sprites.misc[me.def.weapon.sprite],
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
                _Pix(d.sprites.misc['pocion'], size: 22),
                Text('${me.revives}', style: _body(ProtoColors.gold)),
              ]),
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
    final waiting = [
      for (final h in v.heroes)
        if (h.picks > 0 && h.offer.isNotEmpty) _names[h.id] ?? h.id
    ];
    final mine = me != null && me.picks > 0 && me.offer.isNotEmpty;
    return Positioned.fill(
      child: Container(
        color: const Color(0x88000000),
        alignment: Alignment.center,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (mine) _offer(me) else
            Text(d.t('hud.you_picked'), style: _title(RetroType.label, ProtoColors.mint)),
          const SizedBox(height: 14),
          Text(
              d.t('hud.waiting_picks',
                  {'names': waiting.join(', '), 'n': v.pickWait}),
              style: _muted()),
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
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < me.offer.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: _optionCard(me, i),
              ),
          ]),
          if (me.rerolls > 0) ...[
            const SizedBox(height: 6),
            DsButton(d.t('hud.reroll', {'n': me.rerolls}),
                size: DsButtonSize.compact, onPressed: s.reroll),
          ],
        ],
      );

  Widget _optionCard(ViewHero me, int i) {
    final o = me.offer[i];
    final String name, desc, tag;
    var evo = false;
    if (o == 'heal') {
      name = d.t('option.heal.name');
      desc = d.t('option.heal.desc');
      tag = '';
    } else if (o.startsWith('e:')) {
      final id = o.substring(2);
      final w = WeaponKind.byName(id);
      evo = true;
      name = d.t('weapon.$id.evo');
      desc = d.t('option.evo_desc', {
        'element': d.t('element.${w?.evoElement.name ?? 'none'}'),
      });
      tag = d.t('option.evo');
    } else {
      final kind = o.startsWith('w:') ? 'weapon' : 'passive';
      final id = o.substring(2);
      name = d.t('$kind.$id.name');
      desc = d.t('$kind.$id.desc');
      final have = (kind == 'weapon' ? me.weapons : me.passives)[id];
      tag = have == null
          ? d.t('option.new')
          : d.t('option.level', {'n': have + 1});
    }
    return InkWell(
      onTap: () => s.pick(i),
      child: SizedBox(
        width: 210,
        height: 120,
        child: _Panel(
          padding: 8,
          highlight: evo ? ProtoColors.holy : ProtoColors.gold,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('${i + 1}', style: _title(RetroType.label, ProtoColors.gold)),
              const SizedBox(width: 6),
              _Pix(d.sprites.optionIcon(o), size: 28),
              const SizedBox(width: 6),
              Expanded(child: Text(name, style: _body(), overflow: TextOverflow.ellipsis)),
            ]),
            const SizedBox(height: 2),
            Text(tag, style: _body(evo ? ProtoColors.holy : ProtoColors.mint)),
            const SizedBox(height: 2),
            Expanded(child: Text(desc, style: _muted())),
          ]),
        ),
      ),
    );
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

/// What an achievement gives, as one line.
String rewardText(String Function(String, [Map<String, Object?>]) t, Achievement a) =>
    switch (a.reward) {
      RewardKind.weapon => t('ach.reward_weapon', {'name': t('weapon.${a.value}.name')}),
      RewardKind.hero => t('ach.reward_hero', {'name': t('hero.${a.value}')}),
      RewardKind.essence => t('ach.reward_essence', {'n': a.value}),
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
class _AchievementsDialog extends StatelessWidget {
  const _AchievementsDialog({required this.d, required this.save});
  final SurvivorDeps d;
  final SurvivorSave save;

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
                const SizedBox(height: 10),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  childAspectRatio: 1.5,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [for (final a in Achievements.all) _card(a)],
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
