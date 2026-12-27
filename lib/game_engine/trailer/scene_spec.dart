import 'dart:convert';

import '../models/sky.dart';

/// A recording scene (docs/specs/scene_director.md § 2): what world to
/// stage and what the pilot plays. Dev tool only (trailer build).
class SceneSpec {
  const SceneSpec({
    required this.id,
    this.season,
    this.hour,
    this.weather,
    this.town = SceneTown.keep,
    this.place = ScenePlace.town,
    this.zoom,
    this.start,
    this.noclip = false,
    this.mineLit = true,
    this.instantDig = false,
    this.mineFresh = true,
    this.helpers = 0,
    this.bombs = 0,
    this.boss,
    this.party = const [],
    this.ult,
    this.menu = false,
    this.scale,
    this.atDoor = false,
    this.script = const [],
  });

  final String id;
  final Season? season;

  /// Fraction of the full day (held while the scene runs).
  final double? hour;
  final Weather? weather;
  final SceneTown town;
  final ScenePlace place;
  final double? zoom;

  /// Start tile; in town it is relative to the fountain (same frame for
  /// every town preset, § 3).
  final (int, int)? start;
  final bool noclip;
  final bool mineLit, instantDig;

  /// The mine level as never dug (§ 4): rock all around the entrance.
  final bool mineFresh;
  final int helpers, bombs;
  final String? boss;

  /// Boss scenes: classes of the AI allies that join the fight.
  final List<String> party;

  /// Index in [party] of the only companion whose ULT is filled, -1 for
  /// the player; null fills the whole party.
  final int? ult;

  /// Boss scenes: the player picks actions in the command menu on
  /// camera instead of fighting on auto (scene_director.md § 4).
  final bool menu;

  /// Whole screen px per world px: (landscape, portrait) windows (§ 5).
  final (int, int)? scale;

  /// Town scenes: starts in front of the player house's door
  /// (`"start": "door"`), as just stepped out.
  final bool atDoor;
  final List<SceneStep> script;

  static SceneSpec parse(String source) {
    final raw = jsonDecode(source);
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('scene: the root must be an object');
    }
    return fromJson(raw);
  }

  static SceneSpec fromJson(Map<String, dynamic> j) {
    final id = j['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('scene: "id" is required');
    }
    final mine = (j['mine'] as Map<String, dynamic>?) ?? const {};
    return SceneSpec(
      id: id,
      season: _enum(j['season'], _seasons, 'season'),
      hour: (j['hour'] as num?)?.toDouble().clamp(0.0, 1.0),
      weather: _enum(j['weather'], _weathers, 'weather'),
      town: _enum(j['town'], SceneTown.values.asNameMap(), 'town') ??
          SceneTown.keep,
      place: _enum(j['place'], ScenePlace.values.asNameMap(), 'place') ??
          ScenePlace.town,
      zoom: (j['zoom'] as num?)?.toDouble(),
      start: j['start'] == 'door' ? null : _tile(j['start']),
      atDoor: j['start'] == 'door',
      scale: _tile(j['scale']),
      noclip: j['noclip'] == true,
      mineLit: mine['lit'] != false,
      instantDig: mine['instantDig'] == true,
      mineFresh: mine['fresh'] != false,
      helpers: (mine['helpers'] as num?)?.toInt() ?? 0,
      bombs: (mine['bombs'] as num?)?.toInt() ?? 0,
      boss: j['boss'] as String?,
      party: [for (final c in (j['party'] as List? ?? const [])) c as String],
      ult: (j['ult'] as num?)?.toInt(),
      menu: j['menu'] == true,
      script: [
        for (final s in (j['script'] as List?) ?? const [])
          SceneStep.fromJson(s as Map<String, dynamic>),
      ],
    );
  }

  static const _seasons = {
    'spring': Season.spring,
    'summer': Season.summer,
    'autumn': Season.autumn,
    'winter': Season.winter,
  };

  static const _weathers = {
    'clear': Weather.despejado,
    'rain': Weather.lluvia,
    'storm': Weather.tormenta,
    'snow': Weather.snow,
    'fog': Weather.fog,
  };

  static T? _enum<T>(Object? v, Map<String, T> names, String field) {
    if (v == null) return null;
    final out = names[v];
    if (out == null) {
      throw FormatException(
          'scene: "$field" must be one of ${names.keys.join(', ')}, not $v');
    }
    return out;
  }
}

(int, int)? _tile(Object? v) {
  if (v == null) return null;
  if (v is List && v.length == 2 && v[0] is num && v[1] is num) {
    return ((v[0] as num).toInt(), (v[1] as num).toInt());
  }
  throw FormatException('scene: a tile is [x, y], not $v');
}

enum SceneTown { keep, small, big, day }

enum ScenePlace { town, mine, boss, dungeon }

enum StepKind {
  walk,
  go,
  wait,
  face,
  farm,
  water,
  harvest,
  pet,
  dig,
  bomb,
  slash,
  fish,
  paint,
  open,
  press,
  hunt,
  loop
}

/// One pilot step (§ 6).
class SceneStep {
  const SceneStep(this.kind,
      {this.tiles = const [], this.seconds = 0, this.n = 1, this.arg});

  final StepKind kind;
  final List<(int, int)> tiles;
  final double seconds;
  final int n;

  /// `face`: up/down/left/right; `farm`: hoe/seed/can; `paint`: path
  /// material; `open`: panel; `press`: widget key or `text:` label.
  final String? arg;

  static SceneStep fromJson(Map<String, dynamic> j) {
    if (j.length != 1 && !(j.length == 2 && j.containsKey('hand'))) {
      throw FormatException('scene: a step has one action, not $j');
    }
    final key = j.keys.firstWhere((k) => k != 'hand');
    final kind = StepKind.values.asNameMap()[key];
    if (kind == null) throw FormatException('scene: unknown step "$key"');
    final v = j[key];
    return switch (kind) {
      StepKind.walk ||
      StepKind.go ||
      StepKind.water ||
      StepKind.paint ||
      StepKind.harvest =>
        SceneStep(kind,
            tiles: [for (final t in v as List) _tile(t)!],
            arg: j['hand'] as String?),
      StepKind.wait => SceneStep(kind, seconds: (v as num).toDouble()),
      StepKind.face ||
      StepKind.open ||
      StepKind.press =>
        SceneStep(kind, arg: v as String),
      StepKind.hunt => SceneStep(kind, n: (v as num).toInt()),
      StepKind.pet => SceneStep(kind, n: v is num ? v.toInt() : 1),
      StepKind.farm || StepKind.dig => SceneStep(kind,
          n: (v as num).toInt(), arg: j['hand'] as String?),
      _ => SceneStep(kind),
    };
  }
}
