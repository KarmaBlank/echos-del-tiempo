import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../achievements/presentation/achievements_view.dart';
import '../../../bestiary/presentation/bestiary_view.dart';
import '../../../combat/presentation/game_sprites.dart';
import '../../../../game_engine/models/bestiary.dart';
import '../../domain/quest_text.dart';

import '../../../../app/design/design.dart';
import '../../../../app/theme/panel_frame.dart';
import '../../../../game_engine/data/biomes_catalog.dart';
import '../../../../game_engine/rules/quest_track_rules.dart';
import '../../../../game_engine/rules/resident_rules.dart';
import '../session_controller.dart';
import '../session_view.dart';
import 'biome_npc_panel.dart' show trackButton;
import 'quest_entries.dart';
import 'profession_journal.dart';
import 'tourney_view.dart';
import 'world_event_cells.dart';
import '../world_strings.dart';

/// DIARIO (roles.md § 8.1, antes "registro de encargos"): la subpestaña
/// SEGUIDOS con los encargos que seguís y una por habitante con su orden
/// del día y los pasos de su cadena que ya pidió; el detalle a la
/// derecha. Solo hay pestaña para los
/// habitantes que ya conoció. Se abre con J (pueblo o campo), desde el HUD o la fuente.
class QuestLogPanel extends StatefulWidget {
  const QuestLogPanel(
      {super.key, required this.view, required this.controller});

  final SessionView view;
  final SessionController controller;

  @override
  State<QuestLogPanel> createState() => _QuestLogPanelState();
}

class _QuestLogPanelState extends State<QuestLogPanel> {
  /// 0 tracked, 1 events, 2 tournament, then the residents.
  late int _tab = widget.controller.journalTourney ? 2 : 0;

  /// COLECCIÓN filter: false = BESTIARIO, true = HAZAÑAS.
  var _deeds = false;

  /// The tracked quest to open on (an objective double clicked).
  late final String? _quest = widget.controller.journalQuest;

