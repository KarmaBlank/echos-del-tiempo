import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/i18n_providers.dart';
import '../design/ds_tokens.dart';
import 'proto_colors.dart';
import 'proto_markup.dart';
import 'retro_theme.dart';
import 'ui_theme.dart';

/// Dónde aparece la caja respecto de lo que se señala.
enum RetroTipPlacement {
  /// A la derecha (si no entra, a la izquierda), alineada arriba. Fichas
  /// grandes (comparación de armas).
  side,

  /// Debajo y centrada (si no entra, arriba), como el `#tip` del
  /// prototipo y el `Tooltip` de Flutter.
  below,
}

/// Caja del `#tip` (docs/specs/ui_style.md § "Tooltips") con lo que arme
/// [builder], al lado de [child] mientras el mouse está encima. No toma
/// el mouse; un clic la esconde.
///
/// Nunca se sale de la pantalla (margen [margin]): se corre hacia adentro
/// y, si es más alta que la pantalla, primero el texto se reparte en
/// columnas ([RetroTipText]) y, como último recurso, se achica lo justo
/// para entrar (sin recortar nada). Ver docs/specs/panels.md § "Comparar
/// armas".
class RetroHoverCard extends StatefulWidget {
  const RetroHoverCard({
    super.key,
    required this.builder,
    required this.child,
    this.gap = 8,
    this.margin = 8,
    this.placement = RetroTipPlacement.side,
    this.interactive = false,
    this.keyboardFocus = false,
    this.pinOnClick = true,
    this.beside = false,
    this.hint,
    this.frameless = false,
  });

  /// Sin la caja del `#tip`: [builder] trae su propia tarjeta (p. ej.
  /// `DsTooltipCard`), que scrollea en el alto que le toca.
  final bool frameless;

  /// Fijar con clic (por defecto; ui_style.md § "Tooltips anclados"):
  /// sin fijar, la caja no toma el mouse y se cierra apenas el puntero
  /// sale del objetivo (pasar a otra casilla la cambia al instante). Un
  /// clic izquierdo sobre el objetivo la fija (ahí sí toma el mouse:
  /// scroll y ▸ Más detalle); un segundo clic, Esc o un clic afuera la
  /// sueltan. Con `false` un clic solo la esconde.
  final bool pinOnClick;

  /// Pegada a la casilla del lado con más lugar, sin taparla nunca
  /// (fichas de ítems de las grillas).
  final bool beside;

  /// Línea de ayuda chiquita al pie (p. ej. `Alt: detalle · ...`).
  final String? hint;

  /// Teclas que se mantienen apretadas mientras hay una caja: Alt
  /// despliega todos los ▸ y Shift compara con la equipada.
  static final altHeld = ValueNotifier<bool>(false);
  static final shiftHeld = ValueNotifier<bool>(false);

  /// Lee Alt / Shift del teclado (también al abrir una caja).
  static void syncModifiers() {
    final k = HardwareKeyboard.instance;
    altHeld.value = k.isAltPressed;
    shiftHeld.value = k.isShiftPressed;
  }

  /// ¿La caja abierta está fijada con clic? (tests).
  static bool get pinned => _active?._pinned ?? false;

  /// El objetivo tiene el cursor de teclado aunque el foco esté en un
  /// ancestro (casilla de una grilla): con el teclado se muestra igual
  /// que con el mouse (v0.9.9, panels.md § "Teclado").
  final bool keyboardFocus;

  /// La caja tiene contenido para usar con el mouse (scroll, ▸): solo
  /// lo toma cuando está fijada con clic. Sin fijar se cierra al salir
  /// del objetivo, sin demora (v0.49.84).
  final bool interactive;

  /// La caja visible (una sola a la vez en toda la app; ui_style.md §
  /// "Tooltips").
  static _RetroHoverCardState? _active;

  /// ¿Hay una caja abierta? (tests).
  static bool get anyShowing => _active != null;

  /// Cierra la caja abierta, si hay (cambio de pantalla, menú contextual).
  static void dismissAll() => _active?._hide();

  /// Mientras hay un menú contextual abierto no se abre ninguna caja
  /// (nunca tooltip y menú a la vez; ui_style.md § "Tooltips").
  static bool suppressed = false;

  /// ¿La última entrada fue una tecla (no modificadora) y no el puntero?
  /// Los tips por foco solo se abren así (v0.19.1): `highlightMode` de
  /// Flutter queda en `traditional` también con el mouse en escritorio,
  /// y el autofocus al abrir / cambiar de pestaña mostraba el tip del
  /// primer elemento con el mouse quieto.
  static bool get keyboardNav {
    _installInputTracker();
    return _keyboardNav;
  }

  static set keyboardNav(bool v) {
    _installInputTracker();
    _keyboardNav = v;
  }

  static bool _keyboardNav = false;
  static bool _trackerOn = false;

