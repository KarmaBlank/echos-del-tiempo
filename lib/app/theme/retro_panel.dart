import 'package:material_ui/material_ui.dart';

import '../design/ds_tokens.dart';
import 'proto_colors.dart';
import 'ui_theme.dart';

/// Caja `.panel` del prototipo (ver docs/specs/ui_style.md § "Caja"):
/// fondo `#121936` opaco (el prototipo usa alfa `ee`), borde de 3 px `#5b74c9` (dorado
/// `#ffd166` si está seleccionada), esquinas rectas.
class RetroPanel extends StatelessWidget {
  const RetroPanel({
    super.key,
    required this.child,
    this.selected = false,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    this.borderWidth,
    this.density = DsDensity.regular,
    this.edge,
  });

  /// Only this side has the border (a world band: the side toward the
  /// map); `null`: all four.
  final AxisDirection? edge;

  /// [DsDensity.compact]: 2 px border (4 in high contrast) and `xs`
  /// padding, the frame of the world bands (ui_reform.md § 4.1).
  final DsDensity density;

  final Widget child;

  /// Borde dorado: el panel tiene el foco o está seleccionado.
  final bool selected;
  final EdgeInsetsGeometry padding;

  /// Borde propio (gana sobre [selected]).
  final Color? borderColor;
  /// `null`: el del tema (3 px; 4 en ALTO CONTRASTE).
  final double? borderWidth;

  @override
  Widget build(BuildContext context) {
    final compact = density == DsDensity.compact;
    final side = BorderSide(
      color: borderColor ??
          (selected ? ProtoColors.gold : ProtoColors.buttonBorder),
      width: borderWidth ??
          (compact
              ? (UiTheme.kind == InterfaceTheme.highContrast ? 4 : 2)
              : UiTheme.panelBorderWidth),
    );
    final e = edge;
    // A horizontal band keeps its height for the content: air only on
    // the sides.
    final pad = !compact
        ? padding
        : e == AxisDirection.up || e == AxisDirection.down
            ? EdgeInsets.symmetric(horizontal: DsSpace.xs)
            : EdgeInsets.all(DsSpace.xs);
    return Container(
      padding: pad,
      decoration: BoxDecoration(
        // Opaco (v0.5.1): con el alfa `ee` del prototipo se leía el texto
        // del mapa detrás de los menús.
        color: ProtoColors.panel,
        border: switch (e) {
          null => Border.fromBorderSide(side),
          AxisDirection.up => Border(top: side),
          AxisDirection.down => Border(bottom: side),
          AxisDirection.left => Border(left: side),
          AxisDirection.right => Border(right: side),
        },
      ),
      child: child,
    );
  }
}
