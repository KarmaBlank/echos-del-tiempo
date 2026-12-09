import '../../../../core/i18n/catalog_text.dart';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/design/ds_layout_host.dart';
import '../../../../app/theme/panel_frame.dart';
import '../../../../core/layout/layout_doc.dart';
import '../../../../core/layout/layout_spec.dart';
import '../../../../game_engine/data/classes_catalog.dart';
import '../../../../game_engine/data/passive_tree_catalog.dart';
import '../../../../game_engine/models/attributes.dart';
import '../../../../game_engine/models/item.dart';
import '../../../../game_engine/models/loot.dart';
import '../../../../game_engine/models/player_profile.dart';
import '../../../../game_engine/rules/inventory_rules.dart';
import '../../../../game_engine/rules/passive_tree_rules.dart';
import '../../../../game_engine/rules/progression_rules.dart';
import '../../../../game_engine/rules/stats_calculator.dart';
import '../../../../game_engine/models/profile_store.dart';
import '../../../../game_engine/rules/battle_engine.dart';
import '../../../../game_engine/rules/session_engine.dart';
import '../../../../game_engine/data/weapons_catalog.dart';
import '../../../../game_engine/models/battle_state.dart';
import '../../../../game_engine/models/player_state.dart';
import '../../../characters/domain/stash.dart';
import '../../../combat/presentation/battle_bar_layout.dart';
import '../../../combat/presentation/battle_screen.dart';
import '../../../inventory/presentation/condense_panel.dart';
import '../../../world/presentation/panels/character_layout.dart';
import '../../../world/presentation/panels/character_panel.dart';
import '../../../inventory/presentation/craft_bench.dart';
import '../../../inventory/presentation/craft_layout.dart';
import '../../../inventory/presentation/inventory_layout.dart';
import '../../../inventory/presentation/inventory_tab.dart';
import '../../../inventory/presentation/shop_sections.dart';
import '../../../world/presentation/session_controller.dart';
import '../../../world/presentation/session_view.dart';
import '../../../world/presentation/hud/world_hud_layout.dart';
import '../../../../app/design/design.dart' show PartyRow, QuickSlot, DsButton, DsButtonKind, DsButtonSize, DsCard, DsChip, DsColors, DsDetailPane, DsText, DsSpace, DsPickerTemplate, DsPickerGrid, DsAddCard, DsPickerFact, PickerLayout, DsBranchTreeTemplate, BranchTreeLayout, DsLaneTree, DsLaneHeader, DsLaneRow, DsLaneNode, DsLaneNodeState, DsIcon, DsTabBar, DsTab, DsSectionHeader;
import '../../../../app/theme/proto_colors.dart' show ProtoColors;
import '../../../../app/theme/retro_bar.dart' show RetroBar;
import '../../../characters/presentation/stash_board.dart';
import '../../../characters/presentation/stash_layout.dart';

/// Una pantalla en la galería de Editor → LAYOUT (editor_layout.md § 3):
/// su spec y cómo dibujarla con **datos de ejemplo**, sin red ni
/// Firestore. `build == null`: "sin vista previa" (deuda de migración).
class LayoutPreview {
  const LayoutPreview(this.screen, this.title, {this.spec, this.build});
  final String screen;
  final String title;
  final LayoutScreenSpec? spec;
  final Widget Function(LayoutDoc doc, DsLayoutHooks? hooks)? build;

  bool get migrated => spec != null && build != null;
}