  static void _installInputTracker() {
    // Idempotente: los tests de widgets limpian los handlers del teclado.
    HardwareKeyboard.instance
      ..removeHandler(_onKey)
      ..addHandler(_onKey);
    if (_trackerOn) return;
    _trackerOn = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute((e) {
      if (e is PointerDownEvent ||
          e is PointerSignalEvent ||
          (e is PointerHoverEvent && e.delta != Offset.zero)) {
        _keyboardNav = false;
      }
      // Un clic fuera de la caja abierta (y de su objetivo) la cierra
      // (fijada o no; ui_style.md § "Tooltips anclados").
      if (e is PointerDownEvent) _active?._onOutside(e);
      if (e is PointerHoverEvent) _active?._onHover(e.position);
    });
  }

  static bool _onKey(KeyEvent e) {
    if (_active != null) syncModifiers();
    if (e is KeyDownEvent && !_isModifier(e.logicalKey)) _keyboardNav = true;
    return _active?._onEscape(e) ?? false;
  }

  static bool _isModifier(LogicalKeyboardKey k) => _modifiers.contains(k);

  static final _modifiers = {
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
  };

  /// Contenido; se arma recién al mostrarse.
  final WidgetBuilder builder;
  final Widget child;
  final double gap;
  final double margin;
  final RetroTipPlacement placement;

  /// Texto del `#tip`: lectura ([RetroType.small], VT323) `#e8ecff`.
  static TextStyle get textStyle => TextStyle(
      fontFamily: RetroType.bodyFamily,
      letterSpacing: RetroType.letterSpacing,
      fontFamilyFallback: RetroType.bodyFallback,
      fontSize: RetroType.small,
      height: RetroType.line,
      color: ProtoColors.ink);

  /// Ancho máximo del texto de un tip en Normal: la caja de
  /// [DsMetrics.tooltipWidth] menos su padding y borde; crece con el
  /// tamaño del texto ([RetroType.width]).
  static const textWidth = DsMetrics.tooltipWidth - DsMetrics.tooltipInset;

  /// Padding interno de la caja (8 × 10 del `#tip`; más en AMPLIO).
  static EdgeInsets get padding => EdgeInsets.symmetric(
      horizontal: UiTheme.space(10), vertical: UiTheme.space(8));

  /// Borde de la caja: dorado en AZUL (como el prototipo); en OSCURO y
  /// ALTO CONTRASTE un gris / blanco (el dorado queda para el foco).
  static Color get borderColor => switch (UiTheme.kind) {
        InterfaceTheme.blue => ProtoColors.gold,
        InterfaceTheme.dark => ProtoColors.buttonBorder,
        InterfaceTheme.highContrast => ProtoColors.buttonBorder,
      };

  @override
  State<RetroHoverCard> createState() => _RetroHoverCardState();
}

class _RetroHoverCardState extends State<RetroHoverCard> {
  final _portal = OverlayPortalController();
  bool _overTarget = false;

  /// Dónde bajó el botón izquierdo sobre el objetivo: al soltar cerca es
  /// un clic (fija / suelta); si se arrastra, la caja se cierra.
  Offset? _downAt;

  /// Fijada con clic ([RetroHoverCard.pinOnClick]).
  bool _pinned = false;

  /// Abierta por [RetroHoverCard.keyboardFocus] (no por el mouse).
  bool _byKeyboard = false;

  /// Solo si su pantalla es la de arriba: una caja de una ruta tapada no
  /// se abre (ni queda abierta).
  bool get _routeCurrent => ModalRoute.of(context)?.isCurrent ?? true;

  @override
  void initState() {
    super.initState();
    RetroHoverCard._installInputTracker();
    if (widget.keyboardFocus) _syncKeyboard();
  }

  @override
  void didUpdateWidget(RetroHoverCard old) {
    super.didUpdateWidget(old);
    if (widget.keyboardFocus != old.keyboardFocus) _syncKeyboard();
  }

