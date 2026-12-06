import 'package:material_ui/material_ui.dart';

import '../design/ds_tokens.dart';
import 'proto_colors.dart';
import 'retro_type.dart';
import 'ui_theme.dart';

export 'retro_type.dart';

/// Constantes de conveniencia para el chrome neutro, con los valores del
/// prototipo (docs/specs/ui_style.md § "Paleta"). No es una regla: donde
/// el prototipo usa otro color se usa [ProtoColors].
abstract final class RetroPalette {
  static const night = ProtoColors.bg;
  static const panel = ProtoColors.panel;
  static const panelDark = ProtoColors.input;
  static const ink = ProtoColors.ink;
  static const muted = ProtoColors.dim;
  static const gold = ProtoColors.gold;
  static const red = ProtoColors.red;
  static const green = ProtoColors.green;
}

/// Tema global pixel art con los estilos del prototipo: fuente pixel,
/// esquinas rectas, botones `#22305a`/`#5b74c9`, sin sombras ni ripples.
abstract final class RetroTheme {
  /// Press Start 2P (`pubspec.yaml`, bloque `fonts:`): la de las
  /// etiquetas pintadas en los lienzos (mundo, escena). La de títulos y
  /// botones de la UI es [RetroType.titleFamily] (puede ser la de lectura).
  static const fontFamily = RetroType.pixelFamily;

  /// Borde de `.panel` (3 px en el prototipo).
  static const borderWidth = 3.0;
  static const thinBorderWidth = 2.0;

  static const _square = RoundedRectangleBorder();

  /// Shape of a button: dashed border when disabled in high contrast
  /// (ui_reform.md, disabled buttons), square otherwise.
  static OutlinedBorder buttonShape(Set<WidgetState> s) =>
      s.contains(WidgetState.disabled) &&
              UiTheme.kind == InterfaceTheme.highContrast
          ? const DashedRectBorder()
          : _square;

  /// Disabled grey of the active theme (fixed, not an alpha).
  static Color get disabledGrey => DsColors.textDisabled;

  /// Aire mínimo entre el borde de un botón y su texto (ui_style.md §
  /// "Padding de botones", v0.9.7): 8 px **libres**, sin contar el borde.
  static const minButtonInset = 8.0;

  /// Padding de un botón con [inset] px libres entre el borde (que
  /// Material pinta encima del padding) y el contenido; nunca menos de
  /// [minButtonInset].
  static EdgeInsets buttonPadding(double inset) => EdgeInsets.all(
      (inset < minButtonInset ? minButtonInset : inset) +
          UiTheme.buttonBorderWidth);

  /// Botón compacto para paneles y HUD (docs/specs/ui_style.md §
  /// "Botón compacto"): texto [RetroType.small], padding de 8 px y borde
  /// de 2 px.
  /// Hereda colores y estados del tema; se pasa como `style:`.
  static ButtonStyle compactButton() => ButtonStyle(
        // Cambio de color instantáneo (sin la animación de Material).
        animationDuration: Duration.zero,
        padding: WidgetStatePropertyAll(buttonPadding(8)),
        // Densidad fija: en escritorio Flutter usa la compacta por
        // defecto y le restaba 8 px al padding (v0.10.1).
        visualDensity: VisualDensity.standard,
        minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: WidgetStatePropertyAll(
          RetroType.titleStyle(RetroType.label),
        ),
      );