/// Todas las pantallas (§ 2.1). Las migradas tienen spec y vista previa;
/// el resto aparece para ver qué falta.
List<LayoutPreview> layoutPreviews() => [
      LayoutPreview(StashLayout.screen, 'ALIJO',
          spec: StashLayout.spec, build: _stash),
      LayoutPreview(InventoryTabLayout.screen, 'INVENTARIO',
          spec: InventoryTabLayout.spec, build: _inventory),
      LayoutPreview(FuseLayout.screen, 'FUSIÓN',
          spec: FuseLayout.spec, build: _fuse),
      LayoutPreview(ForgeLayout.screen, 'FORJA',
          spec: ForgeLayout.spec, build: _forge),
      LayoutPreview(CondenseLayout.screen, 'CONDENSAR',
          spec: CondenseLayout.spec, build: _condense),
      LayoutPreview(CharacterLayout.screen, 'PERSONAJE',
          spec: CharacterLayout.spec, build: _character),
      const LayoutPreview('shop', 'TIENDA'),
      const LayoutPreview('achievements', 'HAZAÑAS'),
      const LayoutPreview('settings', 'AJUSTES'),
      const LayoutPreview('build', 'BUILD'),
      const LayoutPreview('title', 'TÍTULO'),
      LayoutPreview(PickerLayout.screen, 'ELEGIR (MUNDO / PERSONAJE)',
          spec: PickerLayout.spec, build: _picker),
      LayoutPreview(BranchTreeLayout.screen, 'OFICIOS (ÁRBOL)',
          spec: BranchTreeLayout.spec, build: _trades),
      const LayoutPreview('lobby', 'SALA'),
      LayoutPreview(WorldHudLayout.screen, 'HUD DEL MAPA',
          spec: WorldHudLayout.spec, build: _worldHud),
      LayoutPreview(BattleBarLayout.screen, 'BATALLA',
          spec: BattleBarLayout.spec, build: _battle),
    ];

// ------------------------------------------------------------ ELEGIR

/// The PICKER template with sample cards (no account, no worlds).
Widget _picker(LayoutDoc doc, DsLayoutHooks? hooks) =>
    Builder(builder: (context) {
      final size = MediaQuery.sizeOf(context);
      return SizedBox(
        width: size.width,
        height: math.max(360, size.height - 48),
        child: DsPickerTemplate(
          layout: doc,
          layoutHooks: hooks,
          crumbs: const ['SOLITARIO', 'MUNDO Ejemplo', 'PERSONAJE'],
          counter: '3 de 8 lugares',
          grid: DsPickerGrid(columns: 4, children: [
            for (final n in ['Ana', 'Bo', 'Cid'])
              DsCard(
                  selected: n == 'Ana',
                  child: Text(n, style: DsText.subtitle())),
            for (var i = 0; i < 5; i++)
              DsAddCard('NUEVO PERSONAJE', onTap: () {}, height: 64),
          ]),
          detail: DsDetailPane(
            body: const Column(mainAxisSize: MainAxisSize.min, children: [
              DsPickerFact('Llegó hasta', 'Zona 3'),
              DsPickerFact('Última vez', '07/12/26'),
            ]),
            actions: DsButton(
                CatalogText.of('ui.lobby.characters.delete', 'BORRAR'),
                onPressed: () {}),
          ),
          back: DsButton(CatalogText.of('ui.title.back', 'VOLVER'),
              onPressed: () {}),
          primary: DsButton(
              CatalogText.of('ui.title.play_with', 'JUGAR CON {name}')
                  .replaceAll('{name}', 'ANA'),
              kind: DsButtonKind.primary, onPressed: () {}),
        ),
      );
    });

// ------------------------------------------------------------ OFICIOS