  void _syncKeyboard() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.keyboardFocus) {
        if (RetroHoverCard.keyboardNav) {
          _byKeyboard = true;
          _show();
        }
      } else if (!_overTarget && RetroHoverCard._active == this) {
        _hide();
      }
    });
  }

  void _show({Offset? at}) {
    if (!mounted || !_routeCurrent || RetroHoverCard.suppressed) return;
    // Sin Overlay (un widget suelto en un test) no hay dónde dibujarla.
    if (Overlay.maybeOf(context) == null) return;
    final other = RetroHoverCard._active;
    // Una caja fijada no se reemplaza al pasar por otra casilla.
    if (other != null && other != this && other._pinned) return;
    // El mouse está leyendo otra caja (pasó del objetivo a la caja): las
    // casillas que quedan debajo no la reemplazan.
    if (at != null &&
        other != null &&
        other != this &&
        other._overCard &&
        other._overCardAt != at &&
        other._nearCard(at)) {
      return;
    }
    if (other == this && _overCard) setState(() => _overCard = false);
    if (other != null && other != this) other._hide();
    RetroHoverCard.syncModifiers();
    RetroHoverCard._active = this;
    if (!_portal.isShowing) _portal.show();
    // El rastreador de entrada (Esc, clic afuera) va antes que los demás.
    RetroHoverCard._installInputTracker();
  }

  final _boxKey = GlobalKey();
  final _scroll = ScrollController();

  /// El mouse pasó del objetivo a la caja sin fijarla (item_tip_blocks.md
  /// § 1.5): la caja sigue abierta y toma el mouse (palabras subrayadas)
  /// hasta que el puntero sale de ella; al salir se cierra.
  bool _overCard = false;

  /// Dónde salió del objetivo hacia la caja: si en ese mismo movimiento
  /// entra a otra casilla (un salto directo), esa casilla la reemplaza.
  Offset? _overCardAt;

  /// Rectángulo global de la caja (`null` si no está dibujada).
  Rect? _cardRect() {
    final box = _boxKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// ¿[p] está sobre la caja o en la separación con su objetivo?
  bool _nearCard(Offset p) =>
      _cardRect()?.inflate(widget.gap + 2).contains(p) ?? false;

  bool _overTargetAt(Offset p) {
    final t = context.findRenderObject();
    if (t is! RenderBox || !t.hasSize || !t.attached) return false;
    return (t.localToGlobal(Offset.zero) & t.size).contains(p);
  }

  /// Movimiento del mouse con la caja abierta (rastreador global).
  void _onHover(Offset p) {
    if (!mounted || !_overCard || _pinned) return;
    if (_nearCard(p)) return;
    if (_overTargetAt(p)) {
      setState(() => _overCard = false);
      return;
    }
    _hide();
  }

  /// Clic (cualquier botón) fuera de la caja: la cierra. Lo llama el
  /// rastreador de entrada de [RetroHoverCard].
  void _onOutside(PointerDownEvent e) {
    if (!mounted || !_portal.isShowing) return;
    final box = _boxKey.currentContext?.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      final r = box.localToGlobal(Offset.zero) & box.size;
      if (r.contains(e.position)) return;
    }
    // Clic sobre el objetivo: lo maneja el objetivo (fija o suelta).
    final t = context.findRenderObject();
    if (t is RenderBox && t.hasSize) {
      final r = t.localToGlobal(Offset.zero) & t.size;
      if (r.contains(e.position)) return;
    }
    _hide();
  }

  bool _onEscape(KeyEvent e) {
    // Abierta por el cursor de teclado: Esc sigue siendo del panel.
    if (!mounted || _byKeyboard || !_portal.isShowing) return false;
    if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) {
      _hide();
      return true;
    }
    return false;
  }

  void _hide() {
    _byKeyboard = false;
    _overCard = false;
    _overTarget = false;
    _downAt = null;
    if (_pinned && mounted) {
      setState(() => _pinned = false);
    } else {
      _pinned = false;
    }
    if (RetroHoverCard._active == this) RetroHoverCard._active = null;
    if (_portal.isShowing) _portal.hide();
  }

  /// Salida del objetivo: sin fijar, se cierra en el acto.
  void _leave([Offset? at]) {
    if (_pinned) return;
    // Sale hacia la caja: queda abierta para leerla (item_tip_blocks.md
    // § 1.5); se cierra cuando el mouse sale de la caja.
    if (at != null &&
        widget.interactive &&
        _portal.isShowing &&
        _nearCard(at)) {
      _overCardAt = at;
      setState(() => _overCard = true);
      return;
    }
    _hide();
  }

  /// Clic izquierdo sobre el objetivo: fija, o suelta si ya estaba fijada.
  void _togglePin() {
    if (!widget.pinOnClick) return _hide();
    if (_pinned) return _hide();
    _byKeyboard = false;
    _show();
    if (RetroHoverCard._active == this) setState(() => _pinned = true);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Cambió la pantalla (se tapó la ruta): fuera la caja.
    if (!_routeCurrent && _portal.isShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _hide();
      });
    }
  }

  @override
  void deactivate() {
    // Sale del árbol (cambió la pantalla): deja de ser la caja activa.
    // El portal se va con el elemento; si vuelve (se movió), se cierra
    // después del cuadro (no se puede ocultar en medio del build).
    _overTarget = false;
    _downAt = null;
    _pinned = false;
    if (RetroHoverCard._active == this) RetroHoverCard._active = null;
    if (_portal.isShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && RetroHoverCard._active != this) _hide();
      });
    }
    super.deactivate();
  }

  @override
  void dispose() {
    _scroll.dispose();
    if (RetroHoverCard._active == this) RetroHoverCard._active = null;
    super.dispose();
  }

  /// Zona permitida de [RetroTipArea] en coordenadas del overlay.
  Rect? _areaRect() {
    final scope = context.getInheritedWidgetOfExactType<RetroTipArea>();
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    if (scope == null || overlay is! RenderBox || !overlay.hasSize) {
      return null;
    }
    final g = scope.bounds();
    if (g == null) return null;
    final o = overlay.localToGlobal(Offset.zero);
    final all = Offset.zero & overlay.size;
    final r = g.shift(-o).intersect(all);
    return r.width <= 0 || r.height <= 0 ? null : r;
  }

  Rect? _targetRect(BuildContext overlayContext) {
    final box = context.findRenderObject();
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || overlay is! RenderBox) {
      return null;
    }
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    return topLeft & box.size;
  }

  @override
  Widget build(BuildContext context) {
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (ctx) {
        final rect = _targetRect(ctx);
        if (rect == null) return const SizedBox.shrink();
        // Solo fijada toma el mouse (scroll, ▸); si no, es atravesable:
        // nunca tapa la casilla de al lado ni los botones de abajo.
        final box = RetroTipPinned(pinned: _pinned, child: _box(ctx));
        final child =
            _pinned || _overCard ? box : IgnorePointer(child: box);
        var area = _areaRect();
        // La zona es para lo que está adentro: un objetivo de afuera (la
        // EQUIPADA) usa toda la pantalla, sin cortarse ni scrollear.
        if (area != null && !area.contains(rect.center)) area = null;
        if (area == null) {
          return Positioned.fill(
            child: CustomSingleChildLayout(
              delegate: _HoverLayout(rect, widget.gap, widget.margin,
                  widget.placement, MediaQuery.devicePixelRatioOf(ctx),
                  beside: widget.beside),
              child: child,
            ),
          );
        }
        // Dentro de la zona de [RetroTipArea]: la caja (y lo que mide el
        // ancho con MediaQuery, p. ej. la ficha comparada) no sale de ahí.
        return Positioned.fromRect(
          rect: area,
          child: MediaQuery(
            data: MediaQuery.of(ctx).copyWith(size: area.size),
            child: CustomSingleChildLayout(
              delegate: _HoverLayout(
                  rect.shift(-area.topLeft),
                  widget.gap,
                  widget.margin,
                  widget.placement,
                  MediaQuery.devicePixelRatioOf(ctx),
                  beside: widget.beside),
              child: child,
            ),
          ),
        );
      },
      // Con el teclado: aparece mientras el foco está en el objetivo (o
      // adentro), como con el mouse (docs/specs/panels.md § "Teclado").
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (f) => f && RetroHoverCard.keyboardNav
            ? _show()
            : _hide(),
        child: MouseRegion(
          onEnter: (e) {
            _overTarget = true;
            _byKeyboard = false;
            _show(at: e.position);
          },
          onExit: (e) {
            _overTarget = false;
            _leave(e.position);
          },
          // Clic izquierdo: fija o suelta; otro botón o un arrastre la
          // esconden.
          child: Listener(
            // Toda el área del objetivo, como su MouseRegion.
            behavior: HitTestBehavior.translucent,
            onPointerDown: (e) {
              if (e.buttons != kPrimaryButton) {
                _downAt = null;
                return _hide();
              }
              _downAt = e.position;
            },
            onPointerMove: (e) {
              final d = _downAt;
              if (d == null || (e.position - d).distance <= kTouchSlop) {
                return;
              }
              _downAt = null;
              if (!_pinned) _hide();
            },
            onPointerUp: (e) {
              if (_downAt == null) return;
              _downAt = null;
              _togglePin();
            },
            onPointerCancel: (_) => _downAt = null,
            child: widget.child,
          ),
        ),
      ),
    );
  }

  double _columnsBound(BuildContext ctx, double room) {
    final screen = MediaQuery.sizeOf(ctx).height -
        2 * widget.margin -
        RetroHoverCard.padding.vertical -
        2 * UiTheme.buttonBorderWidth;
    return screen > room ? screen : room;
  }

  Widget _box(BuildContext ctx) => _boxInner(ctx);

  Widget _boxInner(BuildContext ctx) => widget.frameless
      ? KeyedSubtree(
          key: _boxKey,
          child: DefaultTextStyle(
              style: RetroHoverCard.textStyle,
              child: Builder(builder: widget.builder)))
      : Container(
        key: _boxKey,
        // 380–440 px × texto (ui_reform.md): nunca angosta.
        constraints: BoxConstraints(
            minWidth: DsMetrics.tooltipMinWidthOf(ctx)),
        padding: RetroHoverCard.padding,
        decoration: BoxDecoration(
          color: ProtoColors.bg.withValues(alpha: 0xF5 / 0xFF),
          border: Border.all(
              color: RetroHoverCard.borderColor,
              width: UiTheme.buttonBorderWidth),
          boxShadow: const [
            BoxShadow(
                color: ProtoColors.shadow,
                offset: Offset(0, 4),
                blurRadius: 18),
          ],
        ),
        // El overlay no hereda el estilo de texto del panel.
        child: DefaultTextStyle(
          style: RetroHoverCard.textStyle,
          // La letra nunca se achica: si no entra en el alto máximo, la
          // caja scrollea con la rueda (ui_style.md § "Tooltips cortos").
          child: LayoutBuilder(
            // Cuerpo (scrollea si no entra) + pie fijo: la explicación de
            // la palabra subrayada y la ayuda siempre a la vista, con el
            // ancho del cuerpo (nunca lo ensanchan).
            builder: (context, c) => _TipColumn(
              gap: 4,
              children: [
                RawScrollbar(
                  key: const ValueKey('retro-tip-scroll'),
                  controller: _scroll,
                  thumbVisibility: true,
                  thumbColor: ProtoColors.buttonBorder,
                  thickness: 4,
                  child: SingleChildScrollView(
                    controller: _scroll,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: c.maxWidth),
                      child: RetroTipBounds(
                        // Columnas solo si no entra en la pantalla entera;
                        // si no entra en el lugar de su lado, scrollea.
                        maxHeight: _columnsBound(ctx, c.maxHeight),
                        child: Builder(builder: widget.builder),
                      ),
                    ),
                  ),
                ),
                const RetroTipTermDetail(),
                if (widget.hint == null)
                  const SizedBox.shrink()
                else
                  Text(
                      _pinned
                          ? _tipStrings(ctx).t('ui.inventory.item.tip_pinned')
                          : widget.hint!,
                      key: const ValueKey('retro-tip-hint'),
                      style: RetroHoverCard.textStyle.copyWith(
                          fontSize: RetroType.small * 0.85,
                          color: ProtoColors.dim)),
              ],
            ),
          ),
        ),
      );
}

