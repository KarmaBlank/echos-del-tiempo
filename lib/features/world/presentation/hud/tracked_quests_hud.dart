import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../app/design/design.dart';
import '../../../../game_engine/models/player_profile.dart';
import '../../../../game_engine/models/world_save.dart';
import '../../../../game_engine/rules/first_dungeon_guide_rules.dart';
import '../../../../game_engine/rules/quest_track_rules.dart';
import '../../../../game_engine/rules/resident_rules.dart';
import '../../domain/quest_text.dart';
import '../world_strings.dart';

/// Localized name of a weapon type (`ui.town.npc.wtype.<key>`).
String weaponTypeText(Strings s, String type) =>
    s.t('ui.town.npc.wtype.${type.replaceAll('+', '_').replaceAll('á', 'a')}');

/// Name of an order item; forged weapon orders go through i18n
/// ("Sword (lv 10+)").
String questItemText(Strings s, String id) =>
    switch (ResidentRules.parseForgeOrder(id)) {
      (final type, final il)? => s.t('ui.town.npc.forge_journal',
          {'type': weaponTypeText(s, type), 'il': il}),
      null => questItemName(id),
    };

/// Texto de avance de un encargo: "Tenés 1/2 Helecho dulce" o su título.
String questProgressText(Strings s, ActiveQuest a) => a.item == null
    ? activeQuestTitle(s, a)
    : s.t('ui.world.quests.progress',
        {'have': a.have, 'need': a.need, 'item': questItemText(s, a.item!)});

/// Short title of [a] in the active language (the engine's is es-AR).
String activeQuestTitle(Strings s, ActiveQuest a) => a.item != null
    ? '${a.need} × ${questItemText(s, a.item!)}'
    : [
        for (final r in ResidentRequest.values)
          if (r.label == a.title) requestText(r),
        for (final k in QuestKind.values)
          if (k.label == a.title) questKindText(k),
        a.title,
      ].first;

/// Text of a first-dungeon guide step (onboarding_guide.md § 2).
String guideStepText(BuildContext context, FirstDungeonStep st) =>
    context.t('ui.world.guide.step.${st.name}');

/// Quests shown at most in the side band; the rest is "+N más".
const kTrackedQuestsShown = 3;

/// Steps of [a] for the quest tracker: (text, done). Delivery quests:
/// gather (with progress; done when you have them all) and hand in.
List<(String, bool)> questSteps(Strings s, ActiveQuest a) => a.item == null
    ? [(activeQuestTitle(s, a), false)]
    : [
        (questProgressText(s, a), a.ready),
        (s.t('ui.world.quests.step_deliver', {'who': a.npc.name}), false),
      ];

/// Encargos seguidos en el HUD (roles.md § 8.2): compacto, debajo del
/// reloj; nombre y avance de cada uno. Cuando sube lo que tenés de algo
/// que pide un encargo **seguido**, avisa "Para: Ilda · encargo 3 (1/2)"
/// unos segundos: uno solo por encargo, que se actualiza, y ninguno más
/// después de completarlo (§ 7.3).
class TrackedQuestsHud extends StatefulWidget {
  const TrackedQuestsHud(
      {super.key,
      required this.profile,
      required this.town,
      required this.onOpen,
      this.guide,
      this.maxLines = 4});

  /// First-dungeon guide step (onboarding_guide.md), auto-tracked first;
  /// `null` once the Rey Limo is beaten.
  final FirstDungeonStep? guide;

  final PlayerProfile profile;
  final TownState town;

  /// Abre el DIARIO (en el encargo [key] con doble clic en su línea).
  final void Function(String? key) onOpen;

  /// Quests shown (the `objective_lines` knob of the side band).
  final int maxLines;

  @override
  State<TrackedQuestsHud> createState() => _TrackedQuestsHudState();
}

class _TrackedQuestsHudState extends State<TrackedQuestsHud> {
  Map<String, int> _have = {};

  /// The notice on screen of each quest, by its key.
  final _notes = <String, (String, bool)>{};
  Timer? _clear;

  Map<String, int> _snapshot() => {
        for (final a in QuestTrackRules.active(widget.profile, widget.town))
          if (a.item != null) a.key: a.have,
      };

  @override
  void initState() {
    super.initState();
    _have = _snapshot();
  }

