import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/i18n/catalog_text.dart';
import '../../core/text/text_detail.dart';
import '../theme/proto_colors.dart';
import '../theme/proto_markup.dart';
import '../theme/retro_hover_card.dart';
import '../theme/retro_text.dart';
import '../theme/retro_theme.dart';
import '../theme/ui_theme.dart';
import 'ds_button.dart';
import 'ds_focus.dart';
import 'ds_gold.dart';
import 'ds_tokens.dart';
import 'ds_ui_icon.dart';

// Catálogo de componentes (docs/specs/design_system.md § 6).

/// Pastilla con un número o una palabra corta. Va AL LADO del texto, nunca
/// encima. Base: `Badge` sin hijo.
class DsBadge extends StatelessWidget {
  const DsBadge(this.text,
      {super.key, this.neutral = false, this.dense = false});

  final String text;

  /// One text line tall (inside a band button: the 24 px top band).
  final bool dense;

  /// Sin relleno: texto secundario sobre la superficie.
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    final fs = MediaQuery.textScalerOf(context).scale(RetroType.label);
    final style =
        DsText.subtitle(neutral ? DsColors.textSecondary : ProtoColors.bg);
    // Cuadrada (regla pixel, design_system.md § Principios): rectángulo
    // de esquinas rectas con borde de 1 px, nunca la pastilla de Material.
    final bg = neutral ? DsColors.surfaceSunken : DsColors.actionPrimary;
    return Container(
      // Alto fs + 10 (el de la pastilla anterior), texto centrado.
      constraints: BoxConstraints(minWidth: fs + 10),
      padding: EdgeInsets.symmetric(
          horizontal: DsSpace.xs + 2, vertical: dense ? 0 : 4),
      decoration: BoxDecoration(
        color: bg,
        // Dense: the fill alone (one text line tall, no border px).
        border: dense
            ? null
            : Border.all(
                color: neutral ? DsColors.textSecondary : ProtoColors.bg,
                width: 1),
      ),
      child: Text(retroText(text),
          textAlign: TextAlign.center,
          textScaler: TextScaler.noScaling,
          style: style.copyWith(fontSize: fs, height: 1)),
    );
  }
}

/// Marca de aviso compacta: el "!" dorado de los NPC con novedades
/// (DsColors.reward), como átomo de UI (mapa de viaje, avisos). El
/// motivo va en el tooltip de quien la usa.
class DsMark extends StatelessWidget {
  const DsMark({super.key, this.glyph = '!'});

  final String glyph;

  @override
  Widget build(BuildContext context) => Text(glyph,
      textAlign: TextAlign.center,
      style: DsText.title(DsColors.reward).copyWith(height: 1));
}

/// Width of [text] on one line in [style], with the context's text
/// scaler (columns that must fit a label without wrapping or shrinking).
double dsTextWidth(BuildContext context, String text, TextStyle style) {
  final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context))
    ..layout();
  final w = tp.width;
  tp.dispose();
  return w;
}

/// Una pestaña: texto y, opcional, [badge] adentro a la derecha.
class DsTab {
  const DsTab(this.label, {this.badge, this.key, this.badgeKey});
  final String label;
  final String? badge;

  /// Clave de la pestaña y de su insignia (tests y atajos).
  final Key? key;
  final Key? badgeKey;
}

/// Fila de pestañas sobre `TabBar`. Elegida: texto dorado y subrayado.
class DsTabBar extends StatefulWidget {
  const DsTabBar(
      {super.key,
      required this.tabs,
      required this.index,
      required this.onChanged,
      this.wrap = false});

  final List<DsTab> tabs;
  final int index;
  final ValueChanged<int> onChanged;

  /// Narrow columns (EDITAR PUEBLO › CONSTRUIR): the tabs go down to a
  /// second line instead of scrolling with the last one cut at the edge.
  final bool wrap;

  @override
  State<DsTabBar> createState() => _DsTabBarState();
}