/// Textos de la caja (ayuda de fijada). Sin `ProviderScope` (widget
/// suelto en un test) usa un contenedor propio.
ProviderContainer? _tipFallback;
Strings _tipStrings(BuildContext context) {
  try {
    return ProviderScope.containerOf(context, listen: false)
        .read(stringsProvider);
  } on StateError {
    return (_tipFallback ??= ProviderContainer()).read(stringsProvider);
  }
}

/// La explicación de la palabra subrayada bajo el mouse
/// ([ProtoTerms.hovered]; item_tip_blocks.md § 1.5). En una caja de tip
/// va en su pie fijo, siempre visible aunque el cuerpo scrollee.
class RetroTipTermDetail extends StatelessWidget {
  const RetroTipTermDetail({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
        valueListenable: ProtoTerms.hovered,
        builder: (context, tip, _) => tip == null || tip.isEmpty
            ? const SizedBox.shrink()
            : Container(
                key: const ValueKey('tip-term-detail'),
                padding: const EdgeInsets.only(top: 4),
                decoration: const BoxDecoration(
                    border:
                        Border(top: BorderSide(color: ProtoColors.dim))),
                child: ProtoText(tip),
              ),
      );
}

/// ¿La caja de tip de arriba está fijada con clic? Las secciones
/// plegables ([RetroTipFold]) solo se abren fijadas.
class RetroTipPinned extends InheritedWidget {
  const RetroTipPinned({super.key, required this.pinned, required super.child});

