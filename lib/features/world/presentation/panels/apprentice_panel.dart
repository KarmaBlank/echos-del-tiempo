import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../game_engine/data/biomes_catalog.dart';
import '../../../../game_engine/models/apprentice.dart';
import '../../../../game_engine/rules/apprentice_help_rules.dart';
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
    final n = biomeNpc(npc);
    final neighbour = n?.name ?? npc;
    if (c.talkResearch && n != null) return _research(context, n);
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
            text: _text(context, npc, neighbour),
            skipLabel: context.t('ui.town.npc.skip'),
            onCancel: c.closePanel,
            choices: [
              if (c.apprenticeGiftReady(npc))
                DsChoice(context.t('ui.town.apprentice.gift.take'),
                    key: const ValueKey('apprentice-gift'), onSelected: () {
                  c.takeApprenticeGift(npc);
                  c.closePanel();
                }),
              // The neighbour is away: its shop through the apprentice
              // (apprentices.md § 9).
              if (c.neighbourAway(npc))
                DsChoice(
                    context.t('ui.town.apprentice.away.shop',
                        {'neighbour': neighbour}),
                    key: const ValueKey('apprentice-away-shop'),
                    onSelected: () => c.openAwayShop(npc)),
              DsChoice(context.t('ui.endgame.hint.close'),
                  key: const ValueKey('apprentice-close'),
                  onSelected: c.closePanel),
            ],
          ),
        ),
      ),
    );
  }

  /// The researching neighbour in its biome camp asks to be walked back
  /// home (apprentices.md § 9).
  Widget _research(BuildContext context, BiomeNpcDef n) {
    final c = controller;
    final left = c.researchDaysLeft(n.id) ?? 1;
    return Align(
      key: const ValueKey('panel-apprentice-research'),
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.all(DsSpace.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: DsDialogueBox(
            portrait: LifeIcon(n.sprite, LifeIconKind.herramienta,
                size: DsDialogueBox.portraitSize),
            name: n.name,
            text: context.t('ui.town.apprentice.research.line', {'n': '$left'}),
            skipLabel: context.t('ui.town.npc.skip'),
            onCancel: c.closePanel,
            choices: [
              DsChoice(context.t('ui.town.apprentice.research.go'),
                  key: const ValueKey('apprentice-rescue'), onSelected: () {
                c.rescueNeighbour(n.id);
                c.closePanel();
              }),
              DsChoice(context.t('ui.endgame.hint.close'),
                  key: const ValueKey('apprentice-research-close'),
                  onSelected: c.closePanel),
            ],
          ),
        ),
      ),
    );
  }

  /// The line of the day: Velda's apprentice tells a rumour, Oren's
  /// foretells tomorrow, Ilda's tells about the potion
  /// (apprentices.md § 7); otherwise the usual line.
  String _text(BuildContext context, String npc, String neighbour) {
    final c = controller;
    if (c.apprenticeRumorKey(npc) case final k?) return context.t(k);
    if (c.apprenticeForecast(npc) case final f?) return f;
    if (c.apprenticeGiftReady(npc)) {
      return context.t('ui.town.apprentice.gift.ready');
    }
    // Phase 2b (apprentices.md § 8).
    if (c.apprenticeFusionIn(npc) case final n?) {
      return n == 0
          ? context.t('ui.town.apprentice.fusion.ready')
          : context.t('ui.town.apprentice.fusion.wait',
              {'n': '$n', 'neighbour': neighbour});
    }
    if (npc == ApprenticeHelpRules.kael && c.dummyAt != null) {
      // Today's drill (apprentices.md § 10).
      if (c.apprenticeDrill(npc) case final k?) {
        if (c.drillDone) return context.t('ui.town.apprentice.drill.done');
        return k == DrillKind.hits
            ? context.t('ui.town.apprentice.drill.hits', {
                'n': '${ApprenticeHelpRules.drillHits}',
                'done': '${c.drillProgress}',
                'neighbour': neighbour,
              })
            : context.t('ui.town.apprentice.drill.crit', {'neighbour': neighbour});
      }
      return context.t('ui.town.apprentice.dummy.line', {'neighbour': neighbour});
    }
    if (npc == ApprenticeHelpRules.ilda) {
      return context.t('ui.town.apprentice.seeds', {'neighbour': neighbour});
    }
    // The neighbour is away (apprentices.md § 9).
    if (c.town.apprentices[npc]?.neighbour case final st? when st.away) {
      final biome = biomeDef(biomeNpc(npc)?.biome)?.name ?? '';
      return context.t(
          st == NeighbourStatus.lost
              ? 'ui.town.apprentice.away.lost'
              : 'ui.town.apprentice.away.researching',
          {'neighbour': neighbour, 'biome': biome});
    }
    return context.t(c.apprenticeLineKey(npc), {'neighbour': neighbour});
  }
}
