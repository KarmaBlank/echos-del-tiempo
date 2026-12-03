import '../../../core/i18n/i18n_providers.dart';
import '../../../game_engine/data/duel_npc_catalog.dart';
import '../../../game_engine/models/duel.dart';
import '../../../game_engine/models/tournament.dart';

/// Name of [id] (an entrant or an NPC) in the bracket of [s].
/// A bracket place by name: in teams (§ 14) all its humans.
String tourneyName(TournamentState s, String id) {
  if (s.size > 1 && s.entrant(id) != null) {
    return [for (final e in s.team(id)) e.name].join(' · ');
  }
  return s.entrant(id)?.name ?? duelNpc(id)?.name ?? id;
}

/// Its class id.
String? tourneyClass(TournamentState s, String id) =>
    s.entrant(id)?.classId ?? duelNpc(id)?.classId;

/// What an NPC fighter says about itself, or `null`.
String? duelNpcLine(Strings s, String id) => switch (id) {
      'duel_tarek' => s.t('ui.coliseum.npc.duel_tarek'),
      'duel_runa' => s.t('ui.coliseum.npc.duel_runa'),
      'duel_isaura' => s.t('ui.coliseum.npc.duel_isaura'),
      'duel_belen' => s.t('ui.coliseum.npc.duel_belen'),
      'duel_dario' => s.t('ui.coliseum.npc.duel_dario'),
      'duel_nayra' => s.t('ui.coliseum.npc.duel_nayra'),
      'duel_ulises' => s.t('ui.coliseum.npc.duel_ulises'),
      'duel_greta' => s.t('ui.coliseum.npc.duel_greta'),
      _ => null,
    };

/// Why a duel ended.
String duelEndText(Strings s, DuelEnd end) => s.t(switch (end) {
      DuelEnd.ko => 'ui.coliseum.end.ko',
      DuelEnd.doubleKo => 'ui.coliseum.end.double_ko',
      DuelEnd.surrender => 'ui.coliseum.end.surrender',
      DuelEnd.idle => 'ui.coliseum.end.idle',
      DuelEnd.limit => 'ui.coliseum.end.limit',
      DuelEnd.forfeit => 'ui.coliseum.end.forfeit',
    });
