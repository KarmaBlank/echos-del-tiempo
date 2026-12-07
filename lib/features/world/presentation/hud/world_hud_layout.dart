import 'package:material_ui/material_ui.dart';

import '../../../../app/design/ds_layout_host.dart';
import '../../../../app/design/ds_step_fit.dart';
import '../../../../app/design/ds_world_frame.dart';
import '../../../../app/design/ds_tokens.dart';
import '../../../../app/theme/retro_panel.dart';
import '../../../../app/theme/retro_type.dart';
import '../../../../core/layout/layout_catalog.dart';
import '../../../../core/layout/layout_doc.dart';
import '../../../../core/layout/layout_spec.dart';

/// The world HUD as data (ui_reform.md § 6.2): three bands around the
/// map (`top`, `side`, `bottom`) and the `overlay` over it (short notices
/// and tooltips only, R9; it is the code's, no slot goes there).
abstract final class WorldHudLayout {
  static const screen = 'world_hud';

  static const clock = 'world.clock';
  static const statusChips = 'world.status_chips';
  static const menu = 'world.menu';
  static const party = 'world.party';
  static const minimap = 'world.minimap';
  static const objectives = 'world.objectives';
  static const chat = 'world.chat';
  static const quickbar = 'world.quickbar';
  static const selfBars = 'world.self_bars';

  /// Knobs (§ 6.2): each band on / off (the map grows), the side width
  /// and the size of the pieces.
  static const bandTop = 'band_top',
      bandSide = 'band_side',
      bandBottom = 'band_bottom',
      sideWidth = 'side_width',
      partyRows = 'party_rows',
      minimapSize = 'minimap_size',
      objectiveLines = 'objective_lines',
      chatLines = 'chat_lines';

  static final spec = LayoutScreenSpec(
    screen: screen,
    title: 'HUD DEL MAPA',
    version: 2,
    // v1 ids of the Editor's tests (§ 6.5).
    renames: const {
      'world_hud.clock': clock,
      'world_hud.minimap': minimap,
      'world_hud.party': party,
      'world_hud.objectives': objectives,
      'world_hud.chat': chat,
      'world_hud.menu': menu,
    },
    regions: const [
      LayoutRegionSpec('top', axis: LayoutAxis.row, label: 'Banda de arriba'),
      LayoutRegionSpec('side', label: 'Banda del costado'),
      LayoutRegionSpec('bottom',
          axis: LayoutAxis.row, label: 'Banda de abajo'),
      LayoutRegionSpec('overlay',
          label: 'Sobre el mapa (solo avisos y tooltips)'),
    ],
    slots: const [
      LayoutSlotSpec(menu,
          label: 'MENÚ y accesos', movable: false, interactive: true),
      LayoutSlotSpec(clock,
          label: 'Reloj del día', hideable: true, allowedRegions: {'top', 'side'}),
      LayoutSlotSpec(statusChips,
          label: 'Estado (oro, misión, sala)',
          hideable: true,
          allowedRegions: {'top', 'bottom'}),
      LayoutSlotSpec(party,
          label: 'Grupo',
          hideable: true,
          interactive: true,
          allowedRegions: {'side', 'bottom'}),
      LayoutSlotSpec(minimap,
          label: 'Minimapa',
          hideable: true,
          interactive: true,
          allowedRegions: {'side', 'top'}),
      LayoutSlotSpec(objectives,
          label: 'Objetivos',
          hideable: true,
          interactive: true,
          allowedRegions: {'side', 'bottom'}),
      LayoutSlotSpec(chat,
          label: 'Chat', hideable: true, allowedRegions: {'bottom', 'side'}),
      LayoutSlotSpec(quickbar,
          label: 'Barra rápida 1–8',
          interactive: true,
          allowedRegions: {'bottom'}),
      LayoutSlotSpec(selfBars,
          label: 'Tus barras', allowedRegions: {'bottom', 'side'}),
    ],
    defaults: LayoutDoc(screen: screen, version: 2, slots: const [
      SlotPlacement(menu, 'top', 0),
      SlotPlacement(statusChips, 'top', 1),
      SlotPlacement(clock, 'top', 2),
      SlotPlacement(party, 'side', 0),
      SlotPlacement(minimap, 'side', 1),
      SlotPlacement(objectives, 'side', 2),
      SlotPlacement(chat, 'bottom', 0),
      SlotPlacement(quickbar, 'bottom', 1),
      SlotPlacement(selfBars, 'bottom', 2),
    ]),
    params: const [
      LayoutParamSpec(bandTop,
          label: 'Banda de arriba', defaultValue: 1, min: 0, max: 1,
          help: '0 = apagada: el mapa crece.'),
      LayoutParamSpec(bandSide,
          label: 'Banda del costado', defaultValue: 1, min: 0, max: 1,
          help: '0 = apagada: el mapa crece.'),
      LayoutParamSpec(bandBottom,
          label: 'Banda de abajo', defaultValue: 1, min: 0, max: 1,
          help: '0 = apagada: el mapa crece.'),
      LayoutParamSpec(sideWidth,
          label: 'Ancho del costado',
          defaultValue: WorldFrameGeometry.baseSide,
          min: 120,
          max: 200,
          step: 10,
          help: 'Nunca pasa del 12 % de la ventana (R10).'),
      LayoutParamSpec(partyRows,
          label: 'Filas del grupo', defaultValue: 8, min: 4, max: 8,
          help: 'Con más miembros, los que no entran van en "+N".'),
      LayoutParamSpec(minimapSize,
          label: 'Alto del minimapa', defaultValue: 120, min: 90, max: 150,
          step: 10),
      LayoutParamSpec(objectiveLines,
          label: 'Líneas de objetivos', defaultValue: 4, min: 1, max: 4),
      LayoutParamSpec(chatLines,
          label: 'Líneas de chat', defaultValue: 2, min: 2, max: 3,
          help: '3 líneas solo entran con la banda de abajo más alta.'),
    ],
  );