class _DsTabBarState extends State<DsTabBar>
    with TickerProviderStateMixin {
  late TabController _c = _make();

  TabController _make() => TabController(
      length: widget.tabs.length,
      initialIndex: widget.index,
      vsync: this,
      animationDuration: Duration.zero);

  @override
  void didUpdateWidget(DsTabBar old) {
    super.didUpdateWidget(old);
    if (old.tabs.length != widget.tabs.length) {
      _c.dispose();
      _c = _make();
    } else if (_c.index != widget.index) {
      _c.index = widget.index;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _label(DsTab t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text(retroText(t.label)),
        if (t.badge != null) ...[
          SizedBox(width: DsSpace.sm),
          DsBadge(t.badge!, key: t.badgeKey),
        ],
      ]);

  Widget _wrapped(BuildContext context) => Wrap(
        children: [
          for (final (i, t) in widget.tabs.indexed)
            DsPressable(
              key: t.key,
              onTap: () => widget.onChanged(i),
              builder: (context, st) {
                final on = i == widget.index;
                return Container(
                  // Compact: a second line must not eat the grid.
                  height: RetroType.width(context, DsMetrics.minHeightCompact),
                  padding: EdgeInsets.symmetric(horizontal: DsSpace.sm),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: st.hovered || st.focused
                          ? DsColors.hover
                          : Colors.transparent,
                      border: Border(
                          bottom: BorderSide(
                              color:
                                  on ? DsColors.selected : Colors.transparent,
                              width: 3))),
                  child: DefaultTextStyle.merge(
                      style: DsText.subtitle(
                          on ? DsColors.selected : DsColors.text),
                      child: _label(t)),
                );
              },
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    if (widget.wrap) return _wrapped(context);
    return TabBar(
      controller: _c,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      onTap: widget.onChanged,
      // El padding va dentro de cada pestaña (con su clave): la pestaña
      // completa, con su aire, es el área clickeable.
      labelPadding: EdgeInsets.zero,

      labelStyle: DsText.subtitle(),
      unselectedLabelStyle: DsText.subtitle(),
      labelColor: DsColors.selected,
      unselectedLabelColor: DsColors.text,
      indicator: const UnderlineTabIndicator(
          borderSide: BorderSide(color: DsColors.selected, width: 3),
          borderRadius: BorderRadius.zero),
      indicatorSize: TabBarIndicatorSize.tab,
      dividerHeight: 0,
      splashFactory: NoSplash.splashFactory,
      mouseCursor: SystemMouseCursors.click,
      overlayColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.hovered) || s.contains(WidgetState.focused)
              ? DsColors.hover
              : Colors.transparent),
      tabs: [
        for (final t in widget.tabs)
          Padding(
              key: t.key,
              padding: EdgeInsets.symmetric(horizontal: DsSpace.md),
              child: Tab(
                height: RetroType.width(context, DsMetrics.minHeight),
                child: _label(t),
              )),
      ],
    );
  }
}

/// Barra superior de un panel: título, [center] (pestañas) y [actions] a la
/// derecha ("?" siempre la última). Sin caja: solo una línea abajo.
class DsToolbar extends StatelessWidget {
  const DsToolbar(
      {super.key, required this.title, this.center, this.actions = const []});

  final String title;
  final Widget? center;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding:
          EdgeInsets.symmetric(horizontal: DsSpace.md, vertical: DsSpace.xs),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: DsColors.border, width: 2))),
      child: Row(children: [
        // Sin título (barra de una pestaña): arranca con [center].
        if (title.isNotEmpty) ...[
          Text(retroText(title), style: DsText.title()),
          SizedBox(width: DsSpace.lg),
        ],
        Expanded(
            child: Align(
                alignment: Alignment.centerLeft,
                child: center ?? const SizedBox.shrink())),
        // The actions wrap (16 px labels, R1) instead of overflowing.
        if (actions.isNotEmpty) ...[
          SizedBox(width: DsSpace.xs),
          Flexible(
            child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: DsSpace.xs,
                runSpacing: DsSpace.xs,
                children: actions),
          ),
        ],
      ]),
    );
  }
}

/// Tarjeta: superficie sin borde (borde dorado si está elegida). Con
/// [onTap], clickeable con hover.
class DsCard extends StatelessWidget {
  const DsCard(
      {super.key,
      required this.child,
      this.onTap,
      this.selected = false,
      this.hot = false,
      this.padding});

  final Widget child;
  final VoidCallback? onTap;
  final bool selected;

  /// Hover / foco forzado: la tarjeta la maneja otro (p. ej. el foco de
  /// teclado de un menú, `MenuFocusable`).
  final bool hot;

  /// Padding en vez del `md` por defecto.
  final EdgeInsets? padding;

  BoxDecoration _deco(bool hot) => BoxDecoration(
        color: hot ? DsColors.hover : DsColors.surface,
        border: Border.all(
            color: selected ? DsColors.selected : Colors.transparent, width: 2),
      );

  @override
  Widget build(BuildContext context) {
    Widget box(bool h) => Container(
        decoration: _deco(h || hot),
        padding: padding ?? EdgeInsets.all(DsSpace.md),
        child: child);
    if (onTap == null) return box(false);

    return DsPressable(onTap: onTap, builder: (_, s) => box(s.hot));
  }
}

/// Tipo de [DsToast].
enum DsToastKind { info, success, danger, reward }

/// Aviso de una línea con franja de color a la izquierda y × opcional.
/// [content] reemplaza al texto (avisos con marcado, como el chat);
/// [leading] es una marca de forma antes del texto (no solo el color);
/// [color] reemplaza al del tipo. Con [closeFocusable] `false` la × no
/// toma el foco (avisos del HUD: el teclado sigue en el juego y
/// `Retroceso` los cierra todos).
class DsToast extends StatelessWidget {
  const DsToast(this.message,
      {super.key,
      this.kind = DsToastKind.info,
      this.onClose,
      this.content,
      this.leading,
      this.color,
      this.textColor,
      this.closeKey,
      this.closeFocusable = true});

