import 'package:material_ui/material_ui.dart';

import '../theme/retro_text.dart';
import '../theme/retro_theme.dart' show DashedRectBorder;
import '../widgets/menu_focus.dart';
import '../../core/layout/layout_doc.dart';
import '../../core/layout/layout_spec.dart';
import 'ds_layout_host.dart';
import 'ds_tokens.dart';

/// Template PICKER (design_system.md § 6.6, v0.49.90): the screens that
/// pick one thing to go on with (world, character, and later the co-op
/// room). Breadcrumb on top with a counter on its right, the grid on the
/// left, the detail pane on the right, VOLVER bottom-left and the primary
/// action bottom-right (a status line in between).
///
/// Purely visual: every piece arrives built; it knows nothing about
/// worlds or characters.
class DsPickerTemplate extends StatelessWidget {
  const DsPickerTemplate({
    super.key,
    required this.crumbs,
    required this.grid,
    required this.detail,
    required this.back,
    this.counter,
    this.primary,
    this.status,
    this.notice,
    this.detailFraction = 0.36,
    this.layout,
    this.layoutHooks,
  });

  /// Layout being edited (Editor → LAYOUT); `null` = the saved one.
  final LayoutDoc? layout;
  final DsLayoutHooks? layoutHooks;

  /// Breadcrumb parts ("SOLITARIO", "MUNDO Test", "PERSONAJE"); the last
  /// one is where you are (title colour), the rest subtitle colour.
  final List<String> crumbs;

  /// Muted text on the right of the breadcrumb ("6 de 8 lugares").
  final String? counter;
  final Widget grid;
  final Widget detail;

  /// VOLVER (bottom-left).
  final Widget back;

  /// Main action (bottom-right), `null`: none.
  final Widget? primary;

  /// Status line between the two buttons.
  final Widget? status;

  /// A notice under the breadcrumb.
  final Widget? notice;

  /// Share of the width the detail pane takes.
  final double detailFraction;

  @override
  Widget build(BuildContext context) {
    final sep = DsText.subtitle(DsColors.textMuted);
    final crumbsText = Text.rich(
      TextSpan(children: [
        for (final (i, c) in crumbs.indexed) ...[
          if (i > 0) TextSpan(text: ' › ', style: sep),
          TextSpan(
              text: retroText(c),
              style: i == crumbs.length - 1
                  ? DsText.subtitle(DsColors.textTitle)
                  : DsText.subtitle(DsColors.textSubtitle)),
        ],
      ]),
      key: const ValueKey('ds-picker-crumbs'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return Padding(
      key: const ValueKey('ds-picker'),
      padding: EdgeInsets.all(DsSpace.lg),
      child: DsLayoutHost(
        spec: PickerLayout.spec,
        doc: layout,
        hooks: layoutHooks,
        slots: {
          PickerLayout.crumbs: (_) => crumbsText,
          PickerLayout.counter: (_) => counter == null
              ? null
              : Text(retroText(counter!),
                  key: const ValueKey('ds-picker-counter'),
                  style: DsText.detail(DsColors.textSecondary)),
          PickerLayout.notice: (_) => notice,
          PickerLayout.grid: (_) => grid,
          PickerLayout.detail: (_) => detail,
          PickerLayout.back: (_) => back,
          PickerLayout.status: (_) => status,
          PickerLayout.primary: (_) => primary,
        },
        frame: _frame,
      ),
    );
  }

  /// Header (crumbs · counter), the notice, grid │ detail, footer (back ·
  /// status · primary). Regions come from data (Editor → LAYOUT).
  Widget _frame(BuildContext context, BoxConstraints box, DsRegions r) {
    final w = box.maxWidth.isFinite ? box.maxWidth : 1200.0;
    final dw = w * detailFraction;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        r.region('header'),
        if (!r.isEmpty('notice')) ...[
          SizedBox(height: DsSpace.sm),
          Center(child: r.region('notice')),
        ],
        SizedBox(height: DsSpace.md),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: SingleChildScrollView(child: r.region('grid'))),
              SizedBox(width: DsSpace.md),
              SizedBox(width: dw, child: r.region('detail')),
            ],
          ),
        ),
        SizedBox(height: DsSpace.sm),
        r.region('footer'),
      ],
    );
  }
}

/// Layout of the PICKER template as data (editor_layout.md § 4): header,
/// notice, grid, detail and footer regions; the grid and the detail stay
/// in place, the rest can move or hide in Editor → LAYOUT.
abstract final class PickerLayout {
  static const screen = 'picker';

  static const crumbs = 'picker.crumbs';
  static const counter = 'picker.counter';
  static const notice = 'picker.notice';
  static const grid = 'picker.grid';
  static const detail = 'picker.detail';
  static const back = 'picker.back';
  static const status = 'picker.status';
  static const primary = 'picker.primary';