  @override
  void initState() {
    super.initState();
    _tab; // reads the flag before it is cleared
    widget.controller.journalTourney = false;
    _quest; // same: read before it is cleared
    widget.controller.journalQuest = null;
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final town = c.town;
    final p = widget.view.me?.profile;
    // Solo los habitantes con los que ya habló (los demás no aparecen).
    final npcs = [
      if (p != null)
        for (final n in kBiomeNpcs)
          if (QuestTrackRules.met(p, n.id)) n
    ];
    // Last tab: the profession journals (cozy_life.md § 4).
    final profTab = npcs.length + 3;
    // Last of all: COLECCIÓN (bestiary and deeds; ux_journey.md § 4,
    // decision 4).
    final collTab = profTab + 1;
    final tab = _tab.clamp(0, collTab);
    final prof = tab == profTab;
    final coll = tab == collTab;
    final events = tab == 1;
    final tourney = tab == 2;
    final tracked = p == null
        ? const <ActiveQuest>[]
        : [
            for (final a in QuestTrackRules.active(p, town))
              if (a.tracked) a
          ];
    final n = tab <= 2 || prof || coll ? null : npcs[tab - 3];
    final r = n == null ? null : town.resident(n.id);
    return PanelFrame(
      key: const ValueKey('panel-quest-log'),
      title: context.t('ui.town.journal.title'),
      width: 960,
      onClose: c.closePanel,
      actions: [
        PanelButton(context.t('ui.town.journal.close'),
            key: const ValueKey('quest-log-close'), onPressed: c.closePanel),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          DsTabBar(
            tabs: [
              DsTab(context.t('ui.town.journal.tracked'),
                  badge: tracked.isEmpty && c.guideStep == null
                      ? null
                      : '${tracked.length + (c.guideStep == null ? 0 : 1)}',
                  key: const ValueKey('quest-log-tab-seguidos')),
              DsTab(context.t('ui.town.journal.events'),
                  badge: town.events.active.isEmpty
                      ? null
                      : '${town.events.active.length}',
                  key: const ValueKey('quest-log-tab-eventos')),
              DsTab(context.t('ui.coliseum.tab.title'),
                  badge: tourneyBadge(c, widget.view) ? '!' : null,
                  key: const ValueKey('quest-log-tab-torneo')),
              for (var i = 0; i < npcs.length; i++)
                () {
                  final mark = p == null
                      ? NpcMark.none
                      : QuestTrackRules.mark(p, town, npcs[i]);
                  return DsTab(npcs[i].name.toUpperCase(),
                      badge: switch (mark) {
                        NpcMark.news => '!',
                        NpcMark.ready => '?',
                        NpcMark.none => null,
                      },
                      key: ValueKey('quest-log-tab-${npcs[i].id}'));
                }(),
              DsTab(context.t('ui.town.journal.professions'),
                  key: const ValueKey('quest-log-tab-oficios')),
              DsTab(context.t('ui.town.journal.collection'),
                  key: const ValueKey('quest-log-tab-coleccion')),
            ],
            index: tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
          SizedBox(height: DsSpace.xs),
          if (n != null && r != null)
            Text(
                [
                  context.t('ui.town.journal.status_rep',
                      {'role': n.role.label, 'rep': r.rep}),
                  r.invited
                      ? ResidentRules.stage(r).label
                      : context.t('ui.town.journal.status_lives',
                          {'place': biomeDef(n.biome)?.name ?? n.biome}),
                  if (r.request != null)
                    context.t('ui.town.journal.status_asks',
                        {'what': requestText(r.request!).toLowerCase()}),
                ].join(' · '),
                key: const ValueKey('quest-log-status'),
                softWrap: true,
                style: DsText.detail(DsColors.textSecondary)),
          SizedBox(height: DsSpace.xs),
          if (coll && p != null)
            SizedBox(
              height: 440,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(spacing: DsSpace.sm, children: [
                    DsButton(context.t('ui.town.journal.bestiary'),
                        key: const ValueKey('quest-log-coll-bestiary'),
                        size: DsButtonSize.compact,
                        selected: !_deeds,
                        onPressed: () => setState(() => _deeds = false)),
                    DsButton(context.t('ui.town.journal.deeds'),
                        key: const ValueKey('quest-log-coll-deeds'),
                        size: DsButtonSize.compact,
                        selected: _deeds,
                        onPressed: () => setState(() => _deeds = true)),
                    // The end of the era, again (ending.md § 6.4).
                    DsButton(context.t('ui.endgame.ending.replay'),
                        key: const ValueKey('quest-log-coll-ending'),
                        size: DsButtonSize.compact,
                        tooltip: town.ending == null
                            ? context.t('ui.endgame.ending.replay_locked')
                            : null,
                        onPressed:
                            town.ending == null ? null : c.replayEnding),
                  ]),
                  SizedBox(height: DsSpace.sm),
                  Expanded(
                    child: _deeds
                        ? AchievementsView(
                            key: const ValueKey('achievements-view'),
                            progress: p.achievements)
                        : Consumer(
                            builder: (context, ref, _) => BestiaryView(
                                  key: const ValueKey('bestiary-view'),
                                  bestiary: widget.view.bestiary ??
                                      BestiaryProgress.empty,
                                  sprites: ref
                                      .watch(gameSpritesProvider)
                                      .valueOrNull,
                                )),
                  ),
                ],
              ),
            )
          else if (tourney)
            SizedBox(
              height: 440,
              child: TourneyView(
                  key: const ValueKey('quest-log-tourney'),
                  view: widget.view,
                  controller: c,
                  statusOnly: true),
            )
          else if (prof && p != null)
            SizedBox(
              height: 420,
              child: ProfessionJournalView(
                  key: const ValueKey('quest-log-professions'),
                  profile: p,
                  onCompost: c.compost),
            )
          else
            // Quest screens share the ENCARGOS template (list left,
            // checklist right; design_system.md § "Encargos").
            SizedBox(
              height: 420,
              child: DsQuestTemplate(
                key: ValueKey(
                    'quest-log-grid-${n?.id ?? (events ? 'eventos' : 'seguidos')}'),
                keyPrefix: 'quest-log',
                initial: n == null && !events ? _quest : null,
                itemsLabel: context.t('ui.town.quest.needs'),
                rewardsLabel: context.t('ui.town.quest.rewards'),
                entries: [
                  if (events)
                    for (final a in town.events.active)
                      cellEntry(worldEventCell(context, a, town)),
                  if (n == null && !events)
                    if (c.guideStep case final g?)
                      guideEntry(worldStrings(context), g),
                  if (n == null && !events)
                    for (final a in tracked)
                      trackedEntry(worldStrings(context), a,
                          [trackButton(c, p, a.npc.id, a.kind)]),
                  if (n != null && r != null)
                    ...residentEntries(worldStrings(context), c, n, r, p, town,
                        home: c.place == kPueblo),
                ],
                empty: events
                    ? context.t('ui.town.journal.no_events')
                    : n == null
                        ? context.t('ui.town.journal.none_tracked')
                        : context.t('ui.town.journal.no_quests'),
              ),
            ),
        ],
      ),
    );
  }
}