  final String message;
  final DsToastKind kind;
  final VoidCallback? onClose;
  final Widget? content;
  final Widget? leading;
  final Color? color;
  final Color? textColor;
  final Key? closeKey;
  final bool closeFocusable;

  Color get stripe =>
      color ??
      switch (kind) {
        DsToastKind.info => DsColors.mp,
        DsToastKind.success => DsColors.success,
        DsToastKind.danger => DsColors.danger,
        DsToastKind.reward => DsColors.reward,
      };

  @override
  Widget build(BuildContext context) {
    final close = onClose == null
        ? null
        : DsButton.icon(const Text('×'),
            key: closeKey,
            tooltip: 'Cerrar',
            onPressed: onClose,
            size: DsButtonSize.compact);
    return Container(
      decoration: BoxDecoration(
        color: DsColors.surface,
        border: Border(left: BorderSide(color: stripe, width: 4)),
      ),
      padding: EdgeInsets.only(
          left: DsSpace.md,
          right: DsSpace.xs,
          top: DsSpace.xs,
          bottom: DsSpace.xs),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (leading != null) ...[leading!, SizedBox(width: DsSpace.sm)],
        Flexible(
            child: Padding(
          padding: EdgeInsets.symmetric(vertical: DsSpace.xs),
          child: content ??
              DsGoldText.auto(message,
                  style: DsText.body(textColor ?? DsColors.textPrimary)),
        )),
        if (close != null) ...[
          SizedBox(width: DsSpace.sm),
          closeFocusable ? close : ExcludeFocus(child: close),
        ] else
          SizedBox(width: DsSpace.sm),
      ]),
    );
  }
}

/// Campo de búsqueda hundido, sobre `SearchBar` cuadrada.
class DsSearchField extends StatelessWidget {
  const DsSearchField(
      {super.key,
      this.hint = 'BUSCAR',
      this.controller,
      this.onChanged,
      this.onSubmitted,
      this.focusNode,
      this.width = 240});

  final String hint;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;

  /// Enter en el campo (p. ej. ir a la primera coincidencia).
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final double width;

  /// Ancho que necesita el hint entero (texto + márgenes + borde): una
  /// barra con lugar lo deja crecer hasta acá antes de cortarlo (v0.49.89).
  double naturalWidth(BuildContext context) {
    final tp = TextPainter(
        text: TextSpan(text: hint, style: DsText.detail()),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1)
      ..layout();
    final w = tp.width + 2 * DsSpace.sm + 2 * DsMetrics.controlBorder + 8;
    tp.dispose();
    return w;
  }

  @override
  Widget build(BuildContext context) {
    final h = RetroType.width(context, DsMetrics.minHeight);
    return LayoutBuilder(builder: (context, c) {
      // Dentro de un Flexible ocupa lo que haya hasta su ancho natural;
      // suelto, usa [width].
      final w = c.hasBoundedWidth
          ? c.maxWidth.clamp(0.0, naturalWidth(context))
          : RetroType.width(context, width);
      return SizedBox(
      width: w,
      child: SearchBar(
        controller: controller,
        focusNode: focusNode,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        hintText: hint,
        elevation: const WidgetStatePropertyAll(0),
        constraints: BoxConstraints(minHeight: h, maxHeight: h),
        backgroundColor: const WidgetStatePropertyAll(DsColors.surfaceSunken),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        shadowColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: DsSpace.sm)),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
        side: WidgetStateProperty.resolveWith((s) => BorderSide(
            color: s.contains(WidgetState.focused)
                ? DsColors.focus
                : s.contains(WidgetState.hovered)
                    ? DsColors.hoverBorder
                    : DsColors.borderControl,
            width: DsMetrics.controlBorder)),
        textStyle: WidgetStatePropertyAll(DsText.body(DsColors.textPrimary)),
        hintStyle: WidgetStatePropertyAll(DsText.detail()),
      ),
    );
    });
  }
}

/// Fila de UNA línea: [leading], [title] en principal, [detail] corto en
/// secundario en la misma línea, [trailing] a la derecha. Lo demás, en
/// [tooltip] (aparece con hover y foco).
class DsListRow extends StatelessWidget {
  const DsListRow({
    super.key,
    required this.title,
    this.detail,
    this.leading,
    this.trailing,
    this.onTap,
    this.selected = false,
    this.enabled = true,
    this.titleColor,
    this.detailColor,
    this.tooltip,
    this.focusNode,
    this.autofocus = false,
    this.compact = false,
    this.highlighted = false,
    this.subtitle,
    this.subtitleColor,
    this.subtitleWidget,
    this.tapWhenDisabled = false,
    this.shrinkTrailing = false,
    this.wrap = false,
    this.mark,
    this.titleMark,
    this.afterTitle,
  });

  /// Título y subtítulo completos (bajan de línea, sin "…"): listas de
  /// nombres largos en columnas angostas.
  final bool wrap;

  /// El dato de la derecha se achica (nunca desborda) si no entra.
  final bool shrinkTrailing;

  /// Segunda línea como widget (p. ej. un [DsStatLine]); si hay
  /// [subtitle], manda el texto.
  final Widget? subtitleWidget;

