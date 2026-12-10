/// The end of the era (docs/specs/ending.md): the record a world keeps
/// once its party beat the Devorador de Eras for the first time. Pure.
library;

/// What a hero did best in the final fight (ending.md § 2.2).
enum EraHighlight {
  none,

  /// Most damage dealt to the enemies of the final fight.
  damage,

  /// Landed the blow that ended the final fight.
  finalBlow,

  /// Most healing done to the party.
  healing;

  /// Wire code (`h`).
  String get code => switch (this) {
        none => '',
        damage => 'd',
        finalBlow => 'f',
        healing => 'h',
      };

  static EraHighlight fromCode(Object? v) => switch (v) {
        'd' => damage,
        'f' => finalBlow,
        'h' => healing,
        _ => none,
      };
}

/// One member of the party that beat the Devorador (ending.md § 2.2).
class EraHero {
  const EraHero(
      {required this.id,
      required this.name,
      required this.classId,
      required this.level,
      this.ascensionId,
      this.highlight = EraHighlight.none,
      this.value = 0});

  final String id, name, classId;
  final String? ascensionId;
  final int level;
  final EraHighlight highlight;

  /// The number of [highlight] (damage or healing); 0 for the final blow.
  final int value;

  Map<String, Object?> toJson() => {
        'id': id,
        'n': name,
        'c': classId,
        'l': level,
        if (ascensionId != null) 'a': ascensionId,
        if (highlight != EraHighlight.none) 'h': highlight.code,
        if (value != 0) 'v': value,
      };

  static EraHero? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'], c = raw['c'];
    if (id is! String || c is! String) return null;
    return EraHero(
      id: id,
      name: raw['n'] is String ? raw['n'] as String : '?',
      classId: c,
      level: raw['l'] is num ? (raw['l'] as num).round() : 1,
      ascensionId: raw['a'] is String ? raw['a'] as String : null,
      highlight: EraHighlight.fromCode(raw['h']),
      value: raw['v'] is num ? (raw['v'] as num).round() : 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is EraHero &&
      other.id == id &&
      other.name == name &&
      other.classId == classId &&
      other.level == level &&
      other.ascensionId == ascensionId &&
      other.highlight == highlight &&
      other.value == value;

  @override
  int get hashCode =>
      Object.hash(id, name, classId, level, ascensionId, highlight, value);
}

/// The world's end of the era (`TownState.ending`, JSON `end`): set once,
/// never cleared (ending.md § 2.1).
class EraEnding {
  const EraEnding(
      {required this.day, required this.heroes, this.bosses = 10});

  /// World day the Devorador fell.
  final int day;

  /// The party of the final fight, in party order.
  final List<EraHero> heroes;

  /// Zone bosses beaten by then (always the 10 of the campaign).
  final int bosses;

  Map<String, Object?> toJson() => {
        'd': day,
        'b': bosses,
        'hs': [for (final h in heroes) h.toJson()],
      };

  static EraEnding? fromJson(Object? raw) {
    if (raw is! Map) return null;
    return EraEnding(
      day: raw['d'] is num ? (raw['d'] as num).round() : 0,
      bosses: raw['b'] is num ? (raw['b'] as num).round() : 10,
      heroes: raw['hs'] is List
          ? [
              for (final h in raw['hs'] as List)
                if (EraHero.fromJson(h) case final x?) x
            ]
          : const [],
    );
  }

  @override
  bool operator ==(Object other) =>
      other is EraEnding &&
      other.day == day &&
      other.bosses == bosses &&
      other.heroes.length == heroes.length &&
      [for (var i = 0; i < heroes.length; i++) heroes[i] == other.heroes[i]]
          .every((x) => x);

  @override
  int get hashCode => Object.hash(day, bosses, Object.hashAll(heroes));
}