  @override
  void didUpdateWidget(TrackedQuestsHud old) {
    super.didUpdateWidget(old);
    final now = _snapshot();
    var changed = false;
    for (final a in QuestTrackRules.active(widget.profile, widget.town)) {
      final before = _have[a.key];
      if (a.item != null &&
          a.tracked &&
          before != null &&
          before < a.need &&
          a.have > before) {
        final done = a.have >= a.need;
        // Last one last, and only one per quest.
        _notes
          ..remove(a.key)
          ..[a.key] = (
            context.t(
                done
                    ? 'ui.world.quests.progress_ready'
                    : 'ui.world.quests.progress_for',
                {
                  'who': activeQuestWho(a),
                  'have': a.have.clamp(0, a.need),
                  'need': a.need
                }),
            done
          );
        changed = true;
      }
    }
    _have = now;
    // Not tracked anymore, or delivered: its notice goes too.
    final keep = {
      for (final a in QuestTrackRules.active(widget.profile, widget.town))
        if (a.tracked) a.key,
    };
    _notes.removeWhere((k, _) => !keep.contains(k));
    if (changed) {
      while (_notes.length > 3) {
        _notes.remove(_notes.keys.first);
      }
      _clear?.cancel();
      _clear = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(_notes.clear);
      });
    }
  }

  @override
  void dispose() {
    _clear?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tracked = [
      for (final a in QuestTrackRules.active(widget.profile, widget.town))
        if (a.tracked) a,
    ];
    // The side band always shows the tracker (ui_reform.md § 4.2):
    // with nothing tracked, one muted line saying how to track one.
    final shown = math.min(widget.maxLines, kTrackedQuestsShown);
    return SizedBox(
      key: const ValueKey('hud-tracked'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final MapEntry(:key, value: (t, done)) in _notes.entries)
            Container(
              key: ValueKey('hud-quest-toast-$key'),
              margin: EdgeInsets.only(bottom: DsSpace.xs),
              padding: EdgeInsets.all(DsSpace.xs),
              decoration: BoxDecoration(
                  color: DsColors.surface,
                  border: Border.all(
                      color: done ? DsColors.success : DsColors.border)),
              child: Text(t,
                  softWrap: true,
                  style: DsText.detail(
                      done ? DsColors.success : DsColors.textPrimary)),
            ),
          // Quest tracker without a box (ui_reform.md § 4.2, v0.49.90):
          // header, then each quest's title and its steps; done steps
          // grey and struck through. Up to 3 quests, then "+N más".
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onOpen(null),
              // ≥ 24 px tall: a real hit target (R14).
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 24),
                child: Row(children: [
                  Expanded(
                    child: Text(context.t('ui.world.hud.journal_title'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DsText.detail(DsColors.textSecondary)),
                  ),
                  Text(context.t('ui.world.hud.journal_key'),
                      style: DsText.detail(DsColors.textMuted)),
                ]),
              ),
            ),
          ),
          if (widget.guide case final g?) ...[
            SizedBox(height: DsSpace.xs),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onOpen(null),
                child: Column(
                  key: const ValueKey('hud-guide'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // The side band is narrow: wrap instead of cutting
                    // the dungeon's name (playtest 17/12).
                    Text(context.t('ui.world.guide.who'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: DsText.detail(DsColors.textTitle)),
                    // The current step and the next one.
                    for (final st in FirstDungeonStep.values
                        .skip(g.index)
                        .take(2))
                      Padding(
                        padding: EdgeInsets.only(left: DsSpace.sm),
                        child: Text(guideStepText(context, st),
                            key: ValueKey('hud-guide-${st.name}'),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: DsText.detail(st == g
                                ? DsColors.textPrimary
                                : DsColors.textMuted)),
                      ),
                  ],
                ).tip(context.t('ui.world.guide.tip')),
              ),
            ),
          ],
          if (tracked.isEmpty && widget.guide == null) ...[
            SizedBox(height: DsSpace.xs),
            Text(context.t('ui.world.quests.none'),
                key: const ValueKey('hud-tracked-none'),
                softWrap: true,
                style: DsText.meta()),
          ],
          for (final a in tracked.take(shown)) ...[
            SizedBox(height: DsSpace.xs),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onOpen(a.key),
                child: Column(
                  key: ValueKey('hud-tracked-${a.key}'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(activeQuestWho(a),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: DsText.detail(DsColors.textTitle)),
                    for (final (i, (text, done))
                        in questSteps(worldStrings(context), a).indexed)
                      Padding(
                        padding: EdgeInsets.only(left: DsSpace.sm),
                        child: Text(text,
                            key: ValueKey('hud-tracked-${a.key}-step$i'),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: done
                                ? DsText.detail(DsColors.textDisabled).copyWith(
                                    decoration: TextDecoration.lineThrough,
                                    decorationColor: DsColors.textDisabled)
                                : DsText.detail(DsColors.textPrimary)),
                      ),
                  ],
                ).tip(questProgressText(worldStrings(context), a)),
              ),
            ),
          ],
          if (tracked.length > shown) ...[
            SizedBox(height: DsSpace.xs),
            Text(
                context
                    .t('ui.world.quests.more', {'n': tracked.length - shown}),
                key: const ValueKey('hud-tracked-more'),
                style: DsText.meta()),
          ],
        ],
      ),
    );
  }
}
