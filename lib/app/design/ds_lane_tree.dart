import 'package:material_ui/material_ui.dart';

import '../../core/layout/layout_doc.dart';
import '../../core/layout/layout_spec.dart';
import '../theme/retro_text.dart';
import '../theme/retro_theme.dart' show DashedRectBorder;
import 'ds_components.dart' show DsTooltip;
import 'ds_focus.dart';
import 'ds_layout_host.dart';
import 'ds_tokens.dart';
import 'ds_ui_icon.dart';

/// Visual state of a [DsLaneNode] (no game rules here).
enum DsLaneNodeState { start, taken, available, locked }

/// One node of a [DsLaneTree]: an icon in a square box.
class DsLaneNode {
  const DsLaneNode(
      {required this.id,
      required this.icon,
      required this.state,
      this.big = false,
      this.tooltip});

  final String id;
  final DsIcon icon;
  final DsLaneNodeState state;

  /// Bigger box (the capstone of a lane).
  final bool big;

  /// Hover card (a `DsTooltipCard`), or `null`.
  final Widget? tooltip;
}

/// Heading of a lane: name and an optional muted line under it.
class DsLaneHeader {
  const DsLaneHeader(this.title, {this.subtitle});
  final String title;
  final String? subtitle;
}

/// One row of a [DsLaneTree]: its label ("Nv 13") and, per lane, the
/// nodes of that cell (one, or two side by side on a fork).
class DsLaneRow {
  const DsLaneRow(this.label,
      {required this.cells, this.reached = true, this.mark = false});

  final String label;
  final List<List<DsLaneNode>> cells;

  /// Row already reached (bright label) or not (muted).
  final bool reached;

  /// Draw the dashed "you are here" line under this row.
  final bool mark;
}

/// Organism: a tree drawn as named columns (lanes) read bottom to top
/// (ui_oficios mockup). Rows are given top first. Taken nodes: green
/// box; available: subtitle border; locked: grey dashed border; the
/// selected one gets a gold ring. Purely visual. Inside a scroll view it
/// scrolls itself so the highest reached row (else the bottom one) is
/// centred when it opens.
class DsLaneTree extends StatefulWidget {
  const DsLaneTree({
    super.key,
    required this.headers,
    required this.rows,
    required this.onSelect,
    this.selected,
    this.keyPrefix = 'lane-node',
  });

  final List<DsLaneHeader> headers;
  final List<DsLaneRow> rows;
  final String? selected;
  final ValueChanged<String> onSelect;

  /// Each node is keyed `<keyPrefix>-<id>` with a child keyed
  /// `<keyPrefix>-<id>-<state>` (same convention as the skill tree).
  final String keyPrefix;

  // Wide enough for "Nv 28" / "Lv 28" at the largest text scale.
  static double get _labelWidth => DsSizes.itemCell * 2;

  @override
  State<DsLaneTree> createState() => _DsLaneTreeState();
}

class _DsLaneTreeState extends State<DsLaneTree> {
  final _current = GlobalKey();

  List<DsLaneHeader> get headers => widget.headers;
  List<DsLaneRow> get rows => widget.rows;
  String? get selected => widget.selected;
  ValueChanged<String> get onSelect => widget.onSelect;
  String get keyPrefix => widget.keyPrefix;
  static double get _labelWidth => DsLaneTree._labelWidth;

  int get _currentRow {
    final i = rows.indexWhere((r) => r.reached);
    return i < 0 ? rows.length - 1 : i;
  }