  /// The doc in use (override → repo → code).
  static LayoutDoc doc([LayoutCatalog? catalog]) =>
      (catalog ?? LayoutCatalog.instance).docFor(spec);

  /// The knob [key] of [doc].
  static double param(LayoutDoc doc, String key) => spec.param(doc, key);

  /// The bands [doc] turns on.
  static WorldFrameBands bandsOf(LayoutDoc doc) => WorldFrameBands(
        top: param(doc, bandTop) >= 0.5,
        side: param(doc, bandSide) >= 0.5,
        bottom: param(doc, bandBottom) >= 0.5,
        sideWidth: param(doc, sideWidth),
      );

  /// Where the map goes in a [window] with the HUD of [doc] (the screen
  /// and the HUD ask the same thing).
  static WorldFrameGeometry geometry(BuildContext context, Size window,
          [LayoutDoc? doc]) =>
      WorldFrameLayout.geometryOf(context, window, bandsOf(doc ?? WorldHudLayout.doc()));
}

/// The framed world HUD: [WorldFrameLayout] fed by [WorldHudLayout] and
/// its slot builders ([slots]). Each band is a [RetroPanel] in its
/// compact density; inside, the slots of its region in the doc's order.
class WorldHudFrame extends StatelessWidget {
  const WorldHudFrame({
    super.key,
    required this.slots,
    this.overlay,
    this.map,
    this.doc,
    this.hooks,
  });

  final Map<String, DsSlotBuilder> slots;
  final Widget? overlay, map;
  final LayoutDoc? doc;
  final DsLayoutHooks? hooks;

  @override
  Widget build(BuildContext context) {
    final d = doc;
    if (d != null) return _frame(d);
    final c = LayoutCatalog.instance;
    return ListenableBuilder(
        listenable: c,
        builder: (context, _) => _frame(c.docFor(WorldHudLayout.spec)));
  }