  /// Gris pero tocable (abre el detalle con el motivo completo).
  final bool tapWhenDisabled;

  final String title;
  final String? detail;

  /// Segunda línea corta (Detalle) debajo del título: qué hace o el
  /// motivo de una bloqueada. Una línea; se corta con "…".
  final String? subtitle;
  final Color? subtitleColor;

  /// Borde azul de "condición lista" ([DsColors.conditionReady]) cuando
  /// no está seleccionada (la selección manda con su dorado).
  final bool highlighted;

  /// Mark that never goes away: the title keeps this colour even when
  /// selected, and so does the border when it is not.
  final Color? mark;

  /// Title colour that stays even when selected, without touching the
  /// border (a ready battle action, ui-reform part 7).
  final Color? titleMark;

  /// Markers right after the title (sprite icons: instant, delay...).
  final Widget? afterTitle;

  /// Foco propio (listas que se recorren con flechas).
  final FocusNode? focusNode;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool selected;
  final bool enabled;
  final Color? titleColor;

  /// Color del dato corto (p. ej. el motivo de una desactivada, en rojo).
  final Color? detailColor;
  final Widget? tooltip;

  /// El foco de teclado arranca en esta fila (menús).
  final bool autofocus;

  /// Fila baja para listas densas (menú de batalla): aire vertical
  /// mínimo y `sm` a los lados.
  final bool compact;

  /// Con [shrinkTrailing] mide el ancho (LayoutBuilder); si no, nada:
  /// los menús que miden su contenido (intrínsecos) siguen andando.
  Widget _maybeMeasured(Widget Function(BoxConstraints? box) row) =>
      shrinkTrailing ? LayoutBuilder(builder: (_, box) => row(box)) : row(null);

  @override
  Widget build(BuildContext context) {
    Widget row(DsPressState s) => Container(
          padding: compact
              ? EdgeInsets.symmetric(horizontal: DsSpace.sm, vertical: 2)
              : EdgeInsets.symmetric(
                  horizontal: DsSpace.md, vertical: DsSpace.sm),
          decoration: BoxDecoration(
            color: s.hot ? DsColors.hover : Colors.transparent,
            border: Border.all(
                color: selected
                    ? DsColors.selected
                    : highlighted && enabled
                        ? DsColors.conditionReady
                        : mark ?? Colors.transparent,
                width: 2),
          ),
          child: _maybeMeasured((box) => Row(children: [
            if (leading != null) ...[leading!, SizedBox(width: DsSpace.sm)],
            Expanded(child: () {
              final line = Row(children: [
              Flexible(
                child: DsGoldText.auto(title,
                    maxLines: wrap ? null : 1,
                    overflow: wrap ? null : TextOverflow.ellipsis,
                    style: DsText.body(!enabled
                        ? DsColors.textDisabled
                        : mark ??
                            titleMark ??
                            (selected
                                ? DsColors.selected
                                : titleColor ?? DsColors.textPrimary))),
              ),
              if (afterTitle != null) ...[
                SizedBox(width: DsSpace.xs),
                afterTitle!,
              ],
              if (detail != null) ...[
                SizedBox(width: DsSpace.sm),
                // Un dato largo se corta con "…" (nunca desborda la fila).
                Flexible(
                  child: DsGoldText.auto(detail!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DsText.detail(detailColor ??
                          (enabled
                              ? DsColors.textSecondary
                              : DsColors.textDisabled))),
                ),
              ],
            ]);
              if (subtitle == null && subtitleWidget == null) return line;
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    line,
                    if (subtitle == null)
                      subtitleWidget!
                    else
                    DsGoldText.auto(subtitle!,
                        maxLines: wrap ? null : 1,
                        overflow: wrap ? null : TextOverflow.ellipsis,
                        style: DsText.detail(subtitleColor ??
                            (enabled
                                ? DsColors.textSecondary
                                : DsColors.textDisabled))),
                  ]);
            }()),
            if (trailing != null) ...[
              SizedBox(width: DsSpace.sm),
              if (shrinkTrailing)
                ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box!.maxWidth * 0.5),
                    child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: trailing!))
              else
                trailing!,
            ],
          ])),
        );
    final Widget body = DsPressable(
        focusNode: focusNode,
        onTap: enabled || tapWhenDisabled ? (onTap ?? () {}) : null,
        autofocus: autofocus,
        builder: (_, s) => row(s));
    if (tooltip == null) return body;
    return DsTooltip(card: tooltip!, child: body);
  }
}

/// Fila de ATRIBUTOS en una línea: nombre, valor, ★ de plan, − y "+3 VIT".
/// Pasando el tope blando, el botón dice `+3 → +1.5` en naranja.
class DsAttributeRow extends StatelessWidget {
  const DsAttributeRow({
    super.key,
    required this.name,
    required this.code,
    required this.value,
    this.planned = false,
    this.step = 3,
    this.cappedStep,
    this.onAdd,
    this.onRemove,
  });

  final String name;
  final String code;
  final int value;
  final bool planned;
  final num step;

