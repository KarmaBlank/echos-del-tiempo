import 'package:material_ui/material_ui.dart';

import '../theme/retro_text.dart';
import '../theme/retro_theme.dart' show DashedRectBorder;
import '../widgets/menu_focus.dart';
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
  });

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
    final gap = DsSpace.lg;
    final sep = DsText.subtitle(DsColors.textMuted);
    return Padding(
      key: const ValueKey('ds-picker'),
      padding: EdgeInsets.all(gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Text.rich(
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
              ),
            ),
            if (counter case final c?)
              Text(retroText(c),
                  key: const ValueKey('ds-picker-counter'),
                  style: DsText.detail(DsColors.textSecondary)),
          ]),
          if (notice != null) ...[
            SizedBox(height: DsSpace.sm),
            Center(child: notice),
          ],
          SizedBox(height: DsSpace.md),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              final dw = box.maxWidth * detailFraction;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: SingleChildScrollView(child: grid)),
                  SizedBox(width: DsSpace.md),
                  SizedBox(width: dw, child: detail),
                ],
              );
            }),
          ),
          SizedBox(height: DsSpace.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              back,
              SizedBox(width: gap),
              Expanded(
                child: Align(
                    alignment: Alignment.bottomRight,
                    child: status ?? const SizedBox.shrink()),
              ),
              if (primary != null) ...[SizedBox(width: gap), primary!],
            ],
          ),
        ],
      ),
    );
  }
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