/// The OFICIOS branch tree with sample lanes (no profile).
Widget _trades(LayoutDoc doc, DsLayoutHooks? hooks) =>
    Builder(builder: (context) {
      final size = MediaQuery.sizeOf(context);
      DsLaneNode node(int b, int t) => DsLaneNode(
          id: 'n$b-$t',
          icon: t == 10 ? DsIcon.star : DsIcon.item,
          big: t == 10,
          state: t <= b
              ? DsLaneNodeState.taken
              : t == b + 1
                  ? DsLaneNodeState.available
                  : DsLaneNodeState.locked);
      return SizedBox(
        width: size.width,
        height: math.max(360, size.height - 48),
        child: DsBranchTreeTemplate(
          layout: doc,
          layoutHooks: hooks,
          tabs: DsTabBar(
              tabs: const [DsTab('PESCA'), DsTab('GRANJERO'), DsTab('HERRERÍA')],
              index: 0,
              onChanged: (_) {}),
          summary: Text('PESCA · Nivel 14', style: DsText.subtitle()),
          reset: DsButton('REINICIAR (GRATIS)', onPressed: () {}),
          lanes: DsLaneTree(
            selected: 'n0-1',
            onSelect: (_) {},
            headers: [
              for (final b in ['A', 'B', 'C', 'D', 'E']) DsLaneHeader(b)
            ],
            rows: [
              for (var t = 10; t >= 1; t--)
                DsLaneRow('Nv ${3 * (t - 1) + 1}',
                    reached: t <= 5,
                    mark: t == 6,
                    cells: [
                      for (var b = 0; b < 5; b++) [node(b, t)]
                    ]),
            ],
          ),
          detail: const DsSectionHeader('NODO'),
          take: DsButton('TOMAR', kind: DsButtonKind.primary, onPressed: () {}),
        ),
      );
    });

// ------------------------------------------------------------ HUD DEL MAPA

/// The world frame with sample pieces (the real molecules, no session):
/// 8 party rows, a minimap box, objectives, chat, the quick bar and the
/// own bars, with the layout and knobs being edited.
Widget _worldHud(LayoutDoc doc, DsLayoutHooks? hooks) =>
    Builder(builder: (context) {
      final size = MediaQuery.sizeOf(context);
      double knob(String k) => WorldHudLayout.param(doc, k);
      Widget line(String t) => Text(t,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: DsText.detail());
      return SizedBox(
        width: size.width,
        height: math.max(360, size.height - 48),
        child: WorldHudFrame(
          doc: doc,
          hooks: hooks,
          map: const ColoredBox(color: DsColors.surfaceSunken),
          slots: {
            WorldHudLayout.menu: (_) => DsButton('MENÚ [ESC]',
                size: DsButtonSize.compact, onPressed: () {}),
            WorldHudLayout.statusChips: (_) =>
                const DsChip('₵ 1250', color: DsColors.reward),
            WorldHudLayout.clock: (_) => line('Día 3 · 08:40'),
            WorldHudLayout.party: (_) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < knob(WorldHudLayout.partyRows); i++)
                      PartyRow(
                          name: 'Jugador ${i + 1}',
                          level: 'Nv ${10 + i}',
                          hp: 1 - i / 10,
                          local: i == 0),
                  ],
                ),
            WorldHudLayout.minimap: (_) => SizedBox(
                height: knob(WorldHudLayout.minimapSize),
                child: const ColoredBox(color: DsColors.surface)),
            WorldHudLayout.objectives: (_) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < knob(WorldHudLayout.objectiveLines); i++)
                      line('Objetivo ${i + 1}: derrotá 3/5 enemigos'),
                  ],
                ),
            WorldHudLayout.chat: (_) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (var i = 0; i < knob(WorldHudLayout.chatLines); i++)
                      line('» Mensaje ${i + 1}'),
                  ],
                ),
            WorldHudLayout.quickbar: (_) => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 1; i <= 8; i++)
                      Padding(
                        padding: EdgeInsets.only(left: DsSpace.xs),
                        child: QuickSlot(
                            keyLabel: '$i', onPressed: i < 4 ? () {} : null),
                      ),
                  ],
                ),
            WorldHudLayout.selfBars: (_) => const SizedBox(
                  width: 200,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    RetroBar(value: 8, max: 10, color: ProtoColors.hp),
                    RetroBar(value: 5, max: 10, color: ProtoColors.mp),
                  ]),
                ),
          },
        ),
      );
    });

// ------------------------------------------------------------ BATALLA

BattlePartyMember _battleMember(String classId) {
  final cls = kClasses[classId]!;
  return BattlePartyMember(
    id: classId,
    name: cls.name,
    potions: 2,
    ethers: 1,
    build: PlayerBuild(
      classId: classId,
      level: 6,
      attributes: PlayerAttributes.base(cls.baseAttributes),
      equippedWeapon: kWeapons[cls.startWeaponId]!,
    ),
  );
}