  /// Lo que suma de verdad si pasa el tope (null: no lo pasa).
  final num? cappedStep;
  final VoidCallback? onAdd;
  final VoidCallback? onRemove;

  String _n(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

  @override
  Widget build(BuildContext context) {
    final capped = cappedStep != null;
    return Padding(
      padding:
          EdgeInsets.symmetric(horizontal: DsSpace.md, vertical: DsSpace.xs),
      child: Row(children: [
        SizedBox(
            width: RetroType.em(context, 14, size: RetroType.body),
            child: Text(name, style: DsText.body(DsColors.textPrimary))),
        SizedBox(
            width: RetroType.em(context, 5, size: RetroType.body),
            child: Text('$value',
                textAlign: TextAlign.right,
                style: DsText.body(DsColors.textPrimary))),
        SizedBox(width: DsSpace.sm),
        SizedBox(
          width: RetroType.em(context, 2, size: RetroType.label),
          child: planned
              ? const Tooltip(
                  message: 'En el plan',
                  child: DsUiIcon(DsIcon.star))
              : null,
        ),
        const Spacer(),
        DsButton.icon(const Text('-'),
            tooltip: 'Quitar $code',
            onPressed: onRemove,
            size: DsButtonSize.compact),
        SizedBox(width: DsSpace.xs),
        SizedBox(
            width: RetroType.em(context, 10) +
                2 *
                    (UiTheme.space(12) +
                        DsMetrics.controlBorder +
                        DsFocusRing.extent),
            child: DsButton(
              capped
                  ? '+${_n(step)} → +${_n(cappedStep!)}'
                  : '+${_n(step)} $code',
              onPressed: onAdd,
              size: DsButtonSize.compact,
              tooltip: capped ? 'Pasa el tope: rinde la mitad' : null,
              accent: capped ? DsColors.warning : null,
            )),
      ]),
    );
  }
}

/// `ATQ  15 → 50  ▲35`: flecha además del color (nunca solo el color).
/// ▲ verde si mejora, ▼ rojo si empeora ([higherIsBetter] `false`: menos
/// es mejor, p. ej. el peso). Sin cambio (o con [showChange] `false`),
/// solo `ATQ  15` en Detalle: un dato se muestra cuando cambia algo.
class DsStatLine extends StatelessWidget {
  const DsStatLine(this.label, this.from, this.to,
      {super.key,
      this.labelWidth = 5,
      this.format,
      this.diffFormat,
      this.higherIsBetter = true,
      this.showChange = true,
      this.suffix});

  final String label;
  final num from;
  final num to;
  final double labelWidth;

  /// Cómo se escribe un valor (`7.5`, `12%`); por defecto el número.
  final String Function(num)? format;

  /// Cómo se escribe la diferencia (sin signo); por defecto [format].
  final String Function(num)? diffFormat;
  final bool higherIsBetter;
  final bool showChange;

  /// Dato derivado al final, en Detalle (`(-12% daño)`, `(daño ×2)`,
  /// `peso 2.5`); se recorta con "…" antes que desbordar.
  final String? suffix;

  static String _n(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

  @override
  Widget build(BuildContext context) {
    final f = format ?? _n;
    final d = to - from;
    final changed = showChange && d.abs() > 1e-6;
    final good = higherIsBetter ? d > 0 : d < 0;
    final c = good ? DsColors.success : DsColors.danger;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
          // Never wraps mid-word ("CRÍ/T"): at least as wide as the
          // label on one line (never shrunk, R1).
          width: math.max(
              RetroType.em(context, labelWidth, size: RetroType.body),
              dsTextWidth(context, label, DsText.detail()) + 2),
          child: Text(label,
              maxLines: 1, softWrap: false, style: DsText.detail())),
      Text(f(from), style: DsText.detail()),
      if (changed) ...[
        const DsUiIcon(DsIcon.arrowRight),
        Text(f(to), style: DsText.body(DsColors.textPrimary)),
        SizedBox(width: DsSpace.sm),
        DsUiIcon(good ? DsIcon.up : DsIcon.down),
        Text((diffFormat ?? f)(d.abs()), style: DsText.body(c)),
      ],
      if (suffix != null) ...[
        SizedBox(width: DsSpace.sm),
        Flexible(
          child: Text(retroText(suffix!),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DsText.detail()),
        ),
      ],
    ]);

  }
}

/// Qué mide un [DsCost].
enum DsCostKind { mp, pulse, ult, count }

/// Costo de una acción, siempre en Cuerpo y a la derecha de la fila: MP
/// (azul, `4 MP`), Pulso (dorado, `2 P`), carga de ULT (`45%`, naranja
/// al 100 %) o cantidad (`x3`). En rojo si no alcanza.
class DsCost extends StatelessWidget {
  const DsCost.mp(this.amount, {super.key, this.affordable = true})
      : kind = DsCostKind.mp;
  const DsCost.pulse(this.amount, {super.key, this.affordable = true})
      : kind = DsCostKind.pulse;

