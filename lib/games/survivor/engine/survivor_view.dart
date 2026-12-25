import 'survivor_catalog.dart';
import 'survivor_engine.dart';
import 'survivor_layout.dart';

/// A decoded snapshot (§ 8.3): what the screen draws. The host decodes
/// its own engine's snapshot too, so host and clients draw the same thing.
class SurvivorView {
  SurvivorView._(this.json);

  factory SurvivorView.fromJson(Map<String, Object?> j) {
    final v = SurvivorView._(j);
    v.time = _n(j['tm']) / 10;
    v.level = _n(j['lv']).toInt();
    v.xp = _n(j['xp']).toInt();
    v.xpToNext = _n(j['xn']).toInt().clamp(1, 1 << 30);
    v.status = RunStatus.values[_n(j['st']).toInt().clamp(0, 2)];
    v.bossesKilled = _n(j['bk']).toInt();
    v.markCount = _n(j['mc']).toInt();
    v.map = _n(j['mp']).toInt().clamp(0, SurvivorCatalog.maps.length - 1);
    v.seed = _n(j['sd']).toInt();
    v.finalSpawned = j['fb'] == 1;
    v.tier = _n(j['tr']).toInt();
    v.eventsWon = _n(j['ew']).toInt();
    final pz = j['pz'];
    v.pausedBy = pz is String && pz.isNotEmpty ? pz : null;
    v.pickWait = _n(j['pw']).toInt();
    for (final r in _rows(j['p'])) {
      if (r.length < 20) continue;
      v.heroes.add(ViewHero(
        id: '${r[0]}',
        heroId: '${r[1]}',
        x: _n(r[2]),
        y: _n(r[3]),
        hp: _n(r[4]),
        maxHp: _n(r[5]).clamp(1, 1e9).toDouble(),
        downed: r[6] == 1,
        revive: _n(r[7]) / 100,
        picks: _n(r[8]).toInt(),
        offer: _csv(r[9]),
        weapons: _levels(r[10]),
        passives: _levels(r[11]),
        kills: _n(r[12]).toInt(),
        flip: r[13] == -1,
        hurt: r[14] == 1,
        activeCd: _n(r[15]) / 100,
        rerolls: _n(r[16]).toInt(),
        revives: _n(r[17]).toInt(),
        invuln: r[18] == 1,
        frenzy: r[19] == 1,
        blessing: r.length > 20 ? _n(r[20]).toInt() : 0,
        combos: r.length > 21 ? _n(r[21]).toInt() : 0,
        revivesGiven: r.length > 22 ? _n(r[22]).toInt() : 0,
        dashing: r.length > 23 && r[23] == 1,
        affinity: r.length > 24 ? _levels(r[24]) : const {},
        banishes: r.length > 25 ? _n(r[25]).toInt() : 0,
        evoAxis: r.length > 26
            ? {
                for (final part in _csv(r[26]))
                  if (part.contains(':')) part.split(':').first: part.split(':').last
              }
            : const {},
        potions: r.length > 27 ? _n(r[27]).toInt() : 0,
        surge: r.length > 28 ? _n(r[28]).toInt() : 0,
        activeName: r.length > 29 ? '${r[29]}' : '',
        rankBonus: r.length > 30 ? _levels(r[30]) : const {},
        aegis: r.length > 31 && r[31] == 1,
        weaponNodes: r.length > 32 && '${r[32]}'.isNotEmpty
            ? '${r[32]}'.split(',')
            : const [],
        lonePct: r.length > 33 ? _n(r[33]).toInt() : 0,
        rule: r.length > 34 ? _n(r[34]).toInt() : 0,
        mainWeaponName: r.length > 35 ? '${r[35]}' : '',
        fused: r.length > 36 ? _fusions(r[36]) : const {},
        fusionState: r.length > 37 ? _n(r[37]).toInt() : 0,
        alwaysIndex: r.length > 38 ? _n(r[38]).toInt() : 0,
        evoLater: r.length > 39 ? _csv(r[39]) : const [],
      ));
    }
    final e2 = j['e2'];
    if (e2 is List) {
      for (var i = 0; i + 5 < e2.length; i += 6) {
        final kind = _n(e2[i + 1]).toInt();
        if (kind < 0 || kind >= SurvivorCatalog.foes.length) continue;
        final flags = _n(e2[i + 5]).toInt();
        v.foes.add(ViewFoe(
            _n(e2[i]).toInt(),
            SurvivorCatalog.foes[kind],
            _n(e2[i + 2]),
            _n(e2[i + 3]),
            _n(e2[i + 4]) / 100,
            flags & 1 != 0,
            flags & 2 != 0,
            flags >> 2));
      }
    }
    for (final r in _rows(j['e'])) {
      if (r.length < 8) continue;
      final kind = _n(r[1]).toInt();
      if (kind < 0 || kind >= SurvivorCatalog.foes.length) continue;
      v.foes.add(ViewFoe(_n(r[0]).toInt(), SurvivorCatalog.foes[kind], _n(r[2]),
          _n(r[3]), _n(r[4]) / 100, r[5] == 1, r[6] == 1, _n(r[7]).toInt()));
    }
    for (final r in _rows(j['pr'])) {
      if (r.length < 7) continue;
      final k = _n(r[0]).toInt();
      if (k < 0 || k >= ShotKind.values.length) continue;
      v.shots.add(ViewShot(ShotKind.values[k], _n(r[1]), _n(r[2]), _n(r[3]),
          r[4] == 1, _el(r[5]), _el(r[6]), r.length > 7 ? _n(r[7]).toInt() : 0,
          r.length > 8 ? _n(r[8]).toInt() : -1,
          r.length > 9 ? _n(r[9]).toInt() : -1));
    }
    final g2 = j['g2'];
    v.hasGems = g2 is List || j['g'] is List;
    if (g2 is List) {
      for (var i = 0; i + 2 < g2.length; i += 3) {
        v.gems.add((_n(g2[i]), _n(g2[i + 1]), g2[i + 2] == 1));
      }
    }
    for (final r in _rows(j['g'])) {
      if (r.length < 3) continue;
      v.gems.add((_n(r[0]), _n(r[1]), r[2] == 1));
    }
    for (final r in _rows(j['ec'])) {
      if (r.length < 4) continue;
      v.echoes.add((('${r[0]}'), _n(r[1]), _n(r[2]), r[3] == -1));
    }
    for (final r in _rows(j['hz'])) {
      if (r.length < 4) continue;
      v.rifts.add((_n(r[0]), _n(r[1]), _n(r[2]), _n(r[3]) / 100));
    }
    for (final r in _rows(j['po'])) {
      if (r.length < 2) continue;
      v.potions.add((_n(r[0]), _n(r[1])));
    }
    for (final r in _rows(j['ch'])) {
      if (r.length < 2) continue;
      v.chests.add((_n(r[0]), _n(r[1])));
    }
    final ev = j['ev'];
    if (ev is List && ev.length >= 2) {
      v.event = _n(ev[0]).toInt();
      v.eventLeft = _n(ev[1]).toInt();
    }
    List<double> nums(Object? o) =>
        o is List ? [for (final x in o) _n(x)] : const [];
    final cc = nums(j['cc']);
    if (cc.length >= 2) v.cursed = (cc[0], cc[1]);
    final al = nums(j['al']);
    if (al.length >= 3) v.altar = (al[0], al[1], al[2] / 100);
    final zn = nums(j['zn']);
    if (zn.length >= 3) v.zone = (zn[0], zn[1], zn[2]);
    List<double> flat(Object? o) =>
        o is List ? [for (final x in o) _n(x)] : const [];
    final pl = flat(j['pl']);
    for (var i = 0; i + 3 < pl.length; i += 4) {
      v.pools.add((pl[i], pl[i + 1], pl[i + 2], pl[i + 3] / 100));
    }
    final ln = flat(j['ln']);
    for (var i = 0; i + 5 < ln.length; i += 6) {
      v.lanes.add((ln[i], ln[i + 1], ln[i + 2], ln[i + 3], ln[i + 4], ln[i + 5] / 100));
    }
    final ba = flat(j['ba']);
    for (var i = 0; i + 2 < ba.length; i += 3) {
      v.bossAltars.add((ba[i], ba[i + 1], ba[i + 2] / 100));
    }
    for (final r in _rows(j['bs'])) {
      if (r.length < 7) continue;
      v.bosses[_n(r[0]).toInt()] = ViewBoss(_el(r[1]), _el(r[2]), _el(r[3]),
          _n(r[4]).toInt(), _n(r[5]), r[6] == 1);
    }
    for (final r in _rows(j['m'])) {
      if (r.length < 4) continue;
      v.marks.add((_n(r[0]).toInt(), _n(r[1]), _n(r[2]), _n(r[3])));
    }
    v.firstMark = j['m0'] is num
        ? _n(j['m0']).toInt()
        : v.markCount - v.marks.length;
    v.stamp = _n(j['q']).toInt();
    return v;
  }

