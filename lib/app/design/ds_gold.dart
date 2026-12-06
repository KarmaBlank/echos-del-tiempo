import 'package:material_ui/material_ui.dart';

import '../theme/proto_markup.dart' show kSymbolIcons, symbolSpans;
import '../theme/retro_text.dart';
import '../widgets/pixel_icon.dart';
import 'ds_tokens.dart';

/// Átomo: monto de oro (design_system.md § 6, DsGold). Moneda pixel a la
/// izquierda del número, en el color de recompensa; rojo si no alcanza.
/// El arte es el sprite `ui.icono_oro` del manifest (procedural 8×8).
class DsGold extends StatelessWidget {
  const DsGold(this.amount,
      {super.key, this.affordable = true, this.style, this.iconSize});

  /// Id del sprite en `sprite_manifest.yaml` (sección `ui`).
  static const spriteId = 'ui.icono_oro.idle';

  /// Key de la moneda (tests).
  static const coinKey = ValueKey('ds-gold-coin');

  final int amount;
  final bool affordable;

  /// Estilo del número (por defecto Cuerpo).
  final TextStyle? style;
  final double? iconSize;

  @override
  Widget build(BuildContext context) {
    final st = style ?? DsText.body(affordable ? null : DsColors.danger);
    return Text.rich(
      TextSpan(children: [
        DsGoldText.coinSpan(st, iconSize),
        TextSpan(text: '$amount'),
      ]),
      maxLines: 1,
      style: st,
    );
  }
}

/// Molécula: texto donde cada `₵N` se dibuja como [DsGold] (moneda + N).
/// El resto pasa por `retroText` como cualquier texto de la UI; `**…**`
/// marca KEY INFO ([DsText.key]).
class DsGoldText extends StatelessWidget {
  const DsGoldText(this.text,
      {super.key, this.style, this.maxLines, this.textAlign, this.overflow});

  /// Plain [Text] when [s] has no `₵`, [DsGoldText] otherwise: any label
  /// that may carry a gold amount goes through here.
  static Widget auto(String s,
          {Key? key,
          TextStyle? style,
          int? maxLines,
          TextOverflow? overflow,
          TextAlign? textAlign}) =>
      hasRich(s)
          ? DsGoldText(s,
              key: key,
              style: style,
              maxLines: maxLines,
              overflow: overflow,
              textAlign: textAlign)
          : Text(s,
              key: key,
              style: style,
              maxLines: maxLines,
              overflow: overflow,
              textAlign: textAlign);

  final String text;
  final TextOverflow? overflow;
  final TextStyle? style;
  final int? maxLines;
  final TextAlign? textAlign;

  /// El texto tiene un monto de oro.
  static bool hasGold(String s) => s.contains('₵');

  /// Needs [DsGoldText]: gold or a symbol drawn as a sprite icon
  /// (`★ ▲ ▼ → ←`..., ui-reform part 8).
  static bool hasRich(String s) =>
      hasGold(s) || kSymbolIcons.keys.any(s.contains);

  /// La moneda como `WidgetSpan`, del alto de la fuente de [st].
  static InlineSpan coinSpan(TextStyle? st, [double? size]) {
    final fs = st?.fontSize ?? 11;
    // Integer scale of the 8 px `icono_oro` art (ui-reform part 8).
    final sz = size ?? 8.0 * (fs / 8).round().clamp(1, 8);
    return WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Padding(
        padding: EdgeInsets.only(right: DsSpace.xs / 2),
        child: SizedBox.square(
          dimension: sz < 8 ? 8 : sz,
          child: Center(
              child: PixelIcon(PixelIconKind.coin,
                  key: DsGold.coinKey,
                  size: sz < 8 ? 8 : sz,
                  color: DsColors.reward)),
        ),
      ),
    );
  }

  /// Spans de [s]: cada `₵` es una moneda; lo demás, texto.
  static List<InlineSpan> spans(String s, TextStyle? st) {
    final parts = s.split('₵');
    return [
      for (var i = 0; i < parts.length; i++) ...[
        if (i > 0) coinSpan(st),
        ...keySpans(parts[i], st),
      ],
    ];
  }

  /// [s] with each `**…**` run in the KEY INFO colour
  /// (design_system.md § 3.4); the rest plain.
  static List<InlineSpan> keySpans(String s, [TextStyle? st]) {
    if (s.isEmpty) return const [];
    final runs = s.split('**');
    // Unbalanced `**`: plain text, nothing eaten.
    if (runs.length.isEven) {
      return [TextSpan(children: symbolSpans(retroText(s), st))];
    }
    return [
      for (var j = 0; j < runs.length; j++)
        if (runs[j].isNotEmpty)
          TextSpan(
              children: symbolSpans(retroText(runs[j]), st),
              style: j.isOdd ? const TextStyle(color: DsColors.textKey) : null),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final st = style ?? DefaultTextStyle.of(context).style;
    return Text.rich(TextSpan(children: spans(text, st)),
        style: style,
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign);
  }
}
