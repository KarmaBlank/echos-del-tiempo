import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../app/theme/panel_frame.dart';
import '../../../../game_engine/models/world_save.dart';
import '../../../../game_engine/rules/town_mood_rules.dart';
import '../../../../game_engine/rules/renown_rules.dart';
import '../session_controller.dart';
import '../session_view.dart';
import '../world_strings.dart';

/// FUENTE RÚNICA (town_editor.md § 1, farming.md § 8): panel chico con
/// acciones grandes, una línea cada una: EDITAR PUEBLO, CONTRATAR
/// GRANJERO / PESCADOR (elegir la huerta o el lago en el mapa) y el
/// TABLERO DE ENCARGOS. Bloqueada = gris con el motivo en su línea y en
/// el tooltip (oficio y nivel actual al contratar, § 1.6).
class FountainPanel extends StatefulWidget {
  const FountainPanel({super.key, required this.view, required this.controller});

  final SessionView view;
  final SessionController controller;

  @override
  State<FountainPanel> createState() => _FountainPanelState();
}

/// Four actions in a 2×2 grid (ux_journey.md § 4, decision 8): EDITAR
/// PUEBLO · CASAS Y HABITANTES · CONTRATAR · VIAJE. TABLÓN (its own
/// object) and ENCARGOS (= DIARIO) left. CONTRATAR swaps the grid for the
/// three hires.
class _FountainPanelState extends State<FountainPanel> {
  var _hire = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final editWhy = c.cannotEditTown;
    final farmWhy = c.cannotPickHire(BuildKind.huerta);
    final fishWhy = c.cannotPickHire(BuildKind.lago);
    final ranchWhy = c.cannotPickHire(BuildKind.gallinero);
    final actions = _hire
        ? [
            ('fountain-hire-farmer', context.t('ui.town.fountain.hire_farmer'),
                context.t('ui.town.fountain.hire_farmer_line'), farmWhy,
                () => c.enterHirePick(BuildKind.huerta)),
            ('fountain-hire-fisher', context.t('ui.town.fountain.hire_fisher'),
                context.t('ui.town.fountain.hire_fisher_line'), fishWhy,
                () => c.enterHirePick(BuildKind.lago)),
            // Ranch helper (animals.md § 6).
            ('fountain-hire-rancher',
                context.t('ui.town.fountain.hire_rancher'),
                context.t('ui.town.fountain.hire_rancher_line'), ranchWhy,
                () => c.enterHirePick(BuildKind.gallinero)),
            ('fountain-hire-back', context.t('ui.town.fountain.back'),
                context.t('ui.town.fountain.back_line'), null,
                () => setState(() => _hire = false)),
          ]
        : [
            ('fountain-edit-btn', context.t('ui.town.fountain.edit'),
                context.t('ui.town.fountain.edit_line'), editWhy,
                c.enterTownEdit),
            // Houses and who lives in them (town_editor.md § 1.1–1.2).
            ('fountain-houses', context.t('ui.town.fountain.houses'),
                context.t('ui.town.fountain.houses_line'), null,
                () => c.openPanel(WorldPanel.houses)),
            ('fountain-hire', context.t('ui.town.fountain.hire'),
                context.t('ui.town.fountain.hire_line'), null,
                () => setState(() => _hire = true)),
            // Mapa de viaje (overworld_biomes.md § 1).
            ('fountain-travel', context.t('ui.town.fountain.travel'),
                context.t('ui.town.fountain.travel_line'), null,
                () => c.openPanel(WorldPanel.travel)),
          ];
    final town = c.town;
    return PanelFrame(
      key: const ValueKey('panel-fountain'),
      title: context.t('ui.town.fountain.title'),
      width: 780,
      onClose: c.closePanel,
      actions: [
        PanelButton(context.t('ui.town.fountain.close'),
            key: const ValueKey('fountain-close'), onPressed: c.closePanel),
      ],
      child: LayoutBuilder(builder: (context, box) {
        final w = (box.maxWidth - DsSpace.sm) / 2;
        return Wrap(
          spacing: DsSpace.sm,
          runSpacing: DsSpace.sm,
          children: [
            SizedBox(
              width: box.maxWidth,
              child: _TownTier(town: town),
            ),
            for (final (key, label, line, why, go) in actions)
              SizedBox(
                width: w,
                child: DsButton(label,
                    key: ValueKey(key),
                    kind: DsButtonKind.primary,
                    details: [why ?? line],
                    // Locked: grey with the exact reason and the current
                    // progress in its tooltip (town_editor.md § 1.6).
                    tooltip: why,
                    onPressed: why == null ? () => go() : null),
              ),
          ],
        );
      }),
    );
  }
}

/// Town tier and renown (renown_town_growth.md § 5.1): a line and a bar
/// toward the next town tier (molecule).
class _TownTier extends StatelessWidget {
  const _TownTier({required this.town});
  final TownState town;

  @override
  Widget build(BuildContext context) {
    final fame = RenownRules.score(town);
    final rt = RenownRules.tier(town);
    final tt = RenownRules.townTier(town);
    final next = tt.next;
    return Column(
      key: const ValueKey('fountain-town-tier'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
            context.t('ui.town.renown.summary', {
              'town': tt.tier?.name.text ?? '',
              'tier': rt.tier?.name.text ?? '',
              'n': rt.next == null ? '$fame' : '$fame/${rt.next!.min}',
            }),
            softWrap: true,
            style: DsText.body()),
        // Town mood (town_mood.md § 5): it holds the next tier.
        Text(
            context.t('ui.town.mood.town', {
              'level': context.t(TownMoodRules.levelKey(
                  TownMoodRules.levelOf(TownMoodRules.townMood(town))))
            }),
            key: const ValueKey('fountain-town-mood'),
            style: DsText.detail()),
        if (TownMoodRules.held(town))
          Text(context.t('ui.town.mood.held'),
              key: const ValueKey('fountain-town-held'),
              softWrap: true,
              style: DsText.detail(DsColors.danger)),
        SizedBox(height: DsSpace.xs),
        Wrap(
          spacing: DsSpace.sm,
          runSpacing: DsSpace.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DsPercent((tt.fraction * 100).floor(),
                key: const ValueKey('fountain-town-bar'),
                label: context.t('ui.town.renown.bar'),
                barWidth: 160),
            Text(
                next == null
                    ? context.t('ui.town.renown.max')
                    : context.t('ui.town.renown.next', {'name': next.name.text}),
                softWrap: true,
                style: DsText.detail(DsColors.textSecondary)),
          ],
        ),
      ],
    );
  }
}