  final Map<String, Object?> json;
  double time = 0;
  int level = 1, xp = 0, xpToNext = 1, bossesKilled = 0, markCount = 0;

  /// Index (counting every mark of the run) of the first one in [marks]:
  /// snapshots repeat recent marks in case one is lost (§ 13.19).
  int firstMark = 0;

  /// Host clock when the snapshot was sent, in ms (0 = not stamped).
  int stamp = 0;

  /// False when the snapshot left gems out (they didn't change much):
  /// keep drawing the previous ones.
  bool hasGems = true;
  int map = 0, seed = 0;
  bool finalSpawned = false;

  /// Vigil level of the run and events cleared.
  int tier = 0, eventsWon = 0;

  /// The run event in course (RunEvent index, -1 none) and seconds left.
  int event = -1, eventLeft = 0;
  (double, double)? cursed;

  /// x, y, progress 0..1.
  (double, double, double)? altar;

  /// x, y, radius.
  (double, double, double)? zone;

  /// Id of the player who paused the room (`null` = running).
  String? pausedBy;

  /// Seconds left to pick before the run picks for the slow ones
  /// (0 = nobody is picking).
  int pickWait = 0;
  RunStatus status = RunStatus.running;
  final heroes = <ViewHero>[];
  final foes = <ViewFoe>[];
  final shots = <ViewShot>[];