  final bool pinned;

  /// `null` fuera de una caja de tip.
  static bool? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RetroTipPinned>()?.pinned;

  @override
  bool updateShouldNotify(RetroTipPinned old) => old.pinned != pinned;
}

/// Alto disponible dentro de la caja de un tip (la pantalla menos los
/// márgenes y el padding), para que el contenido se reparta en columnas.
class RetroTipBounds extends InheritedWidget {
  const RetroTipBounds(
      {super.key, required this.maxHeight, required super.child});

  final double maxHeight;

  static double? maxHeightOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RetroTipBounds>()?.maxHeight;

  @override
  bool updateShouldNotify(RetroTipBounds old) => old.maxHeight != maxHeight;
}

/// Texto de un tip (markup, `ProtoMarkup`) de ancho máximo [maxWidth]
/// (ya agrandado por el tamaño del texto). Si no entra en el alto de la
/// pantalla se reparte en columnas, cortando en los `<br>`.
class RetroTipText extends StatelessWidget {
  const RetroTipText(this.markup, {super.key, required this.maxWidth});

  final String markup;
  final double maxWidth;

  /// Separación entre columnas.
  static const columnGap = 16.0;

  /// Línea que abre una sección (`<span class="k">Mods…`): en AMPLIO
  /// lleva un separador arriba.
  static bool startsSection(String line) {
    final t = line.trimLeft();
    return t.startsWith('<span class="k">') || t.startsWith("<span class='k'>");
  }

