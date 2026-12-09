import 'dart:math' as math;

import '../../../characters/presentation/character_colors_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'fishing_widgets.dart' show lifeSkillsLine;
import 'oficios_view.dart';
import '../../../../game_engine/rules/life_tree_rules.dart';

import '../../../../app/design/design.dart';
import '../../../../app/feature_flags.dart';
import '../../../ascension/domain/ascension_text.dart';
import '../../../characters/domain/unused_points.dart';
import '../../../characters/domain/xp_text.dart';
import '../../../characters/presentation/grimoire_section.dart';
import '../../../characters/presentation/ult_repertoire_view.dart';
import '../../../achievements/presentation/achievements_view.dart';
import '../../../bestiary/presentation/bestiary_view.dart';
import '../../../combat/presentation/game_sprites.dart';
import '../../../build_planner/domain/build_wants_of.dart';
import '../../../build_planner/presentation/build_fit_badge.dart';
import '../../../build_planner/presentation/build_plan_providers.dart';
import '../../../build_planner/presentation/build_planner_view.dart';
import '../../../../app/theme/panel_frame.dart';
import '../../../../app/theme/proto_colors.dart';
import '../../../../app/theme/proto_markup.dart';
import '../../../../app/theme/retro_text.dart';
import '../../../../app/theme/retro_theme.dart';
import '../../../../app/widgets/menu_focus.dart';
import '../../../../core/settings/settings_providers.dart';
import '../../../../game_engine/rules/battle_engine.dart';
import '../../../../game_engine/rules/build_guide_rules.dart';
import '../../../../game_engine/models/attributes.dart';
import '../../../characters/presentation/stash_panel.dart';
import '../../../../game_engine/models/bestiary.dart';
import '../../../../game_engine/models/build_plan.dart';
import '../../../../game_engine/models/player_profile.dart';
import '../../../../game_engine/models/game_session.dart';
import '../../../../game_engine/rules/attribute_advisor.dart';
import '../../../../game_engine/rules/progression_rules.dart';
import '../../../endgame/domain/endgame_text.dart';
import '../../../inventory/domain/battle_impact.dart';
import '../../../inventory/presentation/inventory_tab.dart';
import '../../../../core/i18n/i18n_providers.dart';
import '../../../inventory/presentation/loot_filter_tab.dart';
import '../../../inventory/presentation/shop_sections.dart';
import '../../../passive_tree/presentation/passive_tree_view.dart';
import '../session_controller.dart';
import '../session_sfx.dart' show sfxServiceProvider;
import '../session_view.dart';
import 'party_member_bar.dart';
import '../../../../app/design/ds_layout_host.dart';
import '../../../../core/layout/layout_doc.dart';
import 'character_layout.dart';
import '../../../../app/theme/retro_bar.dart';
import '../../../../app/theme/retro_panel.dart';
import '../../../../game_engine/models/item.dart' show ModStat;
import '../../../../game_engine/rules/stats_calculator.dart';

/// Nombre y efecto de cada atributo (`STATN`, `STATD` del prototipo).
const kAttributeInfo = {
  Attribute.vit: ('VIT', 'Vitalidad', '+4 vida máx.'),
  Attribute.esp: ('ESP', 'Espíritu', '+1.5 maná y poder mágico'),
  Attribute.agi: ('AGI', 'Agilidad', '+0.5 velocidad: turnos más seguidos'),
  Attribute.fue: ('FUE', 'Fuerza', 'daño de armas pesadas'),
  Attribute.des: (
    'DES',
    'Destreza',
    '+1.2% crítico, +0.1 velocidad, armas de precisión'
  ),
};

/// Pestañas del panel de personaje.
enum CharacterTab {
  attributes(
      'ATRIBUTOS',
      'Cada nivel da 1 punto (+3 a un atributo). Hasta el tope rinde '
          'completo; después, la mitad. Nada cambia hasta CONFIRMAR.'),
  oficios(
      'OFICIOS',
      'HABILIDADES: nivel, XP y un árbol por oficio (1 punto por nivel; '
          'reiniciar es gratis). INVENTARIO: las bolsas de Pesca, Granjero y '
          'Herrería, 40 casillas cada una. Solo en el pueblo.'),
  inventory(
      'EQUIPAMIENTO',
      'Arrastra para mover · clic para ver · clic derecho (o Enter): '
          'acciones. ORDENAR · LIMPIAR INVENTARIO: por rareza o elegidas a '
          'mano.'),
  tree(
      'ÁRBOL',
      'Pasivas de clase: 1 punto por nivel. Clic en un nodo lejano: tomar el '
          'camino entero. Arrastra para mover, rueda para zoom.'),
  ults(
      'ULT',
      'Tu repertorio de ULT: elegí la activa y mejorala fuera de combate. '
          'Nada se pierde al vender o desarmar un arma.'),
  filter(
      'FILTRO',
      'Reglas en orden: gana la primera que coincide. Ocultar no borra el '
          'loot: lo deja en el piso. Ayuda de la gramática en [?] y abajo.'),
  build(
      'BUILD',
      'Tu plan: metas con progreso automático. ★ marca en tienda, '
          'inventario y fusión lo que sirve; te avisa cuando avanzás.'),
  bestiary(
      'BESTIARIO',
      'Los enemigos que derrotaste (toda la cuenta): familia, debilidades, '
          'resistencias y botín. Derrotá a los que faltan para descubrirlos.'),
  achievements(
      'HAZAÑAS',
      'Una vez por cuenta, con recompensa para el personaje que la logra. '
          'Pasá el mouse por una fila para ver cómo se consigue.');

  const CharacterTab(this.label, this.hint);
  final String label;
  final String hint;

  /// Subtabs that show in the bar (ux_journey.md § 2, part 6). The rest
  /// are still reachable as `initialTab` (deep links) and fold into a
  /// visible one. ATRIBUTOS is its own tab again (v0.49.88).
  static List<CharacterTab> get visible => const [
        CharacterTab.inventory,
        CharacterTab.attributes,
        CharacterTab.tree,
        CharacterTab.oficios,
        CharacterTab.build,
      ];

