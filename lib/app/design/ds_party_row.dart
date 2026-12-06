import 'package:material_ui/material_ui.dart';

import '../theme/proto_colors.dart';
import '../theme/retro_bar.dart';
import '../theme/retro_type.dart';
import 'ds_components.dart';
import 'ds_tokens.dart';

/// Molecule (ui_reform.md § 4.2): one member of the group in the side
/// band. Avatar 16 + name (cut with "…", full name in a tooltip) + level,
/// and a 3 px life bar under it: one text line tall (R11).
/// Knows nothing of the game: it gets the values ready.
class PartyRow extends StatelessWidget {
  const PartyRow({
    super.key,
    required this.name,
    required this.level,
    this.hp = 1,
    this.mp,
    this.avatar,
    this.local = false,
    this.knockedOut = false,
    this.away = false,
    this.badge,
    this.detail,
    this.action,
    this.nameKey,
    this.levelKey,
    this.hpKey,
  });

  /// Base thickness of the bars.
  static const barHeight = 3.0;

  final String name;

  /// Level badge text (`Nv 5`).
  final String level;

  /// Life and mana as 0..1 (`mp == null`: no mana bar).
  final double hp;
  final double? mp;

  /// 16 px portrait (`null`: an empty square).
  final Widget? avatar;

  /// The local player (golden name).
  final bool local;
  final bool knockedOut;

  /// Playing somewhere else: dimmed, with [detail] as where.
  final bool away;

  /// A short status after the level (`+3`, `K.O.`), coloured.
  final (String, Color)? badge;

  /// Tooltip of the whole row (stats, where they are).
  final String? detail;

  /// A compact action at the end (JOIN).
  final Widget? action;

  final Key? nameKey, levelKey, hpKey;

  @override
  Widget build(BuildContext context) {
    final f = RetroType.width(context, 1);
    final av = 16 * f;
    final nameColor = knockedOut
        ? DsColors.danger
        : local
            ? DsColors.reward
            : DsColors.textTitle;
    final nameStyle =
        DsText.detail(nameColor).copyWith(height: RetroType.lineTight);
    Widget row = Row(children: [
      SizedBox.square(
          dimension: av,
          child: avatar ??
              DecoratedBox(
                  decoration: BoxDecoration(
                      color: DsColors.surfaceSunken,
                      border: Border.all(color: DsColors.border)))),
      SizedBox(width: DsSpace.xs),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              Expanded(
                child: KeyedSubtree(
                  key: nameKey,
                  // With a row tooltip the name is in it already.
                  child: detail == null
                      ? DsTruncatedText(name, style: nameStyle)
                      : Text(name,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: nameStyle),
                ),
              ),
              if (badge case (final t, final c))
                Padding(
                  padding: EdgeInsets.only(left: DsSpace.xs / 2),
                  child: Text(t,
                      maxLines: 1,
                      style: DsText.detail(c)
                          .copyWith(height: RetroType.lineTight)),
                ),
              Flexible(
                child: Padding(
                  padding: EdgeInsets.only(left: DsSpace.xs / 2),
                  child: Text(level,
                      key: levelKey,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.clip,
                      style: DsText.detail(DsColors.textSecondary)
                          .copyWith(height: RetroType.lineTight)),
                ),
              )
            ]),
            if (!away)
              RetroBar(
                  key: hpKey,
                  value: hp,
                  max: 1,
                  height: barHeight * f,
                  color: ProtoColors.hp),
            if (!away && mp != null)
              RetroBar(
                  value: mp!,
                  max: 1,
                  height: barHeight * f,
                  color: ProtoColors.mp),
          ],
        ),
      ),
      if (action case final a?) ...[
        SizedBox(width: DsSpace.xs),
        // Bounded (Flexible) so it scales down instead of overflowing.
        Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: a)),
      ],
    ]);
    if (away) row = Opacity(opacity: 0.6, child: row);
    final d = detail;
    return d == null || d.isEmpty ? row : row.tip(d);
  }
}