  static ThemeData build() {
    const scheme = ColorScheme.dark(
      primary: RetroPalette.gold,
      onPrimary: RetroPalette.night,
      secondary: RetroPalette.green,
      onSecondary: RetroPalette.night,
      error: RetroPalette.red,
      onError: RetroPalette.ink,
      surface: RetroPalette.panel,
      onSurface: RetroPalette.ink,
      outline: RetroPalette.ink,
    );

    final buttonStyle = ButtonStyle(
      // Sin transiciones: el feedback es el cambio instantáneo.
      animationDuration: Duration.zero,
      elevation: const WidgetStatePropertyAll(0),
      shape: WidgetStateProperty.resolveWith<OutlinedBorder>(buttonShape),
      padding: WidgetStatePropertyAll(buttonPadding(14)),
      // Ídem botón compacto: sin densidad compacta de escritorio.
      visualDensity: VisualDensity.standard,
      splashFactory: NoSplash.splashFactory,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      textStyle: WidgetStatePropertyAll(
        RetroType.titleStyle(RetroType.title),
      ),
      // `button` / `button:hover` / `button:disabled` del prototipo.
      backgroundColor: WidgetStateProperty.resolveWith(
        // Desactivado: sin fondo ni borde (ui_style.md § "Toda acción se
        // ve como botón").
        (s) => s.contains(WidgetState.disabled)
            ? Colors.transparent
            : s.contains(WidgetState.hovered) ||
                    s.contains(WidgetState.focused) ||
                    s.contains(WidgetState.pressed)
                ? ProtoColors.buttonHover
                : ProtoColors.button,
      ),
      foregroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.disabled)
            ? (UiTheme.kind == InterfaceTheme.highContrast
                ? disabledGrey
                : ProtoColors.dim)
            : ProtoColors.white,
      ),
      side: WidgetStateProperty.resolveWith(
        (s) => BorderSide(
          // 3 px en ALTO CONTRASTE (accessibility.md § 8.1).
          width: UiTheme.buttonBorderWidth,
          // Desactivado: sin borde; en ALTO CONTRASTE, gris punteado.
          color: s.contains(WidgetState.disabled)
              ? (UiTheme.kind == InterfaceTheme.highContrast
                  ? disabledGrey
                  : Colors.transparent)
              // Foco de teclado: el mismo dorado del aro de los menús
              // (`FocusRing`, lib/app/widgets/menu_focus.dart).
              : s.contains(WidgetState.focused)
                  ? ProtoColors.gold
                  : s.contains(WidgetState.hovered)
                      ? ProtoColors.buttonHoverBorder
                      : ProtoColors.buttonBorder,
        ),
      ),
    );

    // Interlineado de los títulos (Press Start 1.5; menos con "Títulos con
    // la fuente de lectura").
    final tl = RetroType.titleLine;
    final theme = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: RetroType.titleFamily,
      fontFamilyFallback:
          RetroType.titlesInReading ? RetroType.bodyFallback : null,
      scaffoldBackgroundColor: RetroPalette.night,
      splashFactory: NoSplash.splashFactory,
      // Escala tipográfica: docs/specs/ui_style.md § "Tipografía".
      textTheme: TextTheme(
        displayLarge: TextStyle(fontSize: RetroType.display, height: tl),
        headlineMedium: TextStyle(fontSize: RetroType.heading, height: tl),
        titleMedium: TextStyle(fontSize: RetroType.title, height: tl),
        bodyLarge: TextStyle(fontSize: RetroType.title, height: tl),
        bodyMedium: TextStyle(fontSize: RetroType.title, height: tl),
        // Texto de lectura: VT323 (RetroType.bodyFamily).
        bodySmall: RetroType.smallStyle,
        labelLarge: TextStyle(fontSize: RetroType.title, height: tl),
        labelSmall: RetroType.smallStyle,
      ).apply(
        bodyColor: RetroPalette.ink,
        displayColor: RetroPalette.ink,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(style: buttonStyle),
      filledButtonTheme: FilledButtonThemeData(style: buttonStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(style: buttonStyle),
      textButtonTheme: TextButtonThemeData(style: buttonStyle),
      cardTheme: const CardThemeData(
        elevation: 0,
        color: RetroPalette.panel,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: ProtoColors.buttonBorder, width: borderWidth),
        ),
      ),
      dialogTheme: const DialogThemeData(
        elevation: 0,
        backgroundColor: RetroPalette.panel,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: ProtoColors.buttonBorder, width: borderWidth),
        ),
      ),
      // Regla pixel (design_system.md § Principios): ninguna forma
      // redondeada en la UI; todo lo que Material redondea por defecto
      // pasa a esquinas rectas.
      scrollbarTheme: const ScrollbarThemeData(radius: Radius.zero),
      checkboxTheme: const CheckboxThemeData(shape: _square),
      chipTheme: const ChipThemeData(shape: _square),
      // Mismo aspecto que el `#tip` (RetroHoverCard): sin `textStyle`
      // Material usa texto negro en tema oscuro y el `Tooltip` estándar
      // salía como una franja negra vacía (fix v0.19.1).
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: ProtoColors.bg,
          border: Border.all(color: ProtoColors.gold, width: 2),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        textStyle: TextStyle(
            fontFamily: RetroType.bodyFamily,
            letterSpacing: RetroType.letterSpacing,
            fontFamilyFallback: RetroType.bodyFallback,
            fontSize: RetroType.small,
            height: RetroType.line,
            color: ProtoColors.ink),
        // Regla global de tooltips (v0.20.1): ancho máximo siempre.
        constraints: const BoxConstraints(maxWidth: 720),
        preferBelow: true,
        verticalOffset: 14,
      ),
      snackBarTheme: const SnackBarThemeData(shape: _square),
      popupMenuTheme: const PopupMenuThemeData(shape: _square),
      menuTheme: const MenuThemeData(
          style: MenuStyle(shape: WidgetStatePropertyAll(_square))),
      bottomSheetTheme: const BottomSheetThemeData(shape: _square),
      floatingActionButtonTheme:
          const FloatingActionButtonThemeData(shape: _square),
      iconButtonTheme: const IconButtonThemeData(
          style: ButtonStyle(shape: WidgetStatePropertyAll(_square))),
      segmentedButtonTheme: const SegmentedButtonThemeData(
          style: ButtonStyle(shape: WidgetStatePropertyAll(_square))),
      navigationRailTheme:
          const NavigationRailThemeData(indicatorShape: _square),
      navigationBarTheme:
          const NavigationBarThemeData(indicatorShape: _square),
      tabBarTheme: const TabBarThemeData(
          splashBorderRadius: BorderRadius.zero),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(borderRadius: BorderRadius.zero),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: ProtoColors.input,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(
              color: ProtoColors.inputBorder, width: thinBorderWidth),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(
              color: ProtoColors.inputBorder, width: thinBorderWidth),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide:
              BorderSide(color: RetroPalette.gold, width: thinBorderWidth),
        ),
      ),
    );
    // `fontFamily` de ThemeData pisa la familia de todo el textTheme: el
    // texto de lectura vuelve a VT323 después.
    final t = theme.textTheme;
    TextStyle body(TextStyle? s) => s!.copyWith(
        fontFamily: RetroType.bodyFamily,
        fontFamilyFallback: const [RetroType.pixelFamily],
        letterSpacing: RetroType.letterSpacing);
    return theme.copyWith(
      textTheme: t.copyWith(
          bodySmall: body(t.bodySmall), labelSmall: body(t.labelSmall)),
    );
  }
}