  @override
  Widget build(BuildContext context) {
    final maxH = RetroTipBounds.maxHeightOf(context);
    if (UiTheme.wide) return _wide(maxH);
    final text = ProtoText(markup);
    if (maxH == null || !maxH.isFinite) {
      return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth), child: text);
    }
    final lines = protoSplitLines(markup);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: Wrap(
        direction: Axis.vertical,
        runSpacing: columnGap,
        children: [
          for (final l in lines)
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: ProtoText(l),
            ),
        ],
      ),
    );
  }
}

extension on RetroTipText {
  /// ESPACIADO AMPLIO (accessibility.md § 8.3): una línea por párrafo con
  /// aire entre medio y un separador antes de cada sección; si no entra
  /// en el alto, en columnas como siempre.
  Widget _wide(double? maxH) {
    final lines = protoSplitLines(markup);
    final children = <Widget>[
      for (var i = 0; i < lines.length; i++) ...[
        if (i > 0 && RetroTipText.startsSection(lines[i]))
          Container(
            key: ValueKey('tip-rule-$i'),
            width: maxWidth,
            height: 1,
            margin: const EdgeInsets.symmetric(vertical: 3),
            color: ProtoColors.panelBorder,
          ),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: ProtoText(lines[i]),
        ),
      ],
    ];
    return ConstrainedBox(
      constraints: BoxConstraints(
          maxHeight: maxH != null && maxH.isFinite ? maxH : double.infinity),
      child: Wrap(
        direction: Axis.vertical,
        spacing: UiTheme.paragraphGap,
        runSpacing: RetroTipText.columnGap,
        children: children,
      ),
    );
  }
}

/// Zona de la pantalla donde se abren los tooltips de los descendientes
/// (v0.9.9): en el INVENTARIO, todo lo que está a la izquierda de
/// ESTADÍSTICAS, para no tapar el panel que se quiere mirar.
/// [bounds] devuelve el rectángulo en coordenadas globales (`null` = sin
/// límite).
class RetroTipArea extends InheritedWidget {
  const RetroTipArea({super.key, required this.bounds, required super.child});

  final Rect? Function() bounds;

  @override
  bool updateShouldNotify(RetroTipArea old) => false;
}

/// Al lado de [target] ([RetroTipPlacement.side]: derecha, si no entra
/// izquierda; [RetroTipPlacement.below]: debajo centrada, si no entra
/// arriba), siempre dentro de la pantalla con [margin].
class _HoverLayout extends SingleChildLayoutDelegate {
  _HoverLayout(this.target, this.gap, this.margin, this.placement, this.dpr,
      {this.beside = false});

  /// Pegada al lado con más lugar, sin tapar nunca [target].
  final bool beside;

  final Rect target;
  final double gap;
  final double margin;
  final RetroTipPlacement placement;

  /// Para caer en px físicos enteros: la fuente pixel se ve nítida solo
  /// si el texto arranca en un píxel entero.
  final double dpr;

  double _px(double v) => (v * dpr).roundToDouble() / dpr;

  /// Lugar mínimo (px lógicos) que tiene que haber debajo para quedarse
  /// debajo aunque arriba haya más (ui_style.md § "Tooltips anclados").
  static const minRoom = 160.0;

  double _roomBelow(Size size) =>
      (size.height - margin - (target.bottom + gap)).clamp(0, double.infinity);
  double _roomAbove(Size size) =>
      (target.top - gap - margin).clamp(0, double.infinity);

  /// Lado vertical elegido solo por la geometría del objetivo (nunca por
  /// el alto de la caja): crecer (▸ Ver más) no la hace saltar.
  bool _goesBelow(Size size) {
    final b = _roomBelow(size);
    return b >= minRoom || b >= _roomAbove(size);
  }

  /// Top of a box beside [target] (v0.49.88): level with the cell, slid
  /// up only as much as the box needs to stay on screen, and never so far
  /// that it stops touching the cell's rows. Before, it was clamped to
  /// half the screen whatever its height: a tooltip for a cell in the
  /// lower half floated away from it.
  double _besideTop(Size size, Size child) {
    final maxY = size.height - margin - child.height;
    var y = target.top.clamp(margin, maxY < margin ? margin : maxY);
    // Still level with the cell (overlap at least its first row).
    if (y > target.bottom) y = target.bottom - child.height;
    return y.clamp(margin, double.infinity).toDouble();
  }