  /// The visible subtab that hosts this one.
  CharacterTab get host => switch (this) {
        CharacterTab.ults => CharacterTab.tree,
        _ => this,
      };
}

/// Panel de personaje (`char` del prototipo, líneas 1298-1335): atributos
/// con vista previa del reparto al costado, armas con comparación y
/// árbol de pasivas. Se abre solo y no se puede cerrar mientras
/// `mustAllocate`. Ver docs/specs/panels.md § "Personaje".
class CharacterPanel extends ConsumerStatefulWidget {
  const CharacterPanel({
    super.key,
    required this.view,
    required this.controller,
    this.initialTab = CharacterTab.inventory,
    this.layout,
    this.layoutHooks,
  });

  /// Layout fijo (Editor → LAYOUT); `null` = el del catálogo
  /// (editor_layout.md § 6).
  final LayoutDoc? layout;
  final DsLayoutHooks? layoutHooks;

  final SessionView view;
  final SessionController controller;
  final CharacterTab initialTab;

  static const help = '<b>Personaje</b><br>'
      '<span class="k">ATRIBUTOS</span>: reparte los puntos de nivel; a la '
      'derecha ves cómo cambian tus stats antes de confirmar.<br>'
      '<span class="k">EQUIPAMIENTO</span> (tecla I): tus objetos; equipa, '
      'compara, tira o da a un compañero.<br>'
      '<span class="k">OFICIOS</span>: árboles y bolsas de Pesca, Granjero '
      'y Herrería.<br>'
      '<span class="k">ÁRBOL</span>: pasivas de clase.<br>'
      '<span class="k">FILTRO</span>: qué loot ves y cómo se marca.<br>'
      'Reiniciar puntos o árbol es gratis (salvo en batalla).';

  @override
  ConsumerState<CharacterPanel> createState() => _CharacterPanelState();
}

class _CharacterPanelState extends ConsumerState<CharacterPanel> {
  final _alloc = <Attribute, int>{};
  late var _tab = widget.initialTab;

  /// ÁRBOL filter: class tree or the ULT node (decision 3).
  late var _treeUlt = widget.initialTab == CharacterTab.ults;

  /// ATRIBUTOS: the attribute shown in DETALLE (`null` = the first one
  /// with pending points, else VIT).
  Attribute? _selAttr;

  /// INVENTARIO › CUENTA: the account stash instead of the bag.
  var _account = false;

  int get _allocSum => _alloc.values.fold(0, (a, b) => a + b);

  /// La ranura de la cuenta del miembro activo (`null` = el elegido): su
  /// plan de build (solo_party.md § 6.2).
  String? get _slot => widget.controller.slotOf(widget.view.actorId);

