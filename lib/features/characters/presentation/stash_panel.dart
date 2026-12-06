import 'package:material_ui/material_ui.dart';

import '../../../app/theme/panel_frame.dart';
import '../../../game_engine/models/player_profile.dart';
import '../../../game_engine/rules/progression_rules.dart';
import '../../world/presentation/session_controller.dart';
import '../../world/presentation/session_view.dart';
import '../domain/stash.dart';
import 'character_strings.dart';
import 'stash_board.dart';
import 'stash_screen.dart' show stashHelp;
import 'unclaimed_box.dart';

/// Panel ALIJO dentro de la partida (tecla B; lobby y misión, fuera de
/// batalla): el mismo tablero que fuera de la sesión, pero cada
/// movimiento pasa por el anfitrión (`stashPut` / `stashTake`). Ver
/// docs/specs/characters.md § 3.2.
class StashPanel extends StatelessWidget {
  const StashPanel({super.key, required this.view, required this.controller});

  final SessionView view;
  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final s = charStrings(context);
    return PanelFrame(
      key: const ValueKey('panel-stash'),
      title: s.t('ui.characters.stash.title'),
      width: 1000,
      onClose: controller.closePanel,
      help: stashHelp(s),
      actions: [
        PanelButton(s.t('ui.characters.stash.close'),
            key: const ValueKey('stash-close'),
            onPressed: controller.closePanel),
      ],
      child: StashContent(view: view, controller: controller),
    );
  }
}

/// The account stash board (read-only outside town) and the unclaimed
/// items box: the ALIJO panel and INVENTARIO's CUENTA filter (ux_journey.md
/// § 4, decisions 1 and 6).
class StashContent extends StatelessWidget {
  const StashContent({super.key, required this.view, required this.controller});

  final SessionView view;
  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final me = view.session.players[view.localId];
    final stash = controller.stash;
    final rules = controller.engine.progression;
    final p = me?.profile;
    final cls =
        p == null ? '' : rules.catalog.classes[p.classId]?.name ?? p.classId;
    final s = charStrings(context);
    if (p == null || stash == null) {
      return Text(s.t('ui.characters.stash.empty'));
    }
    return Column(mainAxisSize: MainAxisSize.min, children: [
      StashBoard(
          key: const ValueKey('stash-board'),
          host: _SessionStashHost(controller, rules, p, stash),
          readOnly: controller.stashTransferBlock == null
              ? null
              : s.t('ui.characters.stash.town_only'),
          title: s.t('ui.characters.common.name_class_level',
              {'name': p.name, 'cls': cls, 'level': p.level})),
      UnclaimedBox(
        entries: stash.unclaimed,
        nameOf: (e) => stashEntryName(e, rules.items.displayName, strings: s),
        busy: controller.stashBusy,
        onTake: controller.unclaimedTake,
        onDiscard: controller.unclaimedDiscard,
      ),
    ]);
  }
}

class _SessionStashHost implements StashBoardHost {
  _SessionStashHost(this.c, this.rules, this.profile, this.stash);

  final SessionController c;
  @override
  final ProgressionRules rules;
  @override
  final PlayerProfile profile;
  @override
  final Stash stash;

  @override
  bool get busy => c.stashBusy;
  @override
  String? get notice => c.stashNotice;

  @override
  String? put(List<String> tokens, int tab) => c.stashPut(tokens, tab: tab);
  @override
  String? take(List<int> cells) => c.stashTake(cells);
  @override
  bool moveStash(int from, int to) => c.stashMove(from, to);
  @override
  bool moveCharacter(int from, int to) => c.moveInventory(from, to);
  @override
  void achievement(String id) => c.claimAchievement(id);
}