  /// Carga de ULT en %: alcanza al 100.
  const DsCost.ult(this.amount, {super.key})
      : kind = DsCostKind.ult,
        affordable = amount >= 100;

  /// Cantidad que queda (`x3`): no alcanza en 0.
  const DsCost.count(this.amount, {super.key})
      : kind = DsCostKind.count,
        affordable = amount > 0;

  final int amount;
  final DsCostKind kind;
  final bool affordable;

  bool get pulse => kind == DsCostKind.pulse;

  /// El texto que se ve.
  String get label => switch (kind) {
        DsCostKind.mp => '$amount MP',
        DsCostKind.pulse => '$amount P',
        DsCostKind.ult => '$amount%',
        DsCostKind.count => 'x$amount',
      };

  @override
  Widget build(BuildContext context) {
    final c = switch (kind) {
      // La ULT sin cargar no es un error: secundario.
      DsCostKind.ult => affordable ? DsColors.warning : DsColors.textSecondary,
      _ when !affordable => DsColors.danger,
      DsCostKind.pulse => DsColors.pulse,
      _ => DsColors.mp,
    };
    return Text(label, maxLines: 1, style: DsText.body(c));
  }
}

/// Compact chip (quest_audit.md § 8): a short value ("+540 XP") with a
/// thin border of its color; the long explanation goes in [tip] (the
/// standard fixed-size tooltip). Visual only: the caller gives text.
class DsChip extends StatelessWidget {
  const DsChip(this.label, {super.key, required this.color, this.tip})
      : icon = null;

  /// StatusChip (ui_reform.md § 4.1): the same chip with a mandatory
  /// pixel icon before the text (R16: never colour alone), one line.
  /// [tone] colours the border and the text.
  const DsChip.status(
      {super.key, required Widget this.icon, required String text,
      required Color tone, this.tip})
      : label = text,
        color = tone;

  final String label;
  final Color color;

  /// Icon of [DsChip.status] (`null`: plain chip).
  final Widget? icon;

  /// Detail shown on hover (`null`: none).
  final String? tip;

  @override
  Widget build(BuildContext context) {
    final i = icon;
    final text = DsGoldText.auto(label,
        maxLines: i == null ? null : 1, style: DsText.detail(color));
    final box = Container(
      // One text line + border: it lives in the 24 px bands (v0.49.88).
      padding: EdgeInsets.symmetric(horizontal: DsSpace.xs),
      decoration: BoxDecoration(
          color: DsColors.surface,
          border: Border.all(color: color, width: 1)),
      child: i == null
          ? text
          : Row(mainAxisSize: MainAxisSize.min, children: [
              i,
              SizedBox(width: DsSpace.xs),
              text,
            ]),
    );
    final t = tip;
    return t == null || t.isEmpty ? box : box.tip(t);
  }
}

/// Etiqueta en mayúsculas con borde del color de su tipo.
/// Atom: the help marker next to a label whose tooltip explains it — the
/// pixel font's own `?` in the detail size and secondary text colour,
/// centred in a ≥ 24 px hover target (the tooltip is the caller's).
class DsHelpMark extends StatelessWidget {
  const DsHelpMark({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: RetroType.width(context, 24),
        height: RetroType.width(context, 24),
        child: Center(
            child: Text('?', style: DsText.detail(DsColors.textSecondary))),
      );
}

class DsTag extends StatelessWidget {
  const DsTag(this.text,
      {super.key, required this.color, this.dense = false})
      : textKey = null;

  const DsTag.instant({super.key})
      : dense = false,
        text = 'INSTANTE',
        textKey = 'ui.combat.tag.instant',
        color = DsColors.instant;
  const DsTag.canBreak({super.key})
      : dense = false,
        text = 'PUEDE QUEBRAR',
        textKey = 'ui.combat.tag.can_break',
        color = DsColors.warning;
  /// Marca de traslado (build_planner.md § 9.6): verde si va con el
  /// plan, apagada si no.
  const DsTag.buildFit(bool fits, {super.key})
      : dense = false,
        text = fits ? 'PARA TU BUILD' : 'NO VA CON TU BUILD',
        textKey = fits ? 'ui.build.tag.fits' : 'ui.build.tag.not_fits',
        color = fits ? DsColors.success : ProtoColors.dim;
  const DsTag.isNew({super.key})
      : dense = false,
        text = 'NUEVO',
        textKey = 'ui.inventory.tag.new',
        color = DsColors.reward;

  /// es-AR text (also the fallback of [textKey]).
  final String text;

  /// Key of the preset tags (docs/specs/i18n.md § 3.8).
  final String? textKey;
  final Color color;

  /// Compact badge next to a name (combat target card): detail-size
  /// text, so an inline symbol icon stays at [DsSizes.iconSm] and the
  /// tag never eats the name's width.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final shown = textKey == null ? text : CatalogText.of(textKey!, text);
    final style = dense ? DsText.detail(color) : DsText.subtitle(color);
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: dense ? DsSpace.xs : DsSpace.xs + 2,
          vertical: dense ? 1 : 3),
      decoration: BoxDecoration(
          border: Border.all(color: color, width: dense ? 1 : 2)),
      child: DsGoldText.hasRich(shown)
          ? DsGoldText(shown, style: style, maxLines: 1)
          : Text(retroText(shown), style: style, maxLines: 1),
    );
  }
}

