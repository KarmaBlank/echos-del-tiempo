// Trade events state (docs/specs/trade_events.md): what is active in the
// world today. Lives in TownState (JSON `tev`), travels and is saved.

/// Kinds of trade events (append only: travels by name).
enum TradeEventKind {
  legend,
  vein,
  shoal,
  collapse,
  giant,
  pest,
  fair,
  cross,
  offspring;

  static TradeEventKind? fromName(Object? n) {
    for (final v in values) {
      if (v.name == n) return v;
    }
    return null;
  }

  /// Events with a shared stamina pool hit by several players.
  bool get pooled =>
      this == legend || this == vein || this == collapse || this == pest;
}

/// One active event.
class TradeEvent {
  const TradeEvent(
      {required this.kind,
      required this.day,
      required this.place,
      this.id,
      this.x = 0,
      this.y = 0,
      this.hp = 0,
      this.maxHp = 0,
      this.slips = 0,
      this.contrib = const {},
      this.got = const {}});

  final TradeEventKind kind;
  final int day;

  /// Biome or mine place id (`null` place = the town, stored as '').
  final String place;

  /// Legendary id, species, crop or plot key.
  final String? id;
  final int x, y;
  final int hp, maxHp;

  /// Lost reel rounds (legend, § 2).
  final int slips;

  /// Player name → damage / work done.
  final Map<String, int> contrib;

  /// Players that already claimed it.
  final Set<String> got;

  String get uid => '${kind.name}:$day';

  /// 0 intact (> 2/3), 1 cracked, 2 core (< 1/3), 3 broken.
  int get phase => phaseOf(hp, maxHp);

  static int phaseOf(int hp, int maxHp) {
    if (hp <= 0) return 3;
    if (maxHp <= 0) return 0;
    if (hp * 3 > maxHp * 2) return 0;
    if (hp * 3 > maxHp) return 1;
    return 2;
  }

  bool get done => kind.pooled && hp <= 0;

  TradeEvent copyWith(
          {int? hp,
          int? slips,
          Map<String, int>? contrib,
          Set<String>? got}) =>
      TradeEvent(
          kind: kind,
          day: day,
          place: place,
          id: id,
          x: x,
          y: y,
          hp: hp ?? this.hp,
          maxHp: maxHp,
          slips: slips ?? this.slips,
          contrib: contrib ?? this.contrib,
          got: got ?? this.got);

  Map<String, Object?> toJson() => {
        'k': kind.name,
        'd': day,
        'p': place,
        if (id != null) 'id': id,
        if (x != 0) 'x': x,
        if (y != 0) 'y': y,
        if (maxHp != 0) 'hp': hp,
        if (maxHp != 0) 'mh': maxHp,
        if (slips != 0) 'sl': slips,
        if (contrib.isNotEmpty) 'c': contrib,
        if (got.isNotEmpty) 'g': (got.toList()..sort()),
      };

  static TradeEvent? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final k = TradeEventKind.fromName(raw['k']);
    final d = raw['d'], p = raw['p'];
    if (k == null || d is! num || p is! String) return null;
    int n(Object? v) => v is num && v.isFinite ? v.round() : 0;
    return TradeEvent(
        kind: k,
        day: d.round(),
        place: p,
        id: raw['id'] is String ? raw['id'] as String : null,
        x: n(raw['x']),
        y: n(raw['y']),
        hp: n(raw['hp']),
        maxHp: n(raw['mh']),
        slips: n(raw['sl']),
        contrib: {
          if (raw['c'] is Map)
            for (final e in (raw['c'] as Map).entries)
              if (e.key is String && e.value is num)
                e.key as String: (e.value as num).round(),
        },
        got: {
          if (raw['g'] is List)
            for (final v in raw['g'] as List)
              if (v is String) v
        });
  }
}

/// Everything trade-event related in a world.
class TradeEventsState {
  const TradeEventsState(
      {this.day = 0,
      this.active = const [],
      this.contests = const {},
      this.orders = const {},
      this.geodes = 0});

  /// World day of the last roll.
  final int day;
  final List<TradeEvent> active;

  /// Fair contests of [day] (§ 13): kind → (player, score).
  final Map<String, (String, int)> contests;

  /// Mastery orders delivered today: `<index>#<player>`.
  final Set<String> orders;

  /// Geodes opened in this world (drives the deterministic table).
  final int geodes;

  bool get isEmpty =>
      day == 0 &&
      active.isEmpty &&
      contests.isEmpty &&
      orders.isEmpty &&
      geodes == 0;

  TradeEvent? of(TradeEventKind k) {
    for (final e in active) {
      if (e.kind == k) return e;
    }
    return null;
  }

  TradeEventsState withEvent(TradeEvent e) => copyWith(active: [
        for (final a in active)
          if (a.kind != e.kind) a,
        e,
      ]);

  TradeEventsState without(TradeEventKind k) =>
      copyWith(active: [for (final a in active) if (a.kind != k) a]);

  TradeEventsState copyWith(
          {int? day,
          List<TradeEvent>? active,
          Map<String, (String, int)>? contests,
          Set<String>? orders,
          int? geodes}) =>
      TradeEventsState(
          day: day ?? this.day,
          active: active ?? this.active,
          contests: contests ?? this.contests,
          orders: orders ?? this.orders,
          geodes: geodes ?? this.geodes);

  Map<String, Object?> toJson() => {
        'd': day,
        if (active.isNotEmpty) 'a': [for (final e in active) e.toJson()],
        if (contests.isNotEmpty)
          'ct': {
            for (final e in contests.entries) e.key: [e.value.$1, e.value.$2]
          },
        if (orders.isNotEmpty) 'o': (orders.toList()..sort()),
        if (geodes != 0) 'gd': geodes,
      };

  static TradeEventsState fromJson(Object? raw) {
    if (raw is! Map) return const TradeEventsState();
    int n(Object? v) => v is num && v.isFinite ? v.round() : 0;
    return TradeEventsState(
        day: n(raw['d']),
        active: [
          if (raw['a'] is List)
            for (final v in raw['a'] as List)
              if (TradeEvent.fromJson(v) case final e?) e
        ],
        contests: {
          if (raw['ct'] is Map)
            for (final e in (raw['ct'] as Map).entries)
              if (e.key is String &&
                  e.value is List &&
                  (e.value as List).length == 2 &&
                  (e.value as List)[0] is String)
                e.key as String: (
                  (e.value as List)[0] as String,
                  n((e.value as List)[1])
                ),
        },
        orders: {
          if (raw['o'] is List)
            for (final v in raw['o'] as List)
              if (v is String) v
        },
        geodes: n(raw['gd']));
  }
}