  /// x, y, big.
  final gems = <(double, double, bool)>[];

  /// heroId, x, y, flip.
  final echoes = <(String, double, double, bool)>[];

  /// x, y, radius, fuse progress 0..1.
  final rifts = <(double, double, double, double)>[];
  final chests = <(double, double)>[];

  /// Life potions on the ground (§ 13.31).
  final potions = <(double, double)>[];

  /// Puddles: x, y, radius, life left 0..1 (§ 13.21).
  final pools = <(double, double, double, double)>[];

  /// Ram lanes: x1, y1, x2, y2, width, warning 0..1.
  final lanes = <(double, double, double, double, double, double)>[];

  /// Boss altars: x, y, progress 0..1.
  final bossAltars = <(double, double, double)>[];

  /// Boss state by foe uid.
  final bosses = <int, ViewBoss>{};

  /// kind ([MarkKind]), x, y, angle/value.
  final marks = <(int, double, double, double)>[];

  MapDef get mapDef => SurvivorCatalog.maps[map];
  SurvivorLayout get layout => SurvivorLayout.of(seed, map);

  ViewHero? hero(String id) {
    for (final h in heroes) {
      if (h.id == id) return h;
    }
    return null;
  }

  static Element _el(Object? o) {
    final i = _n(o).toInt();
    return i >= 0 && i < Element.values.length ? Element.values[i] : Element.none;
  }

  static double _n(Object? o) => o is num
      ? o.toDouble()
      : (o is String ? double.tryParse(o) ?? 0 : 0);