/// Encabezado de sección: Subtítulo secundario + línea fina; acción
/// opcional a la derecha.
class DsSectionHeader extends StatelessWidget {
  const DsSectionHeader(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: DsSpace.md, bottom: DsSpace.xs),
      // Con texto enorme el título y la acción (hasta 45 % del ancho cada
      // uno) se achican: nunca desborda. La línea ocupa lo que sobra.
      child: LayoutBuilder(
        builder: (context, box) => Row(children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * 0.45),
            child:
                Text(retroText(text.toUpperCase()), style: DsText.subtitle()),
          ),
          // Los márgenes van dentro de la línea: con muy poco ancho se
          // achica la línea, no desborda la fila.
          Expanded(
              child: Padding(
                  padding: EdgeInsets.only(
                      left: DsSpace.sm,
                      right: trailing == null ? 0 : DsSpace.sm),
                  child: Container(height: 2, color: DsColors.border))),
          if (trailing != null) ...[
            ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth * 0.45),
                child: trailing!),
          ],
        ]),
      ),
    );
  }
}

/// Plegable: "▸ MÁS" / "▾ MENOS" (botón fantasma) y el contenido abajo.
class DsFold extends StatefulWidget {
  const DsFold(
      {super.key,
      required this.child,
      this.label = 'MÁS',
      this.openLabel = 'MENOS',
      this.initiallyOpen = false,
      this.tooltip});

  final Widget child;
  final String label;
  final String openLabel;
  final bool initiallyOpen;

  /// Qué hay adentro (tooltip del botón que abre y cierra).
  final String? tooltip;

  @override
  State<DsFold> createState() => _DsFoldState();
}

class _DsFoldState extends State<DsFold> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        DsButton(_open ? 'v ${widget.openLabel}' : '> ${widget.label}',
            tooltip: widget.tooltip,
            kind: DsButtonKind.ghost,
            size: DsButtonSize.compact,
            onPressed: () => setState(() => _open = !_open)),
        if (_open)
          Padding(
            padding: EdgeInsets.only(left: DsSpace.md, top: DsSpace.xs),
            child: DefaultTextStyle.merge(
                style: DsText.body(), child: widget.child),
          ),
      ],
    );
  }
}

/// A line of text with inline KEY INFO: `**…**` or `<key>…</key>` is
/// drawn in [DsText.key] (design_system.md § 3.4); the rest of the
/// prototype markup also works. Never truncates.
class DsRichText extends StatelessWidget {
  const DsRichText(this.markup, {super.key, this.style});

  /// An effect line (plain text): body, with every number in the Muted
  /// role (skill / passive tree tooltips, design_system.md § 3.4).
  DsRichText.effect(String text, {Key? key})
      : this(mutedNumbers(text), key: key);

  static final _number = RegExp(r'[+\-−]?\d+(?:[.,]\d+)?(?: ?%)?');

  /// [text] escaped, with its numbers wrapped in `<muted>`.
  static String mutedNumbers(String text) => protoEsc(text).splitMapJoin(
      _number,
      onMatch: (m) => '<muted>${m[0]}</muted>',
      onNonMatch: (s) => s);

  /// Markup, already escaped where it holds free text.
  final String markup;

  /// Base style; [DsText.body] by default.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) =>
      ProtoText(markup, style: style ?? DsText.body());
}

/// Atajo del pie de un [DsTooltipCard]: tecla + qué hace.
class DsShortcut {
  const DsShortcut(this.key, this.label);
  final String key;
  final String label;
}

/// Tarjeta de tooltip: una columna, ancho máximo, scroll si no entra,
/// pie de atajos.
class DsTooltipCard extends StatelessWidget {
  const DsTooltipCard({
    super.key,
    required this.title,
    this.titleColor,
    this.subtitle,
    this.subtitleColor,
    this.tags = const [],
    this.children = const [],
    this.shortcuts = const [],
    this.detail,
    this.titleStyle,
  });

  /// One-line tooltip: [text] as body markup (`**…**` = KEY); with
  /// [isKey] the whole line is KEY INFO (why a control is disabled).
  DsTooltipCard.text(String text, {Key? key, bool isKey = false})
      : this(
            key: key,
            title: text,
            titleStyle: isKey ? DsText.key() : DsText.body());

  /// Overrides the title style ([DsTooltipCard.text]); the title is
  /// then markup.
  final TextStyle? titleStyle;

  /// Texto DETALLADO (plano) del objeto (ui_minimal.md § 8.3): con
  /// TEXTOS en RESUMIDO va plegado en `MÁS DETALLE` debajo de
  /// [children]; en DETALLADO no se dibuja (ya se ve todo).
  final String? detail;

  /// Name of the thing: title role ([DsText.heading]). [titleColor]
  /// only where the colour is the point (rarity).
  final String title;
  final Color? titleColor;