  void _centre() => WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _current.currentContext;
        if (!mounted || c == null) return;
        Scrollable.ensureVisible(c, alignment: 0.5);
      });

  @override
  void initState() {
    super.initState();
    _centre();
  }

  @override
  void didUpdateWidget(DsLaneTree old) {
    super.didUpdateWidget(old);
    // Another trade (other lanes): centre again.
    if (old.keyPrefix != widget.keyPrefix ||
        old.headers.length != widget.headers.length ||
        (old.headers.isNotEmpty &&
            widget.headers.isNotEmpty &&
            old.headers.first.title != widget.headers.first.title)) {
      _centre();
    }
  }

  @override
  Widget build(BuildContext context) {
    final head = Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        SizedBox(width: _labelWidth),
        for (final (i, h) in headers.indexed)
          Expanded(
            child: Column(
              key: ValueKey('$keyPrefix-lane-$i'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(retroText(h.title.toUpperCase()),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: DsText.detail(DsColors.reward)),
                if (h.subtitle != null)
                  Text(h.subtitle!,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      style: DsText.muted()),
              ],
            ),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        head,
        SizedBox(height: DsSpace.xs),
        for (final (i, r) in rows.indexed) ...[
          i == _currentRow
              ? KeyedSubtree(key: _current, child: _row(r))
              : _row(r),
          if (r.mark) const _DashedLine(),
        ],
      ],
    );
  }

  Widget _row(DsLaneRow r) => SizedBox(
        height: DsSizes.iconLg + DsSpace.xs,
        child: Row(
          children: [
            SizedBox(
              width: _labelWidth,
              child: Text(r.label,
                  maxLines: 1,
                  style: r.reached ? DsText.body() : DsText.muted()),
            ),
            for (final c in r.cells)
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final (i, n) in c.indexed) ...[
                      if (i > 0) SizedBox(width: DsSpace.xs),
                      _node(n),
                    ],
                  ],
                ),
              ),
          ],
        ),
      );

  Widget _node(DsLaneNode n) {
    final size = n.big ? DsSizes.iconLg - DsSpace.sm : DsSizes.iconMd;
    final sel = n.id == selected;
    final locked = n.state == DsLaneNodeState.locked;
    final color = switch (n.state) {
      DsLaneNodeState.taken || DsLaneNodeState.start => DsColors.statusOk,
      DsLaneNodeState.available => DsColors.textSubtitle,
      DsLaneNodeState.locked => DsColors.textDisabled,
    };
    final big = n.big && !locked ? DsColors.reward : color;
    Widget box(bool hot) => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: n.state == DsLaneNodeState.taken ||
                    n.state == DsLaneNodeState.start
                ? DsColors.success.withValues(alpha: 0.25)
                : (hot ? DsColors.hover : null),
            shape: locked
                ? DashedRectBorder(side: BorderSide(color: color, width: 2))
                : RoundedRectangleBorder(
                    side: BorderSide(color: big, width: 2)),
          ),
          child: Opacity(
            opacity: locked ? 0.45 : 1,
            child: DsUiIcon(n.icon, size: DsSizes.iconSm),
          ),
        );
    Widget w = DsPressable(
      key: ValueKey('$keyPrefix-${n.id}'),
      onTap: () => onSelect(n.id),
      builder: (_, s) => Container(
        key: ValueKey('$keyPrefix-${n.id}-${n.state.name}'),
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
            border: Border.all(
                color: sel ? DsColors.selected : Colors.transparent, width: 2)),
        child: box(s.hot),
      ),
    );
    final t = n.tooltip;
    if (t != null) w = DsTooltip(card: t, child: w);
    return w;
  }
}

/// Horizontal dashed rule (the current-level mark of a [DsLaneTree]).
class _DashedLine extends StatelessWidget {
  const _DashedLine();