  /// Anclada debajo (o arriba, pegada al objetivo): no se corre; si no
  /// entra, el alto máximo es el lugar de ese lado y la caja scrollea.
  double _vertical(Size size, Size child) => _goesBelow(size)
      ? target.bottom + gap
      : target.top - gap - child.height;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final size = constraints.biggest;
    // Beside the cell: the whole height (it slides up next to the cell
    // when it does not fit below its top; v0.49.88).
    final h = beside || placement == RetroTipPlacement.side
        ? size.height - 2 * margin
        : _goesBelow(size)
            ? _roomBelow(size)
            : _roomAbove(size);
    return BoxConstraints.loose(Size(
      (constraints.maxWidth - 2 * margin).clamp(0, double.infinity),
      h.clamp(0, double.infinity),
    ));
  }

  @override
  Offset getPositionForChild(Size size, Size child) {
    final maxX =
        (size.width - margin - child.width).clamp(margin, double.infinity);
    final maxY =
        (size.height - margin - child.height).clamp(margin, double.infinity);
    double x, y;
    if (beside) {
      final right = target.right + gap;
      final left = target.left - gap - child.width;
      final roomR = size.width - margin - right;
      final roomL = target.left - gap - margin;
      final fitsR = child.width <= roomR, fitsL = child.width <= roomL;
      if (fitsR || fitsL) {
        x = (fitsR && (roomR >= roomL || !fitsL)) ? right : left;
        return Offset(_px(x), _px(_besideTop(size, child)));
      }
      // No entra a ningún costado: debajo o arriba, sin tapar la casilla.
      x = (target.center.dx - child.width / 2).clamp(margin, maxX);
      return Offset(_px(x), _px(_vertical(size, child).clamp(margin, maxY)));
    }
    switch (placement) {
      case RetroTipPlacement.side:
        x = target.right + gap;
        if (x + child.width > size.width - margin) {
          x = target.left - gap - child.width;
        }
        y = _besideTop(size, child);
        if (x < margin) {
          // No entra a ningún costado: debajo (o arriba) de la casilla.
          x = target.center.dx - child.width / 2;
          y = _vertical(size, child);
        }
      case RetroTipPlacement.below:
        x = target.center.dx - child.width / 2;
        y = _vertical(size, child);
    }
    return Offset(_px(x.clamp(margin, maxX)), _px(y.clamp(margin, maxY)));
  }

  @override
  bool shouldRelayout(_HoverLayout old) =>
      old.target != target ||
      old.gap != gap ||
      old.margin != margin ||
      old.placement != placement ||
      old.dpr != dpr ||
      old.beside != beside;
}

/// Sección plegable de un tip (ui_style.md § "Tooltips cortos"): una
/// línea `▸ Título` (`sky`) que se despliega con clic, Enter o Espacio y
/// muestra [body] (markup) debajo; `▼` cuando está abierta. Cerrada por
/// defecto ([initiallyOpen]).
class RetroTipFold extends StatefulWidget {
  const RetroTipFold({
    super.key,
    required this.title,
    required this.body,
    this.maxWidth,
    this.initiallyOpen = false,
    this.titleIsMarkup = false,
  });

  /// [title] ya es markup (sub-plegables de habilidades).
  final bool titleIsMarkup;

  final String title;
  final String body;
  final double? maxWidth;
  final bool initiallyOpen;

  @override
  State<RetroTipFold> createState() => _RetroTipFoldState();
}

class _RetroTipFoldState extends State<RetroTipFold> {
  late bool _open = widget.initiallyOpen;

  /// El cuerpo; las líneas `cabeza\u0001detalle` (`tipSubFold`) van
  /// como sub-plegables.
  Widget _body(double? w) {
    final body = widget.body;
    if (!body.contains('\u0001')) return ProtoText(body);
    final lines = body.split('<br>');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, l) in lines.indexed)
          if (l.contains('\u0001'))
            RetroTipFold(
              key: ValueKey('tip-subfold-${widget.title}-$i'),
              title: l.split('\u0001').first,
              titleIsMarkup: true,
              body: l.split('\u0001').last.replaceAll('\u0002', '<br>'),
              maxWidth: w,
            )
          else
            ProtoText(l),
      ],
    );
  }

  /// Solo se despliega con la caja fijada (clic en el objetivo): sin
  /// fijar, la caja no toma el mouse y queda corta (v0.49.84). Fuera de
  /// una caja (fichas de detalle) se despliega siempre.
  /// Fold marker as an inline sprite (ui-reform part 8).
  static String _fold(bool open) =>
      open ? '<icon id="chevron_down">' : '<icon id="chevron_right">';

  @override
  Widget build(BuildContext context) {
    final pinned = RetroTipPinned.of(context) ?? true;
    return ValueListenableBuilder<bool>(
        valueListenable: RetroHoverCard.altHeld,
        builder: (context, alt, _) =>
            _build(context, pinned && (_open || alt)));
  }

  Widget _build(BuildContext context, bool open) {
    final head = FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => setState(() => _open = !_open)),
      },
      child: GestureDetector(
        key: widget.titleIsMarkup ? null : ValueKey('tip-fold-${widget.title}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _open = !_open),
        child: ProtoText(widget.titleIsMarkup
            ? '${_fold(open)} ${widget.title}'
            : '${_fold(open)} ${protoColor(ProtoColors.sky, protoEsc(widget.title))}'),
      ),
    );
    final w = widget.maxWidth;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        head,
        if (open)
          Padding(
            key: ValueKey('tip-fold-body-${widget.title}'),
            padding: const EdgeInsets.only(left: 12),
            child: w == null
                ? _body(null)
                : ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: w - 12),
                    child: _body(w - 12)),
          ),
      ],
    );
  }
}