  @override
  void didUpdateWidget(CharacterPanel old) {
    super.didUpdateWidget(old);
    // Otro miembro: el reparto pendiente era del anterior.
    if (old.view.actorId != widget.view.actorId) _alloc.clear();
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final c = widget.controller;
    final prof = view.actor!.profile;
    final rules = c.engine.progression;
    final guards = ShopContext(view, c).guards;
    final must = view.mustAllocate;
    final left = prof.points - _allocSum;
    final cls = rules.catalog.classes[prof.classId]?.name ?? prof.classId;
    // Durante la subida de nivel se reparte primero.
    final tab = must ? CharacterTab.attributes : _tab.host;
    final tabs = CharacterTab.visible;
    final tabIndex = tabs.indexOf(tab).clamp(0, tabs.length - 1);
    final close = must ? null : c.closePanel;

    final closeButton = view.mode == SessionMode.prep
        ? PanelButton('< VOLVER A PREPARACIÓN',
            reason: must ? 'Reparte tus puntos' : null, onPressed: close)
        : PanelButton('CERRAR [ESC]',
            reason: must ? 'Reparte tus puntos' : null, onPressed: close);
    final isAttr = tab == CharacterTab.attributes;
    final treePts = UnusedPoints.of(prof, rules).tree;
    final confirmReason = guards.allocate(prof, _alloc);
    // Barra de herramientas de ATRIBUTOS (design_system.md § 4) y pie del
    // marco, armados por datos (editor_layout.md § 6).
    final slots = <String, DsSlotBuilder>{
      CharacterLayout.points: (_) => !isAttr || prof.points <= 0
          ? null
          : Text('Puntos: $left',
              key: const ValueKey('attr-points'),
              style: DsText.body(left > 0 ? DsColors.reward : DsColors.text)),
      CharacterLayout.respec: (_) => !isAttr || !guards.showRespec
          ? null
          : DsButton(
              ProgressionRules.freeRespec
                  ? 'REINICIAR PUNTOS (GRATIS)'
                  : 'REINICIAR PUNTOS',
              key: const ValueKey('respec'),
              kind: DsButtonKind.ghost,
              size: DsButtonSize.compact,
              tooltip: guards.respec(),
              onPressed: guards.respec() != null
                  ? null
                  : () {
                      if (c.respec()) setState(_alloc.clear);
                    }),
      CharacterLayout.undo: (_) => !isAttr || prof.points <= 0
          ? null
          : DsButton('DESHACER',
              key: const ValueKey('undo-points'),
              size: DsButtonSize.compact,
              onPressed: _allocSum == 0 ? null : () => setState(_alloc.clear)),
      CharacterLayout.confirm: (_) => !isAttr || prof.points <= 0
          ? null
          : DsButton('CONFIRMAR PUNTOS',
              key: const ValueKey('confirm-points'),
              kind: DsButtonKind.primary,
              size: DsButtonSize.compact,
              tooltip: confirmReason,
              onPressed: confirmReason == null ? _confirm : null),
      CharacterLayout.reason: (_) => !isAttr || confirmReason == null
          ? null
          : Text(confirmReason,
              key: const ValueKey('confirm-reason'), style: DsText.detail()),
      // COLORES (character_colors.md § 5): the same screen as in the
      // character select; saving goes through the host (SetColorsAction).
      // PERSONALIZAR, small and always visible at the top (title row).
      CharacterLayout.colors: (_) => DsButton(ref.t('ui.characters.customize'),
              key: const ValueKey('char-panel-colors'),
              size: DsButtonSize.compact, onPressed: () async {
            final picked = await CharacterColorsScreen.open(context,
                profile: prof,
                name: prof.name,
                sprites: ref.read(gameSpritesProvider).valueOrNull);
            if (picked != null) c.setColors(picked);
          }),
      CharacterLayout.close: (_) => closeButton,
    };
    Widget host(Widget Function(DsRegions r) frame) => DsLayoutHost(
        spec: CharacterLayout.spec,
        doc: widget.layout,
        hooks: widget.layoutHooks,
        slots: slots,
        frame: (context, box, r) => frame(r));
    final attrBar = host((r) => r.isEmpty('toolbar')
        ? const SizedBox.shrink()
        : Padding(
            padding: EdgeInsets.only(bottom: DsSpace.sm),
            child: r.region('toolbar')));

    final Widget body = switch (tab) {
      CharacterTab.attributes => _attributes(attrBar),
      // EQUIPO: grid + item detail, attributes in the right panel
      // (ux_journey.md § 4, decision 2).
      // INVENTARIO › CUENTA (decision 1): the account stash in place of
      // the bag, entered from the toolbar's CUENTA button.
      CharacterTab.inventory when _account && !must => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(spacing: DsSpace.sm, children: [
              DsButton(ref.t('ui.characters.inv_own'),
                  key: const ValueKey('inv-filter-own'),
                  size: DsButtonSize.compact,
                  onPressed: () => setState(() => _account = false)),
              DsButton(ref.t('ui.characters.inv_account'),
                  key: const ValueKey('inv-filter-account'),
                  size: DsButtonSize.compact,
                  selected: true,
                  onPressed: () {}),
            ]),
            SizedBox(height: DsSpace.sm),
            Expanded(
                child: SingleChildScrollView(
                    key: const ValueKey('inv-account'),
                    child: StashContent(view: view, controller: c))),
          ],
        ),
      CharacterTab.inventory => _equip(prof),
      // Por miembro: el editor arranca con el filtro de ese miembro (sin
      // la clave, al cambiar de miembro quedaba el texto del anterior y
      // GUARDAR se lo pisaba al nuevo).
      CharacterTab.ults => _ults(),
      CharacterTab.oficios => OficiosView(
          key: ValueKey('oficios-${view.actorId}'),
          profile: prof,
          controller: c,
          editBlocked: view.session.battle != null ? 'En batalla' : null,
          inTown: view.session.mode == SessionMode.lobby &&
              view.session.run == null),
      CharacterTab.filter => LootFilterTab(
          key: ValueKey('filter-tab-${view.actorId}'),
          shop: ShopContext(view, c)),
      CharacterTab.build => Consumer(
          builder: (context, ref, _) => BuildPlannerView(
                key: const ValueKey('build-planner'),
                rules: ref.watch(buildPlanRulesProvider),
                profile: prof,
                plan: ref.watch(buildPlanProvider).planFor(_slot),
                onEquip: c.equip,
                equipBlocked: (uid) =>
                    ShopContext(view, c).guards.equip(prof, uid),
                stash: stashWeapons(c.stash),
                onTakeNode: view.session.battle == null ? c.takeNode : null,
                onOpenAttributes: () =>
                    setState(() => _tab = CharacterTab.attributes),
                onOpenTree: () => setState(() => _tab = CharacterTab.tree),
                onOpenUlt: () => setState(() {
                  _tab = CharacterTab.tree;
                  _treeUlt = true;
                }),
                onChanged: (p) {
                  final slot = _slot;
                  ref
                      .read(buildPlanProvider.notifier)
                      .save(p, characterId: slot);
                  // El del líder lo manda `build_feed`; el de un compañero,
                  // acá (su condición `Build` del filtro).
                  if (slot != null) {
                    c.setMemberWants(
                        view.actorId,
                        buildWantsOf(ref.read(buildPlanRulesProvider), p, prof,
                            stash: stashWeapons(c.stash)));
                  }
                },
              )),
      // El visor del árbol ocupa todo el alto que queda debajo de su fila
      // de arriba (puntos, reinicio, buscador y zoom); con muy poco alto,
      // un visor mínimo que se desplaza.
      // ÁRBOL: class tree plus the special ULT node as a filter
      // (ux_journey.md § 4, decision 3).
      CharacterTab.tree => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(spacing: DsSpace.sm, children: [
              DsButton(ref.t('ui.characters.tree_class'),
                  key: const ValueKey('tree-filter-class'),
                  size: DsButtonSize.compact,
                  selected: !_treeUlt,
                  onPressed: () => setState(() => _treeUlt = false)),
              DsButton(ref.t('ui.characters.tree_ult'),
                  key: const ValueKey('tree-filter-ult'),
                  size: DsButtonSize.compact,
                  // An unseen ULT (ultimates_v2.md § 2.1): NUEVO until
                  // the subtab opens it.
                  badge: prof.ultNew.isEmpty
                      ? null
                      : DsBadge(ref.t('ui.inventory.tag.new'),
                          key: const ValueKey('tree-filter-ult-badge')),
                  selected: _treeUlt,
                  onPressed: () => setState(() => _treeUlt = true)),
            ]),
            SizedBox(height: DsSpace.sm),
            Expanded(
                child: _treeUlt
                    ? _ults()
                    : LayoutBuilder(
                        builder: (context, box) => box.maxHeight >= 330
                            ? _tree(null)
                            : SingleChildScrollView(child: _tree(240)))),
          ],
        ),
      // Bestiario de la cuenta (docs/specs/bestiary.md § 4).
      CharacterTab.bestiary => Consumer(
          builder: (context, ref, _) => BestiaryView(
                key: const ValueKey('bestiary-view'),
                bestiary: view.bestiary ?? BestiaryProgress.empty,
                sprites: ref.watch(gameSpritesProvider).valueOrNull,
              )),
      // Hazañas de la cuenta (docs/specs/achievements.md § 7): las del
      // perfil de sesión, que el host mantiene al día.
      CharacterTab.achievements => AchievementsView(
          key: const ValueKey('achievements-view'),
          progress: prof.achievements),
    };

    // Q / E, Ctrl+Tab y 1-5 cambian de pestaña (menu_focus.dart); no
    // mientras hay que repartir.
    return PartyMemberKeys(
      view: view,
      controller: c,
      child: MenuTabKeys(
        count: tabs.length,
        index: tabIndex,
        enabled: !must,
        onChanged: (i) => setState(() => _tab = tabs[i]),
        child: PanelFrame(
          title: must
              ? '¡SUBISTE A NIVEL ${prof.level}! 1 punto de atributo (+3) y 1 de árbol'
              : 'PERSONAJE',
          width: 1000,
          fill: true,
          // La ayuda de la pestaña (antes una línea fija arriba del
          // contenido) vive en el "?" (design_system.md § 2.4).
          help: '${switch (tab) {
            CharacterTab.filter => filterHelp(ref.strings),
            CharacterTab.tree when _treeUlt =>
              UltRepertoireView.helpOf(ref.strings),
            CharacterTab.build => BuildPlannerView.helpOf(ref.strings),
            CharacterTab.bestiary => ref.t('ui.bestiary.help'),
            CharacterTab.achievements => ref.t('ui.achievements.help'),
            // combat.md § "Límites": nada se encadena sin fin.
            CharacterTab.tree => '${CharacterPanel.help}<br>Los efectos '
                'encadenados tienen un límite: como máximo '
                '${BattleEngine.maxProcsPerStep} por acción, y una cadena '
                'no pasa de ${BattleEngine.maxProcDepth} pasos.',
            _ => CharacterPanel.help,
          }}<br><br><span class="k">${tab.label}</span>: ${protoEsc(tab.hint)}',
          onClose: close,
          // Tab abre y cierra PERSONAJE (panels.md § "Personaje").
          closeOnTab: true,
          // Flexible: con texto grande baja de línea en vez de desbordar.
          // Jerarquía por color: nombre en Cuerpo, clase en Subtítulo,
          // maestría y XP en Detalle (sin negritas).
          titleTrailing: Flexible(
              child: Text.rich(
                  key: const ValueKey('char-title-info'),
                  TextSpan(children: [
                    TextSpan(
                        text: retroText(profileTitle(prof)),
                        style: DsText.body(DsColors.textPrimary)),
                    TextSpan(
                        text: '  ${retroText(cls)} Lv${prof.level}',
                        style: DsText.body(DsColors.textSubtitle)),
                    if (prof.level >= ProgressionRules.maxLevel)
                      TextSpan(
                          text: '  ${retroText(masteryText(prof))}',
                          style: DsText.detail()),
                    // XP para subir (v0.8.6).
                    if (xpProgress(prof) != null)
                      TextSpan(
                          text: '  ${retroText(xpProgressText(prof))}',
                          style: DsText.detail()),
                  ]))),
          header: must
              ? null
              : PartyMemberBar.header(
                  view,
                  c,
                  Row(children: [
                    Expanded(
                        child: DsTabBar(
                      index: tabIndex,
                      onChanged: (i) => setState(() => _tab = tabs[i]),
                      // Puntos sin usar (passive_tree_v4.md § 7): insignia
                      // dentro de la pestaña, a la derecha del texto.
                      tabs: [
                        for (final t in tabs)
                          DsTab(t.label,
                              key: ValueKey('tab-${t.index}'),
                              badgeKey: ValueKey('tab-badge-${t.index}'),
                              badge: switch (t) {
                                CharacterTab.attributes when left > 0 =>
                                  '$left',
                                CharacterTab.tree when treePts > 0 =>
                                  '$treePts',
                                CharacterTab.oficios
                                    when LifeTreeRules.freeTotal(prof) > 0 =>
                                  '${LifeTreeRules.freeTotal(prof)}',
                                // ULT aprendidas sin mirar (ultimates_v2.md § 2.1).
                                CharacterTab.tree when prof.ultNew.isNotEmpty =>
                                  ref.t('ui.inventory.tag.new'),
                                _ => null,
                              }),
                      ],
                    )),
                    // Top of the menu, always visible (character_colors.md
                    // § 5): PERSONALIZAR.
                    host((r) => r.isEmpty('title')
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: EdgeInsets.only(left: DsSpace.sm),
                            child: r.region('title'))),
                  ])),
          actions: [
            host((r) => r.region('actions')),
          ],
          // Con muy poco alto la barra se desplaza (hasta la mitad) en vez
          // de desbordar.
          child: LayoutBuilder(
            builder: (context, box) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: body),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------- atributos ----------------

  /// ATRIBUTOS, its own tab again (v0.49.88, docs/preview/
  /// ui_atributos_tab.html): three compact panels side by side,
  /// ATRIBUTOS (table + points + actions + advice), ESTADÍSTICAS (HP/MP
  /// and the engine's derived stats, pending value in green) and DETALLE
  /// (the selected attribute). Stacked and scrolling when narrow.
  Widget _attributes(Widget toolbar) {
    final prof = widget.view.actor!.profile;
    final pending = [
      for (final a in Attribute.values)
        if ((_alloc[a] ?? 0) > 0) a,
    ];
    final sel = _selAttr ?? pending.firstOrNull ?? Attribute.vit;
    Widget panel(String title, String? note, Widget child, String key,
            {bool scroll = true, Widget? footer}) =>
        RetroPanel(
          key: ValueKey(key),
          density: DsDensity.compact,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Title and note on one line each, "…" when narrow, never
              // wrapped mid-word ("ESTADÍSTICA/S").
              Row(children: [
                Flexible(
                    flex: 3,
                    child: Text(title,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: DsText.subtitle(DsColors.reward))),
                SizedBox(width: DsSpace.sm),
                if (note != null)
                  Flexible(
                      flex: 2,
                      child: Text(note,
                          maxLines: 1,
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                          style: DsText.detail()))
                else
                  const Spacer(),
              ]),
              SizedBox(height: DsSpace.xs),
              if (scroll)
                Expanded(child: SingleChildScrollView(child: child))
              else
                child,
              // Actions stay pinned under the scroll area so CONFIRMAR
              // is always reachable.
              if (footer != null) ...[
                SizedBox(height: DsSpace.xs),
                // Up to half the panel at huge text sizes; scrolls past it.
                if (scroll)
                  Flexible(child: SingleChildScrollView(child: footer))
                else
                  footer,
              ],
            ],
          ),
        );
    final attrs = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (prof.points > 0)
          Container(
            key: const ValueKey('attr-strip'),
            margin: EdgeInsets.only(bottom: DsSpace.xs),
            padding: EdgeInsets.symmetric(
                horizontal: DsSpace.sm, vertical: DsSpace.xs),
            decoration: BoxDecoration(
                border: Border.all(color: DsColors.reward, width: 2)),
            child: Wrap(
                spacing: DsSpace.md,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                      ref.t('ui.characters.attr.pending',
                          {'n': _allocSum * kAttrPerPoint}),
                      key: const ValueKey('attr-pending-count'),
                      style: DsText.body(_allocSum > 0
                          ? DsColors.statusOk
                          : DsColors.textSecondary)),
                ]),
          ),
        _attrTable(sel),
        _attrList(),
      ],
    );
    final stats = _attrStats();
    final detail = _attrDetail(sel);
    return LayoutBuilder(builder: (context, box) {
      // Proportional columns: the panel template is a fixed share of
      // the window, so fixed scaled widths would stack the three
      // panels (and push CONFIRMAR out of view) at 720p.
      final side = box.maxWidth * 0.38;
      final det = box.maxWidth * 0.28;
      if (side < RetroType.width(context, 200) ||
          box.maxHeight < RetroType.width(context, 230)) {
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              panel(
                  ref.t('ui.characters.attr.title'),
                  ref.t('ui.characters.attr.per_point', {'n': kAttrPerPoint}),
                  attrs,
                  'attr-panel',
                  scroll: false,
                  footer: toolbar),
              SizedBox(height: DsSpace.sm),
              panel(ref.t('ui.characters.attr.stats'), null, stats,
                  'attr-stats-panel',
                  scroll: false),
              SizedBox(height: DsSpace.sm),
              panel(ref.t('ui.characters.attr.detail'), null, detail,
                  'attr-detail-panel',
                  scroll: false),
            ],
          ),
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
              width: side,
              child: panel(
                  ref.t('ui.characters.attr.title'),
                  ref.t('ui.characters.attr.per_point', {'n': kAttrPerPoint}),
                  attrs,
                  'attr-panel',
                  footer: toolbar)),
          SizedBox(width: DsSpace.sm),
          Expanded(
              child: panel(
                  ref.t('ui.characters.attr.stats'),
                  ref.t('ui.characters.attr.stats_note'),
                  stats,
                  'attr-stats-panel')),
          SizedBox(width: DsSpace.sm),
          SizedBox(
              width: det,
              child: panel(ref.t('ui.characters.attr.detail'), null, detail,
                  'attr-detail-panel')),
        ],
      );
    });
  }

  /// Attribute points the equipment adds (weapon implicit + affixes).
  Map<Attribute, int> _gearAttrs(PlayerProfile prof) {
    final rules = widget.controller.engine.progression;
    final m = StatsCalculator.modTotals(
        rules.equippedWeapon(prof), rules.equippedItem(prof));
    return {
      Attribute.vit: m[ModStat.vit] ?? 0,
      Attribute.esp: m[ModStat.esp] ?? 0,
      Attribute.agi: m[ModStat.agi] ?? 0,
      Attribute.fue: m[ModStat.fue] ?? 0,
      Attribute.des: m[ModStat.des] ?? 0,
    };
  }

  static const _attrIcons = {
    Attribute.vit: DsIcon.attrVit,
    Attribute.esp: DsIcon.attrEsp,
    Attribute.agi: DsIcon.attrAgi,
    Attribute.fue: DsIcon.attrFue,
    Attribute.des: DsIcon.attrDes,
  };

  /// One 34 px row per attribute: icon, abbreviation, BASE (+ pending in
  /// green), EQUIPO, TOTAL, − and +; a thin soft-cap line under it.
  Widget _attrTable(Attribute sel) {
    final prof = widget.view.actor!.profile;
    final left = prof.points - _allocSum;
    final gear = _gearAttrs(prof);
    final rowH = RetroType.width(context, 34);
    // Each column is as wide as its widest header (one line, never
    // shrunk: R1), at least 3.2 em ("EQUI/PO" wrapped at 1456 px).
    final heads = [
      ref.t('ui.characters.attr.col_base'),
      ref.t('ui.characters.attr.col_gear'),
      ref.t('ui.characters.attr.col_total'),
    ];
    final headW = heads.map((h) => dsTextWidth(context, h, DsText.detail()));
    final minCol = RetroType.em(context, 3.2, size: RetroType.body);
    final wantCol = math.max(minCol, headW.reduce(math.max) + DsSpace.sm);
    final plan = ref.watch(buildPlanProvider).planFor(_slot);
    return LayoutBuilder(builder: (context, box) {
      // Room left after icon, abbreviation and the − / + buttons; with too
      // little, the header ends in "…" (one line, never shrunk).
      final fixed = DsUiIcon.inlineFor(DsText.body().fontSize) +
          RetroType.em(context, 2.5, size: RetroType.body) +
          rowH * 2 +
          DsSpace.xs * 6 +
          4;
      final col = box.hasBoundedWidth
          ? math.min(wantCol, math.max(minCol, (box.maxWidth - fixed) / 3))
          : wantCol;
      Widget cell(Widget w) => SizedBox(
          width: col, child: Align(alignment: Alignment.centerRight, child: w));
      Widget head(String text) => cell(Text(text,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: DsText.detail()));
      return InitialFocus(
        enabled: left > 0,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              const Spacer(),
              for (final h in heads) head(h),
              SizedBox(width: rowH * 2 + DsSpace.xs * 2),
            ]),
            for (final a in Attribute.values)
              () {
                final (short, _, _) = kAttributeInfo[a]!;
                final base = prof.attributes[a];
                final add = _alloc[a] ?? 0;
                final shown = base + add * kAttrPerPoint;
                final total = shown + gear[a]!;
                final cap = kAttrSoftCap[a]!;
                final addText = add > 0
                    ? ' ${protoColor(ProtoColors.green, '+${add * kAttrPerPoint}')}'
                    : '';
                final baseText = shown > cap
                    ? protoColor(ProtoColors.orange, '$base')
                    : '$base';
                final target = plan.attributes[a];
                final on = a == sel;
                // No hover box over the rows (it pinned on click and hid
                // ESP..DES): the selected attribute's explanation lives in
                // DETALLE.
                return KeyedSubtree(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _selAttr = a),
                    child: Container(
                      key: ValueKey('attr-row-${a.name}'),
                      decoration: BoxDecoration(
                          border: Border.all(
                              color:
                                  on ? DsColors.selected : Colors.transparent,
                              width: 2)),
                      padding: EdgeInsets.symmetric(horizontal: DsSpace.xs),
                      child: Column(children: [
                        SizedBox(
                          height: rowH,
                          child: Row(children: [
                            DsUiIcon(_attrIcons[a]!,
                                size:
                                    DsUiIcon.inlineFor(DsText.body().fontSize)),
                            SizedBox(width: DsSpace.xs),
                            Expanded(
                                child: Row(children: [
                              Flexible(
                                  child: Text(short,
                                      maxLines: 1,
                                      overflow: TextOverflow.clip,
                                      style: DsText.subtitle(
                                          DsColors.textPrimary))),
                              // Build plan target (build_planner.md § 4.1).
                              if (target != null) ...[
                                SizedBox(width: DsSpace.xs),
                                Flexible(
                                    child: DsGoldText.auto('★ $shown/$target',
                                        key: ValueKey('build-attr-${a.name}'),
                                        style: DsText.detail(shown >= target
                                            ? ProtoColors.green
                                            : kPlanColor))),
                              ],
                            ])),
                            cell(FittedBox(
                                fit: BoxFit.scaleDown,
                                child: ProtoText('$baseText$addText',
                                    key: ValueKey('attr-value-${a.name}')))),
                            cell(Text('+${gear[a]}',
                                key: ValueKey('attr-gear-${a.name}'),
                                style: DsText.body(DsColors.textSubtitle))),
                            cell(Text('$total',
                                key: ValueKey('attr-total-${a.name}'),
                                style: DsText.body(DsColors.textTitle))),
                            SizedBox(width: DsSpace.xs),
                            SizedBox(
                              width: rowH,
                              child: DsButton.icon(
                                  Text('-',
                                      style: DsText.subtitle(add > 0
                                          ? DsColors.textPrimary
                                          : DsColors.textDisabled)),
                                  key: ValueKey('dec-${a.name}'),
                                  tooltip: add > 0
                                      ? 'Quitar $short (+$kAttrPerPoint sin confirmar)'
                                      : 'Solo quita puntos sin confirmar. Para reasignar '
                                          'los confirmados: REINICIAR PUNTOS',
                                  size: DsButtonSize.compact,
                                  onPressed: add > 0
                                      ? () => setState(() {
                                            _alloc[a] = add - 1;
                                            _selAttr = a;
                                          })
                                      : null),
                            ),
                            SizedBox(width: DsSpace.xs),
                            SizedBox(
                              width: rowH,
                              child: DsButton.icon(
                                  Text('+',
                                      style: DsText.subtitle(left > 0
                                          ? DsColors.statusOk
                                          : DsColors.textDisabled)),
                                  key: ValueKey('inc-${a.name}'),
                                  tooltip: '+$kAttrPerPoint $short',
                                  size: DsButtonSize.compact,
                                  onPressed: left > 0
                                      ? () => setState(() {
                                            _alloc[a] = add + 1;
                                            _selAttr = a;
                                          })
                                      : null),
                            ),
                          ]),
                        ),
                        // Soft cap (progression_v2.md § 2.2).
                        RetroBar(
                            key: ValueKey('attr-cap-${a.name}'),
                            value: shown,
                            max: cap,
                            height: 3,
                            color: shown > cap
                                ? ProtoColors.orange
                                : DsColors.textSubtitle),
                      ]),
                    ),
                  ),
                );
              }(),
          ],
        ),
      );
    });
  }

  /// ESTADÍSTICAS: HP / MP bars and the derived stats the engine
  /// computes (now → with the pending points, in green), in 2 columns.
  Widget _attrStats() {
    final prof = widget.view.actor!.profile;
    final rules = widget.controller.engine.progression;
    final now = rules.derivedStats(prof);
    final next = _allocSum == 0 ? now : rules.previewAllocation(prof, _alloc);
    String pct(num x) => '${(x * 100).round()}%';
    String dec(num x) => x.toStringAsFixed(1);
    Widget bar(String label, int a, int b, Color c, Key key) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DsStatLine(label, a, b, key: key),
            RetroBar(value: 1, max: 1, height: 6, color: c),
          ],
        );
    final lines = <Widget>[
      DsStatLine('ATQ', now.attack, next.attack,
          key: const ValueKey('stat-ATQ')),
      DsStatLine('MAG', now.magic, next.magic, key: const ValueKey('stat-MAG')),
      DsStatLine('DEF', now.defense, next.defense,
          key: const ValueKey('stat-DEF')),
      DsStatLine('DEF %', now.defensePercent, next.defensePercent,
          format: pct, key: const ValueKey('stat-DEFP')),
      DsStatLine('CRÍT', now.critChance, next.critChance,
          format: pct, key: const ValueKey('stat-CRIT')),
      DsStatLine('×CRÍT', now.critMultiplier, next.critMultiplier,
          format: dec, key: const ValueKey('stat-CRITX')),
      DsStatLine('VEL', now.speed, next.speed,
          format: dec, key: const ValueKey('stat-VEL')),
      DsStatLine('ROBO', now.lifeSteal, next.lifeSteal,
          format: pct, key: const ValueKey('stat-LS')),
      DsStatLine('REGEN', now.regenPerTurn, next.regenPerTurn,
          format: dec, key: const ValueKey('stat-REGEN')),
      DsStatLine('RES', now.statusResist, next.statusResist,
          key: const ValueKey('stat-RES')),
      DsStatLine('CURA', now.healBonus, next.healBonus,
          format: pct, key: const ValueKey('stat-HEAL')),
      DsStatLine('ULT', now.ultChargeBonus, next.ultChargeBonus,
          format: pct, key: const ValueKey('stat-ULT')),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        bar('HP', now.maxHp, next.maxHp, DsColors.statusOk,
            const ValueKey('stat-HP')),
        bar('MP', now.maxMp, next.maxMp, DsColors.textSubtitle,
            const ValueKey('stat-MP')),
        SizedBox(height: DsSpace.sm),
        LayoutBuilder(builder: (context, box) {
          final w = (box.maxWidth - DsSpace.md) / 2;
          return Wrap(
            key: const ValueKey('attr-derived'),
            spacing: DsSpace.md,
            children: [for (final l in lines) SizedBox(width: w, child: l)],
          );
        }),
        SizedBox(height: DsSpace.sm),
        ProtoText(
          _allocSum == 0
              ? protoColor(DsColors.textSecondary, 'Sin cambios pendientes')
              : 'Pendiente: ${protoColor(ProtoColors.green, [
                    for (final a in Attribute.values)
                      if ((_alloc[a] ?? 0) > 0)
                        '+${_alloc[a]! * kAttrPerPoint} ${kAttributeInfo[a]!.$1}',
                  ].join(' '))}',
          key: const ValueKey('pending-points'),
        ),
      ],
    );
  }

  /// DETALLE: what one point gives in [a], the hit with the current
  /// weapon before and after, the soft cap and base + equipment.
  Widget _attrDetail(Attribute a) {
    final prof = widget.view.actor!.profile;
    final rules = widget.controller.engine.progression;
    final (short, name, desc) = kAttributeInfo[a]!;
    final add = _alloc[a] ?? 0;
    final base = prof.attributes[a] + add * kAttrPerPoint;
    final gear = _gearAttrs(prof)[a]!;
    final cap = kAttrSoftCap[a]!;
    final now = _allocSum == 0
        ? rules.derivedStats(prof)
        : rules.previewAllocation(prof, _alloc);
    final next = rules.previewAllocation(prof, {..._alloc, a: add + 1});
    final impact =
        battleImpactMarkup(rules, now, next, weapon: rules.equippedItem(prof));
    final room = cap - base;
    return Column(
      key: ValueKey('attr-detail-${a.name}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(retroText(name.toUpperCase()), style: DsText.title()),
        Text(retroText(desc), style: DsText.body(DsColors.textSubtitle)),
        SizedBox(height: DsSpace.sm),
        ProtoText(
            'Cada punto: ${protoColor(DsColors.textTitle, '+$kAttrPerPoint $short')}'),
        if (impact != null)
          ProtoText(impact, key: const ValueKey('attr-impact')),
        SizedBox(height: DsSpace.sm),
        Text(ref.t('ui.characters.attr.soft_cap', {'cap': cap}),
            style: DsText.key()),
        SizedBox(height: DsSpace.xs),
        Text(
            'Base $base + equipo $gear = ${base + gear}'
            '${room > 0 ? ' (te faltan $room para el tope)' : ''}',
            key: const ValueKey('attr-detail-sum'),
            style: DsText.detail()),
      ],
    );
  }

  /// EQUIPO: grid + item detail (ATRIBUTOS has its own tab, v0.49.88).
  Widget _equip(PlayerProfile prof) => InventoryTab(
      shop: ShopContext(widget.view, widget.controller),
      pending: Map.of(_alloc),
      onAccount: () => setState(() => _account = true));

  Widget _attrList() {
    final view = widget.view;
    final prof = view.actor!.profile;
    final c = widget.controller;
    final rules = c.engine.progression;
    final guards = ShopContext(view, c).guards;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Con plan de build: el objetivo de cada atributo y a cuál
        // le faltan puntos (build_planner.md § 4.1).
        Consumer(builder: (context, ref, _) {
          final plan = ref.watch(buildPlanProvider).planFor(_slot);
          final want = [
            for (final a in Attribute.values)
              if ((plan.attributes[a] ?? 0) > prof.attributes[a])
                kAttributeInfo[a]!.$1,
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DsSectionHeader('ATRIBUTOS',
                  trailing: want.isNotEmpty && prof.points > 0
                      ? DsGoldText.auto(
                          '★ Según tu build: '
                          '${want.join(', ')}',
                          key: const ValueKey('build-attr-hint'),
                          style: DsText.detail(kPlanColor))
                      : null),
            ],
          );
        }),
        // Oficios (fishing.md § 3): Pesca y la caña equipada.
        lifeSkillsLine(prof),
        if (view.mustAllocate)
          Padding(
            padding: EdgeInsets.only(top: DsSpace.sm),
            child: Text('El equipo sigue cuando todos confirmen sus puntos.',
                style: DsText.body(DsColors.warning)),
          ),
        // Qué subir según el arma y el árbol (build_planner.md § 8).
        Consumer(
            builder: (context, ref, _) =>
                _advice(ref.watch(buildPlanProvider).planFor(_slot))),
        DsSectionHeader('CLASE',
            trailing: Text(
                view.mode == SessionMode.lobby
                    ? 'Cambiarla reinicia atributos y árbol'
                    : 'Solo en el lobby',
                style: DsText.detail())),
        Wrap(
          spacing: DsSpace.sm,
          runSpacing: DsSpace.sm,
          children: [
            for (final cl in rules.catalog.classes.values)
              if (FeatureFlags.instance.isCharacterAllowed(cl.id))
                DsButton(cl.name,
                    key: ValueKey('class-${cl.id}'),
                    size: DsButtonSize.compact,
                    selected: cl.id == prof.classId,
                    tooltip: cl.id == prof.classId
                        ? null
                        : guards.changeClass(prof, cl.id),
                    onPressed: cl.id == prof.classId ||
                            guards.changeClass(prof, cl.id) != null
                        ? null
                        : () {
                            if (c.changeClass(cl.id)) {
                              setState(_alloc.clear);
                            }
                          }),
          ],
        ),
        // Invocador (summoner.md § 8).
        GrimoireSection(rules: rules, profile: prof),
        if (prof.classId == 'paladin') ...[
          const DsSectionHeader('RASGOS DE PALADÍN'),
          const DsFold(
            label: 'VER RASGOS',
            openLabel: 'OCULTAR',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Básico: 3% aturdir · habilidades según el arma'),
                Text('Débil a perforante (×1.5) y a estados (+1)'),
                Text('Aura, Fortaleza y Protección: kit del Guardián'),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// SUGERENCIA: el reparto del asesor para los puntos libres del miembro
  /// activo en una línea, las razones plegadas (DsFold) y APLICAR (pide
  /// confirmar; descarta el reparto pendiente).
  Widget _advice(BuildPlan plan) {
    final view = widget.view;
    final c = widget.controller;
    final prof = view.actor!.profile;
    final s = AttributeAdvisor(c.engine.progression).recommend(prof, plan);
    if (s.isEmpty) return const SizedBox.shrink();
    final add = AttributeAdvisor.allocation(s);
    final split = AttributeAdvisor.split(s);
    final reason = ShopContext(view, c).guards.allocate(prof, add);
    Future<void> apply() async {
      final ok = await showBuildPicker<bool>(context, '¿APLICAR SUGERENCIA?', [
        PickOption(
            true,
            'Sí, repartir: $split',
            'Se gastan ${prof.points} puntos de ${prof.name}'
                '${_allocSum > 0 ? '; se descarta el reparto pendiente' : ''}.',
            key: 'advice-yes'),
        const PickOption(false, 'No', null, key: 'advice-no'),
      ]);
      if (ok != true || !mounted) return;
      if (c.allocate(add)) setState(_alloc.clear);
    }

    return Column(
      key: const ValueKey('attr-advice'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DsSectionHeader('SUGERENCIA',
            trailing: Text(
                plan.isEmpty ? 'según tu arma y tu árbol' : 'según tu build',
                style: DsText.detail())),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: DsSpace.md),
          child: Wrap(
              spacing: DsSpace.sm,
              runSpacing: DsSpace.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(retroText(split),
                    key: const ValueKey('attr-advice-split'),
                    style: DsText.body(kPlanColor)),
                DsButton('APLICAR SUGERENCIA',
                    key: const ValueKey('apply-advice'),
                    size: DsButtonSize.compact,
                    accent: kPlanColor,
                    tooltip: reason,
                    onPressed: reason == null ? apply : null),
              ]),
        ),
        Padding(
          padding: EdgeInsets.only(left: DsSpace.xs),
          child: DsFold(
            label: 'POR QUÉ',
            openLabel: 'OCULTAR',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final x in s)
                  Text(
                      retroText(
                          '${x.short} +${x.points}: ${x.reasons.join(' · ')}'),
                      key: ValueKey('attr-advice-${x.attribute.name}'),
                      style: DsText.detail()),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _confirm() {
    final add = {
      for (final e in _alloc.entries)
        if (e.value > 0) e.key: e.value,
    };
    if (widget.controller.allocate(add)) setState(_alloc.clear);
  }

  // ---------------- árbol ----------------

  Widget _ults() {
    final view = widget.view;
    final c = widget.controller;
    final prof = view.actor!.profile;
    final rules = c.engine.progression;
    return Consumer(
        builder: (context, ref, _) => UltRepertoireView(
            key: ValueKey('ults-${view.actorId}'),
            profile: prof,
            weapon: rules.equippedWeapon(prof),
            item: rules.equippedItem(prof),
            editable: view.session.battle == null,
            onSelect: c.selectUlt,
            onUpgrade: c.upgradeUlt,
            onSeen: c.markSeen,
            // Filtros y orden, por equipo (ultimates_v2.md § 2.1.1).
            prefs: ref.read(gameSettingsProvider).ultBrowse,
            onPrefs: (p) => ref
                .read(gameSettingsProvider.notifier)
                .update(ref.read(gameSettingsProvider).copyWith(ultBrowse: p)),
            // Vista previa (ultimates_v2.md § 2.5).
            stats: rules.derivedStats(prof),
            sprites: ref.watch(gameSpritesProvider).valueOrNull,
            sfx: ref.read(sfxServiceProvider)));
  }

  Widget _tree(double? height) {
    final view = widget.view;
    final c = widget.controller;
    final p = view.actor!.profile;
    final guards = ShopContext(view, c).guards;
    return Consumer(
      builder: (context, ref, _) => PassiveTreeView(
        planned: ref.watch(buildPlanProvider).planFor(_slot).treeNodes.toSet(),
        planOrder: BuildGuideRules(c.engine.progression)
            .treeOrder(ref.watch(buildPlanProvider).planFor(_slot), p),
        rules: c.engine.progression.treeRules,
        profile: p,
        inBattle: view.mode == SessionMode.battle,
        onTake: c.takeNode,
        onTakePath: c.takeNodes,
        onUntake: c.untakeNode,
        untakeReason: (id) => guards.untakeNode(p, id),
        onChooseMilestone: c.chooseMilestone,
        onMark: (id) {
          final slot = _slot;
          final plan = ref.read(buildPlanProvider).planFor(slot);
          ref
              .read(buildPlanProvider.notifier)
              .save(plan.toggleTreeNode(id), characterId: slot);
        },
        showReset: guards.showRespec,
        resetLabel: ProgressionRules.freeRespec
            ? 'REINICIAR ÁRBOL (GRATIS)'
            : 'REINICIAR ÁRBOL',
        resetReason: guards.resetTree(p),
        onReset: () => _resetTree(p),
        height: height,
        showHelp: false,
      ),
    );
  }

  /// REINICIAR ÁRBOL: con hitos elegidos pide confirmar (vuelven a
  /// quedar pendientes; progression_v2.md § 6).
  Future<void> _resetTree(PlayerProfile p) async {
    final c = widget.controller;
    if (p.milestone10 == null && p.milestone20 == null) {
      c.resetTree();
      return;
    }
    final ok = await showBuildPicker<bool>(context, '¿REINICIAR ÁRBOL?', [
      const PickOption(true, 'Sí, reiniciar',
          'También podés volver a elegir tus hitos (nivel 10 y 20).',
          key: 'tree-reset-yes'),
    ]);
    if (ok == true && mounted) c.resetTree();
  }
}