  @override
  Widget build(BuildContext context) => SizedBox(
      height: 2,
      child: CustomPaint(painter: _DashPainter(DsColors.textSubtitle)));
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 0.0; x < s.width; x += 7) {
      c.drawLine(Offset(x, 1), Offset(x + 4, 1), p);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// Template: tabs on top, a header band (notice · summary · reset), the
/// lane tree and, on the right, the detail with its actions at the
/// bottom. Bands come from data (Editor → LAYOUT, [BranchTreeLayout]).
class DsBranchTreeTemplate extends StatelessWidget {
  const DsBranchTreeTemplate({
    super.key,
    required this.tabs,
    required this.summary,
    required this.lanes,
    required this.detail,
    this.notice,
    this.reset,
    this.take,
    this.detailWidth,
    this.layout,
    this.layoutHooks,
  });

  final Widget tabs;
  final Widget summary;
  final Widget lanes;
  final Widget detail;
  final Widget? notice;
  final Widget? reset;
  final Widget? take;

  /// Width of the detail column (default [DsSizes.detailPaneWidth]).
  final double? detailWidth;
  final LayoutDoc? layout;
  final DsLayoutHooks? layoutHooks;

  @override
  Widget build(BuildContext context) => DsLayoutHost(
        spec: BranchTreeLayout.spec,
        doc: layout,
        hooks: layoutHooks,
        slots: {
          BranchTreeLayout.tabs: (_) => tabs,
          BranchTreeLayout.notice: (_) => notice,
          BranchTreeLayout.summary: (_) => summary,
          BranchTreeLayout.reset: (_) => reset,
          BranchTreeLayout.lanes: (_) => lanes,
          BranchTreeLayout.detail: (_) => detail,
          BranchTreeLayout.take: (_) => take,
        },
        frame: _frame,
      );

  Widget _frame(BuildContext context, BoxConstraints box, DsRegions r) {
    final box2 =
        BoxDecoration(border: Border.all(color: DsColors.border, width: 2));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        r.region('tabs'),
        SizedBox(height: DsSpace.sm),
        r.region('header'),
        SizedBox(height: DsSpace.sm),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                    decoration: box2,
                    padding: EdgeInsets.all(DsSpace.sm),
                    child: SingleChildScrollView(child: r.region('lanes'))),
              ),
              SizedBox(width: DsSpace.sm),
              Container(
                width: detailWidth ?? DsSizes.detailPaneWidth,
                decoration: box2,
                padding: EdgeInsets.all(DsSpace.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                        child:
                            SingleChildScrollView(child: r.region('detail'))),
                    if (!r.isEmpty('actions')) ...[
                      SizedBox(height: DsSpace.sm),
                      r.region('actions'),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Layout of [DsBranchTreeTemplate] as data (editor_layout.md § 4): the
/// lanes and the detail stay in place; tabs, notice, summary, reset and
/// TAKE can move or hide in Editor → LAYOUT.
abstract final class BranchTreeLayout {
  static const screen = 'trades';

  static const tabs = 'trades.tabs';
  static const notice = 'trades.notice';
  static const summary = 'trades.summary';
  static const reset = 'trades.reset';
  static const lanes = 'trades.lanes';
  static const detail = 'trades.detail';
  static const take = 'trades.take';

  static const _bands = {'tabs', 'header', 'actions'};

  static final spec = LayoutScreenSpec(
    screen: screen,
    title: 'OFICIOS (ÁRBOL)',
    regions: const [
      LayoutRegionSpec('tabs', axis: LayoutAxis.row, label: 'Pestañas'),
      LayoutRegionSpec('header', axis: LayoutAxis.row, label: 'Encabezado'),
      LayoutRegionSpec('lanes', label: 'Ramas'),
      LayoutRegionSpec('detail', label: 'Detalle'),
      LayoutRegionSpec('actions', axis: LayoutAxis.row, label: 'Acciones'),
    ],
    slots: const [
      LayoutSlotSpec(tabs, label: 'Oficios', allowedRegions: _bands),
      LayoutSlotSpec(notice,
          label: 'Aviso de reintegro', hideable: true, allowedRegions: _bands),
      LayoutSlotSpec(summary, label: 'Nivel y XP', allowedRegions: _bands),
      LayoutSlotSpec(reset,
          label: 'REINICIAR', interactive: true, allowedRegions: _bands),
      LayoutSlotSpec(lanes, label: 'Ramas', movable: false),
      LayoutSlotSpec(detail, label: 'Detalle', movable: false),
      LayoutSlotSpec(take,
          label: 'TOMAR', interactive: true, allowedRegions: _bands),
    ],
    defaults: LayoutDoc(screen: screen, slots: const [
      SlotPlacement(tabs, 'tabs', 0, rule: SlotRule(stretch: true)),
      SlotPlacement(notice, 'header', 0),
      SlotPlacement(summary, 'header', 1, rule: SlotRule(stretch: true)),
      SlotPlacement(reset, 'header', 2),
      SlotPlacement(lanes, 'lanes', 0),
      SlotPlacement(detail, 'detail', 0),
      SlotPlacement(take, 'actions', 0, rule: SlotRule(stretch: true)),
    ]),
  );
}