/// Square border drawn in dashes: the disabled-button variant of the
/// button atom in high contrast (ui_reform.md; mockup
/// `docs/preview/ui_reform/ui_deshabilitado_alto_contraste.html`).
class DashedRectBorder extends OutlinedBorder {
  const DashedRectBorder({super.side, this.dash = 4, this.gap = 3});

  final double dash;
  final double gap;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.strokeInset);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect.deflate(side.strokeInset));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width <= 0) return;
    final r = rect.deflate(side.width / 2);
    final p = Paint()
      ..color = side.color
      ..strokeWidth = side.width
      ..style = PaintingStyle.stroke;
    void line(Offset a, Offset b) {
      final len = (b - a).distance;
      if (len <= 0) return;
      final dir = (b - a) / len;
      for (var t = 0.0; t < len; t += dash + gap) {
        final end = t + dash < len ? t + dash : len;
        canvas.drawLine(a + dir * t, a + dir * end, p);
      }
    }

    line(r.topLeft, r.topRight);
    line(r.topRight, r.bottomRight);
    line(r.bottomRight, r.bottomLeft);
    line(r.bottomLeft, r.topLeft);
  }

  @override
  ShapeBorder scale(double t) =>
      DashedRectBorder(side: side.scale(t), dash: dash * t, gap: gap * t);

  @override
  DashedRectBorder copyWith({BorderSide? side}) =>
      DashedRectBorder(side: side ?? this.side, dash: dash, gap: gap);

  @override
  bool operator ==(Object other) =>
      other is DashedRectBorder &&
      other.side == side &&
      other.dash == dash &&
      other.gap == gap;

  @override
  int get hashCode => Object.hash(side, dash, gap);
}