  Widget _frame(LayoutDoc d) => DsLayoutHost(
        spec: WorldHudLayout.spec,
        doc: d,
        hooks: hooks,
        slots: slots,
        frame: (context, box, r) {
          final l = r.layout;
          Widget band(String id, Axis axis, AxisDirection edge) {
            final ids = l.of(id);
            final h = hooks;
            final kids = <Widget>[];
            for (var i = 0; i < ids.length; i++) {
              final w = slots[ids[i]]?.call(context);
              if (w == null && h == null) continue;
              final child = KeyedSubtree(
                  key: ValueKey('world-slot-${ids[i]}'),
                  child: w ?? const SizedBox.shrink());
              kids.add(h == null ? child : h.slot(context, ids[i], id, i, child));
            }
            final gap = DsSpace.xs;
            // Every piece shrinks (never overflows) when the band is
            // short for it: big text, a small window (R13). In fixed
            // steps, so the bands land on the same scales (R3).
            Widget fit(Widget w, Alignment a) =>
                DsStepFit(alignment: a, child: w);
            // A row: the first piece at the start, the rest at the end;
            // the chat takes what is left (no spacer then).
            final chat = kids.isNotEmpty &&
                ids.take(kids.length).contains(WorldHudLayout.chat);
            Widget out = axis == Axis.horizontal
                ? chat || kids.length < 2
                    // The chat takes what is left; each run of pieces
                    // beside it shrinks as ONE piece (v0.49.89: the bars
                    // and the quick bar at one scale, R3).
                    ? Row(children: [
                        for (final run in _runs(ids, kids.length)) ...[
                          if (run.first > 0) SizedBox(width: gap),
                          if (ids[run.first] == WorldHudLayout.chat)
                            Expanded(child: kids[run.first])
                          else
                            // Same share of the row as its pieces had.
                            Flexible(
                                flex: run.length,
                                child: fit(
                                    run.length == 1
                                        ? kids[run.first]
                                        : Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                                for (final i in run) ...[
                                                  if (i > run.first)
                                                    SizedBox(width: gap),
                                                  kids[i],
                                                ],
                                              ]),
                                    Alignment.centerLeft)),
                        ],
                      ])
                    // The whole band shrinks as ONE piece (v0.49.89): the
                    // first piece at the start, the rest at the end, all
                    // at the same scale. Fitting each piece on its own
                    // gave the clock, the gold and the menu three
                    // different on-screen text sizes (R3).
                    : LayoutBuilder(
                        builder: (context, c) => DsStepFit(
                              alignment: Alignment.centerLeft,
                              child: ConstrainedBox(
                                constraints:
                                    BoxConstraints(minWidth: c.maxWidth),
                                child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      kids[0],
                                      SizedBox(width: gap),
                                      Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            for (var i = 1;
                                                i < kids.length;
                                                i++) ...[
                                              if (i > 1) SizedBox(width: gap),
                                              kids[i],
                                            ],
                                          ]),
                                    ]),
                              ),
                            ))
                : LayoutBuilder(
                    builder: (context, c) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < kids.length; i++) ...[
                            if (i > 0) SizedBox(height: gap),
                            // The last piece takes the rest (objectives).
                            if (i == kids.length - 1)
                              Expanded(child: kids[i])
                            // The others keep their natural height, each
                            // capped to its share of 90 % of the band (a flex
                            // split gave every piece a third and shrank the
                            // minimap with room to spare, v0.49.88).
                            else
                              ConstrainedBox(
                                  constraints: BoxConstraints(
                                      maxHeight: ((c.maxHeight -
                                                  gap * (kids.length - 1)) *
                                              0.9 /
                                              (kids.length - 1))
                                          .clamp(0.0, double.infinity)),
                                  child: fit(
                                      SizedBox(width: c.maxWidth, child: kids[i]),
                                      Alignment.topCenter)),
                          ],
                        ]),
                  );
            if (h != null) {
              out = h.container(
                  context,
                  id,
                  axis == Axis.horizontal ? LayoutAxis.row : LayoutAxis.column,
                  ids,
                  out);
            }
            return RetroPanel(
              key: ValueKey('world-band-$id'),
              density: DsDensity.compact,
              edge: edge,
              child: ClipRect(child: out),
            );
          }

          return WorldFrameLayout(
            bands: WorldHudLayout.bandsOf(d),
            map: map,
            top: band('top', Axis.horizontal, AxisDirection.down),
            side: band('side', Axis.vertical, AxisDirection.right),
            bottom: band('bottom', Axis.horizontal, AxisDirection.up),
            overlay: overlay,
          );
        },
      );
}

/// Base sizes of the pieces, scaled like the bands.
double worldHudScaled(BuildContext context, double base) =>
    RetroType.width(context, base);

/// Indexes of the first [n] [ids] in runs: the chat alone, the pieces
/// between chats together.
List<List<int>> _runs(List<String> ids, int n) {
  final out = <List<int>>[];
  for (var i = 0; i < n; i++) {
    final isChat = ids[i] == WorldHudLayout.chat;
    if (isChat || out.isEmpty || ids[out.last.first] == WorldHudLayout.chat) {
      out.add([i]);
    } else {
      out.last.add(i);
    }
  }
  return out;
}
