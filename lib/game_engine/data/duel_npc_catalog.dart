/// An NPC fighter of the Coliseum (docs/specs/tournament.md § 5.3): a
/// player kit, built from a build template. Its line is
/// `ui.coliseum.npc.<id>` and it uses its class sprites.
class DuelNpcDef {
  const DuelNpcDef(this.id, this.name, this.classId, this.templateId);
  final String id;

  /// Proper name: the same in every language.
  final String name;
  final String classId, templateId;
}

/// Exactly the places of the bracket: each person in it leaves one free,
/// so there is always someone to replace them.
const kDuelNpcs = [
  DuelNpcDef('duel_tarek', 'Tarek', 'guerrero', 'gue_quiebre'),
  DuelNpcDef('duel_runa', 'Runa', 'guerrero', 'gue_forja'),
  DuelNpcDef('duel_isaura', 'Isaura', 'maga', 'mag_brasa'),
  DuelNpcDef('duel_belen', 'Belén', 'maga', 'mag_cronos'),
  DuelNpcDef('duel_dario', 'Darío', 'tirador', 'tir_precision'),
  DuelNpcDef('duel_nayra', 'Nayra', 'tirador', 'tir_toxina'),
  DuelNpcDef('duel_ulises', 'Ulises', 'paladin', 'pal_guardian'),
  DuelNpcDef('duel_greta', 'Greta', 'paladin', 'pal_pararrayos'),
];

DuelNpcDef? duelNpc(String id) {
  for (final n in kDuelNpcs) {
    if (n.id == id) return n;
  }
  return null;
}