  static Iterable<List<Object?>> _rows(Object? o) =>
      o is List ? o.whereType<List<Object?>>() : const [];

  static List<String> _csv(Object? o) =>
      o is String && o.isNotEmpty ? o.split(',') : const [];

  static Map<WeaponKind, (WeaponKind, Element, Element)> _fusions(Object? o) {
    Element el(String s) {
      final i = int.tryParse(s) ?? 0;
      return i >= 0 && i < Element.values.length ? Element.values[i] : Element.none;
    }

    return {
      for (final part in _csv(o))
        if (part.split(':') case [final b, final r, final e1, final e2]
            when WeaponKind.byName(b) != null && WeaponKind.byName(r) != null)
          WeaponKind.byName(b)!: (WeaponKind.byName(r)!, el(e1), el(e2)),
    };
  }

  static Map<String, int> _levels(Object? o) => {
        for (final part in _csv(o))
          if (part.contains(':'))
            part.split(':').first: int.tryParse(part.split(':').last) ?? 1,
      };
}

class ViewHero {
  ViewHero(
      {required this.id,
      required this.heroId,
      required this.x,
      required this.y,
      required this.hp,
      required this.maxHp,
      required this.downed,
      required this.revive,
      required this.picks,
      required this.offer,
      required this.weapons,
      required this.passives,
      required this.kills,
      required this.flip,
      required this.hurt,
      required this.activeCd,
      required this.rerolls,
      required this.revives,
      required this.invuln,
      required this.frenzy,
      this.blessing = 0,
      this.combos = 0,
      this.revivesGiven = 0,
      this.dashing = false,
      this.affinity = const {},
      this.banishes = 0,
      this.evoAxis = const {},
      this.potions = 0,
      this.surge = 0,
      this.activeName = '',
      this.rankBonus = const {},
      this.aegis = false,
      this.weaponNodes = const [],
      this.lonePct = 0,
      this.rule = 0,
      this.mainWeaponName = '',
      this.fused = const {},
      this.fusionState = 0,
      this.alwaysIndex = 0,
      this.evoLater = const []});

  /// Weapons whose evolution was put off (§ 13.40).
  final List<String> evoLater;

  /// The maxed-out upgrade it always picks (§ 13.41); null = asks.
  final int alwaysIndex;
  String? get always =>
      alwaysIndex > 0 && alwaysIndex <= SurvivorEngine.alwaysOptions.length
          ? SurvivorEngine.alwaysOptions[alwaysIndex - 1]
          : null;

  /// Fusions (§ 13.40): base → (partner, its elements).
  final Map<WeaponKind, (WeaponKind, Element, Element)> fused;
  final int fusionState;

  /// Fusions made this run, and whether one is waiting.
  int get fusions => fusionState ~/ 2;
  bool get fusionReady => fusionState.isOdd;

  /// The elements a weapon hits with when fused, else null.
  (Element, Element)? fusedElements(WeaponKind w) {
    for (final e in fused.entries) {
      if (e.key == w || e.value.$1 == w) return (e.value.$2, e.value.$3);
    }
    return null;
  }

  /// The weapon it started with (§ 13.33): its own or the one it chose.
  final String mainWeaponName;
  WeaponKind get mainWeapon =>
      WeaponKind.byName(mainWeaponName) ?? def.weapon;

  /// The hero's own rule on the HUD (§ 13.33): Streak stacks, Channel %.
  final int rule;

  /// Tree nodes on its start weapon, and Soloist's bonus in % (§ 13.31).
  final List<String> weaponNodes;
  final int lonePct;

  /// The aegis capstone: one more Mirror and Guard shield (§ 13.27).
  final bool aegis;

  /// The ability on SPACE (§ 13.27): its own or one its tree opened.
  final String activeName;
  ActiveKind get active => ActiveKind.values
          .where((a) => a.name == activeName)
          .firstOrNull ??
      def.active;

