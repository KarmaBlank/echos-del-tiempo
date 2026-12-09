import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'ds_sprite_icon.dart';
import 'ds_tokens.dart';

/// UI icons (ui-reform part 8): own 16×16 pixel sprites under `ui:` in
/// `sprite_manifest.yaml` (`ui.icon_<name>.idle`), never emojis or
/// Unicode glyphs.
enum DsIcon {
  attack,
  skill,
  star,
  dual,
  item,
  defend,
  check,
  box,
  help,
  back,
  close,
  caretRight('caret_right'),
  delay,
  up,
  down,
  arrowRight('arrow_right'),
  arrowLeft('arrow_left'),
  chevronDown('chevron_down'),
  chevronRight('chevron_right'),
  heart,
  diamond,
  instant,
  readyDot('ready_dot'),
  attrVit('attr_vit'),
  attrEsp('attr_esp'),
  attrAgi('attr_agi'),
  attrFue('attr_fue'),
  attrDes('attr_des'),
  tradeLegend('trade_legend'),
  tradeVein('trade_vein'),
  tradeEvent('trade_event');

  const DsIcon([this._file]);
  final String? _file;

  /// Manifest key (`icon_<name>`).
  String get key => 'icon_${_file ?? name}';

  /// The icon whose manifest key is [key], or `null`.
  static DsIcon? byKey(String key) {
    for (final i in values) {
      if (i.key == key || i.name == key || i._file == key) return i;
    }
    return null;
  }
}

/// Decoded UI icon sprites, filled once by `GameSprites.load` (like
/// `ItemIconImages`): widgets and painters draw them without `await`.
abstract final class DsIconImages {
  static final _images = <String, ui.Image>{};

  static void put(String key, ui.Image img) => _images[key] = img;
  static ui.Image? of(DsIcon icon) => _images[icon.key];
  static void clear() => _images.clear();

  /// Draws [icon] into [dst] on a canvas (scene, map), pixel-crisp.
  /// `false` if the sprite is not loaded (the caller draws a fallback).
  static bool paint(ui.Canvas c, DsIcon icon, ui.Rect dst,
      {ui.Paint? paint}) {
    final img = of(icon);
    if (img == null) return false;
    c.drawImageRect(
        img,
        ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        dst,
        paint ?? (ui.Paint()..filterQuality = ui.FilterQuality.none));
    return true;
  }
}

/// Atom: a UI icon sprite at an integer scale of its 16 px art.
class DsUiIcon extends StatelessWidget {
  const DsUiIcon(this.icon, {super.key, this.size = DsSizes.iconSm});

  final DsIcon icon;
  final double size;

  /// Inline in text, buttons and menus (v0.49.89; design_system.md §
  /// Íconos): never taller than the cap height of the text it sits by
  /// ([DsSizes.iconInlineRatio] × [fontSize]), in whole multiples of
  /// [DsSizes.iconSm]; small text (tooltips, captions) gets the half
  /// step [DsSizes.iconXs] so the icon never dwarfs the line (v0.49.93).
  /// Every icon next to text sizes itself here: no ad-hoc sizes.
  static double inlineFor(double? fontSize) {
    final k = ((fontSize ?? 16) * DsSizes.iconInlineRatio / DsSizes.iconSm)
        .floor();
    return k < 1 ? DsSizes.iconXs : DsSizes.iconSm * k;
  }

  /// The icon inline in a text run, cap-height sized from [style].
  static InlineSpan span(DsIcon icon, [TextStyle? style]) => WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: DsUiIcon(icon, size: inlineFor(style?.fontSize)),
      );

  @override
  Widget build(BuildContext context) => DsSpriteIcon(
      DsIconImages.of(icon),
      key: ValueKey('ds-icon-${icon.key}'),
      size: size);
}
