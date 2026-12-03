/// Where the neighbour an apprentice learns from is (apprentices.md § 2).
/// [researching]: away in its biome (apprentices.md § 9); [back]:
/// rescued, home for good; [lost]: never came back.
enum NeighbourStatus {
  home('h'),
  researching('r'),
  back('b'),
  lost('l');

  const NeighbourStatus(this.code);

  /// JSON code.
  final String code;

  static NeighbourStatus fromCode(Object? c) =>
      values.where((v) => v.code == c).firstOrNull ?? home;

  /// Not in town: researching or lost (apprentices.md § 9).
  bool get away => this == researching || this == lost;
}

/// The apprentice of one town neighbour (apprentices.md § 2): a generated
/// name, the world day it was announced and the day it arrives (it
/// sleeps in the neighbour's house). Pure and immutable; travels in
/// `TownState.apprentices` (JSON `apr`).
class ApprenticeState {
  const ApprenticeState(this.npc,
      {required this.name,
      required this.announceDay,
      required this.arrivalDay,
      this.neighbour = NeighbourStatus.home,
      this.forecast,
      this.forecastDay = 0,
      this.leftDay = 0,
      this.uses = const {}});

  /// Id of the neighbour (`kBiomeNpcs`).
  final String npc;

  /// Generated name (`ApprenticeRules.nameFor`).
  final String name;

  /// World day the neighbour said someone is coming.
  final int announceDay;

  /// World day the apprentice is in town (the next one).
  final int arrivalDay;

  final NeighbourStatus neighbour;

  /// Oren's apprentice (apprentices.md § 7.3): what it says world day
  /// [forecastDay] + 1 brings, a world event def id or `''` (nothing).
  /// `null` = no prediction yet. JSON `fc` / `fd`.
  final String? forecast;

  /// The world day [forecast] was made on (it speaks of the next one).
  final int forecastDay;

  /// World day the neighbour left to research (apprentices.md § 9);
  /// 0 = never left. JSON `ld`.
  final int leftDay;

  /// Helps with a cooldown longer than a day (apprentices.md § 8): help
  /// key `<help>:<player>` -> world day it was last used. JSON `u`.
  final Map<String, int> uses;

  /// Already living in town on world day [day].
  bool arrivedBy(int day) => day >= arrivalDay;

  ApprenticeState copyWith(
          {NeighbourStatus? neighbour,
          String? forecast,
          int? forecastDay,
          int? leftDay,
          Map<String, int>? uses}) =>
      ApprenticeState(npc,
          name: name,
          announceDay: announceDay,
          arrivalDay: arrivalDay,
          neighbour: neighbour ?? this.neighbour,
          forecast: forecast ?? this.forecast,
          forecastDay: forecastDay ?? this.forecastDay,
          leftDay: leftDay ?? this.leftDay,
          uses: uses ?? this.uses);

  Map<String, Object?> toJson() => {
        'n': npc,
        'nm': name,
        'ad': announceDay,
        'd': arrivalDay,
        if (neighbour != NeighbourStatus.home) 'st': neighbour.code,
        if (forecast != null) 'fc': forecast,
        if (forecast != null) 'fd': forecastDay,
        if (leftDay != 0) 'ld': leftDay,
        if (uses.isNotEmpty) 'u': uses,
      };

  static ApprenticeState? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final npc = raw['n'], name = raw['nm'];
    if (npc is! String || npc.isEmpty || name is! String || name.isEmpty) {
      return null;
    }
    int day(Object? v) => v is num && v.isFinite ? v.round() : 0;
    return ApprenticeState(npc,
        name: name,
        announceDay: day(raw['ad']),
        arrivalDay: day(raw['d']),
        neighbour: NeighbourStatus.fromCode(raw['st']),
        forecast: raw['fc'] is String ? raw['fc'] as String : null,
        forecastDay: day(raw['fd']),
        leftDay: day(raw['ld']),
        uses: {
          if (raw['u'] case final Map u)
            for (final e in u.entries)
              if (e.key is String && e.value is num && e.value.isFinite)
                e.key as String: (e.value as num).round(),
        });
  }

  @override
  bool operator ==(Object other) =>
      other is ApprenticeState &&
      other.npc == npc &&
      other.name == name &&
      other.announceDay == announceDay &&
      other.arrivalDay == arrivalDay &&
      other.neighbour == neighbour &&
      other.forecast == forecast &&
      other.forecastDay == forecastDay &&
      other.leftDay == leftDay &&
      other.uses.length == uses.length &&
      uses.entries.every((e) => other.uses[e.key] == e.value);

  @override
  int get hashCode => Object.hash(npc, name, announceDay, arrivalDay,
      neighbour, forecast, forecastDay, leftDay, uses.length);
}
