import 'package:material_ui/material_ui.dart';

import '../../../tutorial/presentation/tutorial_widgets.dart';
import '../session_controller.dart';
import '../session_view.dart';

/// The open tutorial invite (combat_tutorial.md § 1.1) wired to
/// [controller], or `null`. Shared by the HUD and the mission board.
Widget? tutorialInviteCard(SessionController controller, SessionView view) {
  final i = view.session.tutorialInvite;
  if (i == null) return null;
  return TutorialInviteCard(
    invite: i,
    localId: view.localId,
    onAnswer: (join) => controller.answerTutorialInvite(i.id, join: join),
    onStart: () {
      if (controller.startTutorialInvite(i.id)) controller.closePanel();
    },
    onCancel: () => controller.cancelTutorialInvite(i.id),
  );
}