/// Resumen + secciones plegables: lo esencial a la vista y el resto en
/// [RetroTipFold] (`(título, markup)`; las vacías no se dibujan).
class RetroTipFolds extends StatefulWidget {
  const RetroTipFolds(
      {super.key,
      required this.summary,
      required this.sections,
      required this.maxWidth});

  final String summary;
  final List<(String, String)> sections;
  final double maxWidth;

  @override
  State<RetroTipFolds> createState() => _RetroTipFoldsState();
}

class _RetroTipFoldsState extends State<RetroTipFolds> {
  @override
  void dispose() {
    // The card closed under the mouse: no explanation left behind.
    ProtoTerms.hovered.value = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inCard = RetroTipPinned.of(context) != null;
    return LayoutBuilder(builder: (context, c) {
      // El texto ocupa todo el ancho interior de la caja (de su mínimo a
      // [maxWidth]); la caja nunca queda más ancha que el texto.
      final w = c.maxWidth.isFinite && c.maxWidth < widget.maxWidth
          ? c.maxWidth
          : widget.maxWidth;
      // In a hover card: at least the card's inner minimum width.
      final floor = inCard
          ? DsMetrics.tooltipMinWidthOf(context) - DsMetrics.tooltipInset
          : c.minWidth;
      final minW = floor < w ? floor : w;
      return ConstrainedBox(
        constraints: BoxConstraints(minWidth: minW, maxWidth: w),
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // `<hr>`: the separator block, a thin rule.
              for (final (i, part)
                  in widget.summary.split('<hr>').indexed) ...[
                if (i > 0)
                  Container(
                      key: ValueKey('tip-rule-$i'),
                      height: 1,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      color: ProtoColors.dim),
                ProtoText(part),
              ],
              for (final (t, b) in widget.sections)
                if (b.isNotEmpty)
                  RetroTipFold(title: t, body: b, maxWidth: w),
              // Underlined word under the mouse: its explanation at the
              // foot (item_tip_blocks.md § 1.5). Inside a hover card it
              // goes in the card's fixed foot instead (always visible).
              if (!inCard)
                const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: RetroTipTermDetail()),
            ],
          ),
        ),
      );
    });
  }
}

/// Cuerpo + pie de una caja de tip: [children] = (cuerpo, explicación,
/// ayuda). El cuerpo toma el ancho (entre el mínimo y el máximo de la
/// caja); el pie va debajo con ese mismo ancho y siempre entra: si falta
/// alto, el que se achica (y scrollea) es el cuerpo.
class _TipColumn extends MultiChildRenderObjectWidget {
  const _TipColumn({required this.gap, required super.children});

  final double gap;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderTipColumn(gap);

  @override
  void updateRenderObject(BuildContext context, _RenderTipColumn r) =>
      r.gap = gap;
}

class _RenderTipColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _HintParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _HintParentData> {
  _RenderTipColumn(this._gap);

  double _gap;
  set gap(double v) {
    if (v == _gap) return;
    _gap = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _HintParentData) {
      child.parentData = _HintParentData();
    }
  }

  @override
  void performLayout() {
    final body = firstChild!;
    final feet = <RenderBox>[];
    for (var c = childAfter(body); c != null; c = childAfter(c)) {
      feet.add(c);
    }
    final maxH = constraints.maxHeight;
    body.layout(
        BoxConstraints(maxWidth: constraints.maxWidth, maxHeight: maxH),
        parentUsesSize: true);
    final w = body.size.width < constraints.minWidth
        ? constraints.minWidth
        : body.size.width;
    var extra = 0.0;
    for (final f in feet) {
      f.layout(BoxConstraints(minWidth: w, maxWidth: w), parentUsesSize: true);
      if (f.size.height > 0) extra += _gap + f.size.height;
    }
    if (maxH.isFinite && body.size.height + extra > maxH) {
      final h = maxH - extra;
      body.layout(
          BoxConstraints(
              minWidth: w, maxWidth: w, maxHeight: h < 0 ? 0 : h),
          parentUsesSize: true);
    }
    var y = 0.0;
    (body.parentData! as _HintParentData).offset = Offset.zero;
    y += body.size.height;
    for (final f in feet) {
      if (f.size.height > 0) y += _gap;
      (f.parentData! as _HintParentData).offset = Offset(0, y);
      y += f.size.height;
    }
    size = constraints.constrain(Size(w, y));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

class _HintParentData extends ContainerBoxParentData<RenderBox> {}