  /// Ranks the Altar and the tree add to each weapon's affinity.
  final Map<String, int> rankBonus;

  /// Potions kept for later and overflow damage stacks (§ 13.24).
  final int potions, surge;

  /// Weapon → element index picked at level 5; weapon → evolution axis;
  /// options it can still throw out (§ 13.23).
  final Map<String, int> affinity;

  /// [weapon] picked life steal as its affinity (§ 13.25).
  bool leeches(String weapon) => affinity[weapon] == SurvivorCatalog.leechAffinity;

  /// Rank of [weapon]'s affinity (§ 13.26), 0 without one; [level]
  /// asks what it would be at another weapon level.
  int rank(String weapon, {int? level}) {
    final a = affinity[weapon];
    if (a == null) return 0;
    final same = affinity.entries
        .where((e) => e.value == a && weapons.containsKey(e.key))
        .length;
    final base =
        SurvivorCatalog.affinityRank(level ?? weapons[weapon] ?? 0, same);
    if (base == 0) return 0;
    return (base + (rankBonus[weapon] ?? 0)).clamp(1, SurvivorCatalog.maxRank);
  }

  /// Weapons whose affinity is [index] (an element or life steal).
  int sharing(int index) => affinity.entries
      .where((e) => e.value == index && weapons.containsKey(e.key))
      .length;
  final Map<String, String> evoAxis;
  final int banishes;

  /// Mid dash or roll (drawn with afterimages). A client sets its own
  /// hero's from its prediction.
  bool dashing;

  /// Combos set off and allies raised this run (achievements).
  final int combos, revivesGiven;

  /// Seconds left of the altar's blessing.
  final int blessing;
  final String id, heroId;
  double x, y;
  final double hp, maxHp, revive;
  final bool downed, flip, hurt, invuln, frenzy;
  final int picks, kills, rerolls, revives;

  /// 0 = ready, 1 = just used.
  final double activeCd;
  final List<String> offer;
  final Map<String, int> weapons, passives;
  HeroDef get def => SurvivorCatalog.hero(heroId);
}

class ViewFoe {
  ViewFoe(this.uid, this.def, this.x, this.y, this.hp, this.flash, this.elite,
      this.status);
  final int uid;
  final FoeDef def;
  double x, y;
  final double hp;
  final bool flash, elite;

  /// Bits: 1 fire, 2 frost, 4 shock, 8 echo, 16 frozen, 32 runner,
  /// 64 walks left, 128..1024 elite traits, 2048 aiming, 4096 shield up.
  final int status;
  double get radius => def.radius * (elite ? 1.4 : 1);

  /// Elite traits, one bit per [EliteTrait].
  int get traits => (status >> 7) & 15;
  bool hasTrait(EliteTrait t) => traits & (1 << t.index) != 0;

  /// A shooter about to spit (§ 13.21).
  bool get aiming => status & (1 << 11) != 0;
  bool get shielded => status & (1 << 12) != 0;
}

/// What the screen shows of a boss (§ 13.21).
class ViewBoss {
  const ViewBoss(
      this.weak, this.resist, this.ward, this.phase, this.height, this.immune);
  final Element weak, resist, ward;
  final int phase;

  /// Mid leap: drawn this high above its shadow.
  final double height;

  /// Its altars stand: it takes no damage.
  final bool immune;
}

class ViewShot {
  ViewShot(this.kind, this.x, this.y, this.angle, this.echo, this.el, this.el2,
      [this.id = 0, this.weapon = -1, this.formIndex = -1]);
  final ShotKind kind;

  /// The evolution form of its weapon (§ 13.37), null for none.
  final int formIndex;
  EvoForm? get form => formIndex >= 0 && formIndex < EvoForm.values.length
      ? EvoForm.values[formIndex]
      : null;

  /// The table-built weapon that fired it (§ 13.30), -1 for others.
  final int weapon;
  double x, y, angle;

  /// Same shot across snapshots (0 = unknown), for client smoothing.
  final int id;
  final bool echo;
  final Element el, el2;
}