/// Batalla de ejemplo (motor puro, azar fijo): guerrero de turno contra
/// un limo y un murciélago.
BattleState? _sampleBattle;
BattleState sampleBattle() => _sampleBattle ??= () {
      final engine =
          BattleEngine(stats: sampleRules.stats, random: () => 0.99);
      final start = engine.start(
        party: [_battleMember('guerrero'), _battleMember('maga')],
        enemyTypes: const ['slime', 'bat'],
        triggeredBy: 'guerrero',
      );
      return engine.nextTurn(start.state).state;
    }();

/// La batalla entera (escena + barra) al alto del lienzo, con el layout
/// y las perillas en edición.
Widget _battle(LayoutDoc doc, DsLayoutHooks? hooks) => Builder(builder: (context) {
      final size = MediaQuery.sizeOf(context);
      final b = sampleBattle();
      return SizedBox(
        width: size.width,
        height: math.max(360, size.height - 48),
        child: BattleView(
          battle: b,
          canAct: true,
          localId: b.currentId,
          onCommand: (_) => true,
          layout: doc,
          layoutHooks: hooks,
        ),
      );
    });

// ------------------------------------------------------------ ALIJO

/// Reglas del juego para las vistas previas (motor puro, sin red).
final ProgressionRules sampleRules = ProgressionRules(
    stats: StatsCalculator(
        classes: kClasses, treeRules: PassiveTreeRules(kPassiveTree)));

/// Personaje de ejemplo: guerrero Nv 5 con armas, pociones y materiales.
PlayerProfile sampleProfile() {
  var p = sampleRules.normalize(PlayerProfile(
    name: 'Ana',
    classId: 'guerrero',
    level: 5,
    credits: 5000,
    points: 2,
    attributes: const PlayerAttributes({
      Attribute.vit: 10,
      Attribute.esp: 4,
      Attribute.agi: 6,
      Attribute.fue: 15,
      Attribute.des: 9,
    }),
    items: const [
      ItemInstance(uid: 'espada_bronce', baseId: 'espada_bronce'),
      ItemInstance(
          uid: 'e1',
          baseId: 'espada_ignea',
          rarity: Rarity.epico,
          itemLevel: 10,
          name: 'Filo del Alba',
          affixes: [AffixRoll('feroz', 5, 7), AffixRoll('certero', 5, 3)]),
      ItemInstance(
          uid: 'r1',
          baseId: 'hacha_rompe',
          rarity: Rarity.raro,
          itemLevel: 10,
          name: 'Eco Voraz',
          affixes: [AffixRoll('feroz', 5, 6)]),
      ItemInstance(uid: 'c1', baseId: 'baculo_fuego', itemLevel: 2),
    ],
    equipped: 'espada_bronce',
  ));
  for (final k in StackKind.values) {
    p = InventoryRules.withStack(p, k, 3);
  }
  return p;
}

class _SampleStashHost implements StashBoardHost {
  _SampleStashHost()
      : profile = sampleProfile(),
        stash = Stash.empty().put(
            0,
            const StashEntry.item(ItemInstance(
                uid: 's1',
                baseId: 'katana_escarcha',
                rarity: Rarity.magico,
                itemLevel: 5)));
  @override
  ProgressionRules get rules => sampleRules;
  @override
  final PlayerProfile profile;
  @override
  final Stash stash;
  @override
  bool get busy => false;
  @override
  String? get notice => null;
  @override
  String? put(List<String> tokens, int tab) => null;
  @override
  String? take(List<int> cells) => null;
  @override
  bool moveStash(int from, int to) => false;
  @override
  bool moveCharacter(int from, int to) => false;
  @override
  void achievement(String id) {}
}

final _stashHost = _SampleStashHost();

