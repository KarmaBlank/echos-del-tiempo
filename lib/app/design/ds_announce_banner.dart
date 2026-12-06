import 'package:material_ui/material_ui.dart';

import 'ds_tokens.dart';

/// Big announcement plate (ui-reform part 7): opaque dark plate, 1 px
/// border and text in the colour of a role. One component for the
/// battle opening word, the level-up notice and the trade event
/// announcement (design_system.md; trade_events.md § 17).
class DsAnnounceBanner extends StatelessWidget {
  const DsAnnounceBanner({
    super.key,
    required this.title,
    required this.color,
    this.leading,
    this.body,
    this.actions = const [],
    this.display = false,
  });

  final String title;

  /// The role colour of the border and the title.
  final Color color;

  /// An icon left of the title (a manifest sprite, never an emoji).
  final Widget? leading;

  /// A line under the title, in the body role.
  final String? body;

  /// Buttons under the body (`DsButton`s).
  final List<Widget> actions;

  /// Display size title (the battle opening word).
  final bool display;

  @override
  Widget build(BuildContext context) {
    final head = Text(title,
        style: display ? DsText.display(color) : DsText.title(color));
    return Container(
      decoration: BoxDecoration(
        color: DsColors.background,
        border: Border.all(color: color, width: 1),
      ),
      padding:
          EdgeInsets.symmetric(vertical: DsSpace.sm, horizontal: DsSpace.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading == null)
            head
          else
            Row(mainAxisSize: MainAxisSize.min, children: [
              leading!,
              SizedBox(width: DsSpace.sm),
              Flexible(child: head),
            ]),
          if (body != null) ...[
            SizedBox(height: DsSpace.sm),
            Text(body!,
                textAlign: TextAlign.center,
                style: DsText.body(DsColors.textPrimary)),
          ],
          if (actions.isNotEmpty) ...[
            SizedBox(height: DsSpace.sm),
            Wrap(spacing: DsSpace.sm, children: actions),
          ],
        ],
      ),
    );
  }
}
