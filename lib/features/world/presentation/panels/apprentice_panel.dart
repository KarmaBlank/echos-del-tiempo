import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../game_engine/data/biomes_catalog.dart';
import '../../../../game_engine/rules/apprentice_rules.dart';
import '../session_controller.dart';
import '../world_strings.dart';
import 'life_icon.dart';

/// A neighbour's apprentice dialogue box (apprentices.md § 2): name, who
/// they learn from, the line of the day and a close option.
class ApprenticePanel extends StatelessWidget {
  const ApprenticePanel({super.key, required this.controller});

  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final npc = c.talkApprenticeNpc;
    final a = npc == null ? null : c.town.apprentices[npc];
    if (npc == null || a == null) return const SizedBox.shrink();
    final neighbour = biomeNpc(npc)?.name ?? npc;
    return Align(
      key: const ValueKey('panel-apprentice'),
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.all(DsSpace.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: DsDialogueBox(
            portrait: LifeIcon(
                ApprenticeRules.sprite(npc), LifeIconKind.herramienta,
                size: DsDialogueBox.portraitSize),
            name: context.t(
                'ui.town.apprentice.title', {'name': a.name, 'neighbour': neighbour}),
            text: context.t(c.apprenticeLineKey(npc), {'neighbour': neighbour}),
            skipLabel: context.t('ui.town.npc.skip'),
            onCancel: c.closePanel,
            choices: [
              DsChoice(context.t('ui.endgame.hint.close'),
                  key: const ValueKey('apprentice-close'),
                  onSelected: c.closePanel),
            ],
          ),
        ),
      ),
    );
  }
}