Widget _stash(LayoutDoc doc, DsLayoutHooks? hooks) => PanelFrame(
      title: 'ALIJO',
      width: 1000,
      onClose: () {},
      actions: [PanelButton('CERRAR', onPressed: () {})],
      child: StashBoard(
          host: _stashHost,
          title: 'Ana · Guerrero · Nv 5',
          layout: doc,
          layoutHooks: hooks),
    );

// ------------------------------------------------------- INVENTARIO

/// Sesión local de ejemplo (motor puro, perfil en memoria, sin reloj ni
/// red): una sola para todas las vistas previas que la necesitan.
SessionController? _sampleSession;
SessionController sampleSession() => _sampleSession ??= SessionController(
      engine: SessionEngine(
          battles: BattleEngine(stats: sampleRules.stats),
          progression: sampleRules,
          achievementsEnabled: false),
      store: InMemoryProfileStore(sampleProfile()),
      clock: const SessionClock(autoStart: false),
    )..start();

/// Dibuja [build] con la vista de la sesión de ejemplo (vacío mientras
/// carga). Solo se reconstruye cuando cambia la sesión.
class _SessionPreview extends StatefulWidget {
  const _SessionPreview(this.build);
  final Widget Function(SessionView view, SessionController c) build;
  @override
  State<_SessionPreview> createState() => _SessionPreviewState();
}

class _SessionPreviewState extends State<_SessionPreview> {
  final _c = sampleSession();
  SessionView? _view;
  void Function()? _off;

  @override
  void initState() {
    super.initState();
    _off = _c.addListener((v) {
      if (mounted) setState(() => _view = v);
    });
  }

  @override
  void dispose() {
    _off?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _view;
    if (v == null) return const SizedBox(height: 200);
    final child = widget.build(v, _c);
    // Dentro de la app ya hay ProviderScope; el Editor suelto (tests)
    // usa uno propio con el motor de ejemplo.
    try {
      ProviderScope.containerOf(context, listen: false);
      return child;
    } catch (_) {
      return ProviderScope(overrides: [
        sessionEngineProvider.overrideWithValue(_c.engine),
      ], child: child);
    }
  }
}

Widget _inventory(LayoutDoc doc, DsLayoutHooks? hooks) => PanelFrame(
      title: 'PERSONAJE · INVENTARIO',
      width: 1000,
      onClose: () {},
      child: SizedBox(
        height: 560,
        child: _SessionPreview((v, c) => InventoryTab(
            shop: ShopContext(v, c), layout: doc, layoutHooks: hooks)),
      ),
    );

// ------------------------------------------- FUSIÓN / FORJA / CONDENSAR

Widget _armory(String title, Widget Function(ShopContext shop) build) =>
    PanelFrame(
      title: 'ARMERÍA · $title',
      width: 1000,
      onClose: () {},
      child: SizedBox(
        height: 560,
        child: _SessionPreview((v, c) => build(ShopContext(v, c))),
      ),
    );

Widget _fuse(LayoutDoc doc, DsLayoutHooks? hooks) => _armory('FUSIÓN',
    (shop) => CraftBench(shop: shop, layout: doc, layoutHooks: hooks));

Widget _forge(LayoutDoc doc, DsLayoutHooks? hooks) => _armory('FORJA',
    (shop) => ForgeTab(shop: shop, layout: doc, layoutHooks: hooks));

/// Con una elección pendiente, para que se vea la confirmación.
Widget _condense(LayoutDoc doc, DsLayoutHooks? hooks) => _armory(
    'CONDENSAR',
    (shop) => CondensePanel(
        shop: shop,
        layout: doc,
        layoutHooks: hooks,
        initialPending: (CraftMaterial.cristal, 1)));

// ------------------------------------------------------------ PERSONAJE

/// El panel entero (marco, pestañas, ATRIBUTOS) con la sesión de ejemplo.
Widget _character(LayoutDoc doc, DsLayoutHooks? hooks) => SizedBox(
      width: 1000,
      height: 620,
      child: _SessionPreview((v, c) => CharacterPanel(
          view: v,
          controller: c,
          layout: doc,
          layoutHooks: hooks,
          initialTab: CharacterTab.attributes)),
    );
