import 'package:material_ui/material_ui.dart';

import '../theme/proto_colors.dart';
import '../theme/retro_text.dart';
import 'ds_tokens.dart';

/// Template: a full-screen ceremony plate (docs/specs/ending.md § 6):
/// scrim over the game, a centred dark plate with an optional [kicker]
/// line, a [title], a free [body] and a row of [actions]. Visual only:
/// who uses it decides what the buttons do.
class DsCeremonyTemplate extends StatelessWidget {
  const DsCeremonyTemplate({
    super.key,
    required this.title,
    required this.body,
    this.kicker,
    this.actions = const [],
    this.color,
    this.maxWidth = 1040,
    this.scrim = 0.8,
  });

  final String title;
  final String? kicker;
  final Widget body;
  final List<Widget> actions;

  /// Border and title colour (default: the reward gold).
  final Color? color;
  final double maxWidth;

  /// Alpha of the scrim over the game.
  final double scrim;

  @override
  Widget build(BuildContext context) {
    final c = color ?? DsColors.reward;
    return ColoredBox(
      color: ProtoColors.scrim(scrim),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Container(
            decoration: BoxDecoration(
              color: DsColors.background,
              border: Border.all(color: c, width: 2),
            ),
            padding: EdgeInsets.all(DsSpace.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (kicker != null) ...[
                  Text(retroText(kicker!),
                      textAlign: TextAlign.center,
                      style: DsText.subtitle()),
                  SizedBox(height: DsSpace.sm),
                ],
                Text(retroText(title),
                    textAlign: TextAlign.center, style: DsText.title(c)),
                SizedBox(height: DsSpace.md),
                Flexible(child: body),
                if (actions.isNotEmpty) ...[
                  SizedBox(height: DsSpace.md),
                  Wrap(
                      spacing: DsSpace.sm,
                      runSpacing: DsSpace.sm,
                      alignment: WrapAlignment.center,
                      children: actions),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