  static const _bands = {'header', 'notice', 'footer'};

  static final spec = LayoutScreenSpec(
    screen: screen,
    title: 'ELEGIR (MUNDO / PERSONAJE)',
    regions: const [
      LayoutRegionSpec('header', axis: LayoutAxis.row, label: 'Encabezado'),
      LayoutRegionSpec('notice', label: 'Aviso'),
      LayoutRegionSpec('grid', label: 'Grilla'),
      LayoutRegionSpec('detail', label: 'Detalle'),
      LayoutRegionSpec('footer', axis: LayoutAxis.row, label: 'Pie'),
    ],
    slots: const [
      LayoutSlotSpec(crumbs,
          label: 'Migas', allowedRegions: _bands),
      LayoutSlotSpec(counter,
          label: 'Contador', hideable: true, allowedRegions: _bands),
      LayoutSlotSpec(notice,
          label: 'Aviso de la cuenta', hideable: true, allowedRegions: _bands),
      LayoutSlotSpec(grid, label: 'Grilla', movable: false),
      LayoutSlotSpec(detail, label: 'Detalle', movable: false),
      LayoutSlotSpec(back,
          label: 'VOLVER', interactive: true, allowedRegions: _bands),
      LayoutSlotSpec(status,
          label: 'Línea de estado', allowedRegions: _bands),
      LayoutSlotSpec(primary,
          label: 'Acción principal', interactive: true, allowedRegions: _bands),
    ],
    defaults: LayoutDoc(screen: screen, slots: const [
      SlotPlacement(crumbs, 'header', 0, rule: SlotRule(stretch: true)),
      SlotPlacement(counter, 'header', 1),
      SlotPlacement(notice, 'notice', 0),
      SlotPlacement(grid, 'grid', 0),
      SlotPlacement(detail, 'detail', 0),
      SlotPlacement(back, 'footer', 0),
      SlotPlacement(status, 'footer', 1, rule: SlotRule(stretch: true)),
      SlotPlacement(primary, 'footer', 2),
    ]),
  );
}

/// Grid of fixed-width cells for [DsPickerTemplate]: [columns] per row,
/// each cell as wide as the row allows.
class DsPickerGrid extends StatelessWidget {
  const DsPickerGrid(
      {super.key, required this.columns, required this.children});

  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final gap = DsSpace.sm;
        final w = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final c in children) SizedBox(width: w, child: c),
        ]);
      });
}

/// The "add one" cell of a picker grid ("NUEVO PERSONAJE", "CREAR
/// MUNDO"): dashed border, centred label. Disabled ([onTap] `null`):
/// grey, like every disabled control.
class DsAddCard extends StatelessWidget {
  const DsAddCard(this.label,
      {super.key, required this.onTap, this.height, this.tooltip});

  final String label;
  final VoidCallback? onTap;
  final double? height;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    Widget card(bool hot) => Container(
          height: height,
          padding: EdgeInsets.all(DsSpace.sm),
          decoration: ShapeDecoration(
            color: hot ? DsColors.surface : null,
            shape: DashedRectBorder(
                side: BorderSide(
                    color: on
                        ? (hot ? DsColors.focus : DsColors.border)
                        : DsColors.textDisabled,
                    width: 2)),
          ),
          alignment: Alignment.center,
          child: Text(retroText(label),
              textAlign: TextAlign.center,
              style: DsText.subtitle(
                  on ? DsColors.textSecondary : DsColors.textDisabled)),
        );
    final Widget w = on
        ? MenuFocusable(onTap: onTap!, builder: (context, hot) => card(hot))
        : card(false);
    final t = tooltip;
    return t == null ? w : Tooltip(message: t, child: w);
  }
}

/// One "label · value" line of a picker detail pane.
class DsPickerFact extends StatelessWidget {
  const DsPickerFact(this.label, this.value, {super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: DsSpace.xs),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: Text(retroText(label),
                  style: DsText.detail(DsColors.textSecondary))),
          SizedBox(width: DsSpace.sm),
          Flexible(
              child: Text(retroText(value),
                  textAlign: TextAlign.right,
                  style: DsText.body(DsColors.textPrimary))),
        ]),
      );
}

/// A colour swatch to pick (character colours): a filled square, golden
/// border when [selected], focus border on hover.
class DsSwatch extends StatelessWidget {
  const DsSwatch(this.color,
      {super.key, required this.onTap, this.selected = false, this.size = 28});

  final Color color;
  final VoidCallback onTap;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) => MenuFocusable(
        onTap: onTap,
        builder: (context, hot) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: color,
            border: Border.all(
                color: selected
                    ? DsColors.selected
                    : (hot ? DsColors.focus : DsColors.border),
                width: 2),
          ),
        ),
      );
}