  /// Type / rarity line: subtitle role. Markup (`**…**` = KEY).
  final String? subtitle;
  final Color? subtitleColor;
  final List<Widget> tags;
  final List<Widget> children;
  final List<DsShortcut> shortcuts;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    // ≤ 45 % del alto: entra arriba o abajo de cualquier objetivo (el
    // resto scrollea), siempre dentro de pantalla.
    final maxH = screen.height * 0.45;
    return Container(
      constraints: BoxConstraints(
          minWidth: DsMetrics.tooltipMinWidthOf(context),
          maxWidth: DsMetrics.tooltipMaxWidth(context),
          maxHeight: maxH),
      decoration: BoxDecoration(
        color: DsColors.background,
        border: Border.all(color: DsColors.borderControl, width: 2),
        boxShadow: const [
          BoxShadow(color: ProtoColors.shadow, offset: Offset(4, 4))
        ],
      ),
      padding: EdgeInsets.all(DsSpace.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Estilos fijos del DS: nunca el DefaultTextStyle del panel.
          // Título vacío: tarjeta de solo líneas (sin título).
          if (title.isEmpty)
            const SizedBox.shrink()
          else if (titleStyle case final ts?)
            DsRichText(title, style: ts)
          else
            Text(title, style: DsText.heading(titleColor)),
          if (subtitle != null) ...[
            SizedBox(height: DsSpace.xs),
            DsRichText(subtitle!,
                style: DsText.body(subtitleColor ?? DsColors.textSubtitle)),
          ],
          if (tags.isNotEmpty) ...[
            SizedBox(height: DsSpace.xs),
            Wrap(spacing: DsSpace.xs, runSpacing: DsSpace.xs, children: tags),
          ],
          if (children.isNotEmpty ||
              (detail != null && TextDetail.isSummary)) ...[
            if (title.isNotEmpty) SizedBox(height: DsSpace.sm),
            Flexible(
              child: SingleChildScrollView(
                child: DefaultTextStyle(
                  style: DsText.body(),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ...children,
                        if (detail != null && TextDetail.isSummary)
                          RetroTipFold(
                              key: const ValueKey('ds-tip-more'),
                              title: 'MÁS DETALLE',
                              body: protoEsc(detail!)),
                      ]),
                ),
              ),
            ),
          ],
          if (shortcuts.isNotEmpty) ...[
            SizedBox(height: DsSpace.sm),
            Wrap(spacing: DsSpace.md, runSpacing: DsSpace.xs, children: [
              for (final s in shortcuts)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                        border: Border.all(color: DsColors.border, width: 2)),
                    child: Text(s.key, style: DsText.detail(DsColors.text)),
                  ),
                  SizedBox(width: DsSpace.xs),
                  Text(s.label, style: DsText.detail()),
                ]),
            ]),
          ],
        ],
      ),
    );
  }
}

/// Muestra [card] (un [DsTooltipCard]) al pasar el mouse o con foco,
/// sobre la misma caja que [RetroTooltip] ([RetroHoverCard] sin marco):
/// anclada debajo del objetivo (arriba solo si casi no hay lugar), nunca
/// salta al crecer, scrollea si no entra y sigue abierta con el mouse
/// encima (ui_style.md § "Tooltips anclados").
class DsTooltip extends StatelessWidget {
  const DsTooltip({super.key, required this.card, required this.child});

  final Widget card;
  final Widget child;

  @override
  Widget build(BuildContext context) => RetroHoverCard(
        placement: RetroTipPlacement.below,
        gap: 4,
        interactive: true,
        frameless: true,
        builder: (_) => card,
        child: child,
      );
}

/// One line of text cut with "…"; only when it was cut, the full text
/// shows in a tooltip (R12, `DsTooltip` *whenTruncated*,
/// ui_reform.md § 4.1).
class DsTruncatedText extends StatelessWidget {
  const DsTruncatedText(this.text, {super.key, this.style, this.tip});

  final String text;
  final TextStyle? style;

  /// Tooltip text when cut (`null`: [text]).
  final String? tip;

  /// Whether [text] in [style] overflows [maxWidth] on one line.
  static bool cuts(BuildContext context, String text, TextStyle? style,
      double maxWidth) {
    if (!maxWidth.isFinite) return false;
    final tp = TextPainter(
        text: TextSpan(
            text: text,
            style: DefaultTextStyle.of(context).style.merge(style)),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1)
      ..layout(maxWidth: maxWidth);
    final cut = tp.didExceedMaxLines;
    tp.dispose();
    return cut;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final t = Text(text,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: style);
        return cuts(context, text, style, c.maxWidth) ? t.tip(tip ?? text) : t;
      });
}

/// Tooltip del sistema de diseño en una línea (game_editor.md § 7.6; `DsTooltip` +
/// `DsTooltipCard` con solo título):
/// todo control del Editor dice qué hace.
extension DsTipX on Widget {
  Widget tip(String text) =>
      DsTooltip(card: DsTooltipCard.text(text), child: this);
}
