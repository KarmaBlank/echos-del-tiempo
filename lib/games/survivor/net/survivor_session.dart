import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import '../../../netcode/protocol/protocol_net_session.dart'
    show LossyPeerLink, PeerLink;
import '../engine/survivor_catalog.dart';
import '../engine/survivor_engine.dart';
import '../engine/survivor_layout.dart';
import '../engine/survivor_view.dart';
import 'snapshot_buffer.dart';

export '../../../netcode/protocol/protocol_net_session.dart' show PeerLink;

/// How rooms are opened and joined (§ 8.1). The P2P implementation reuses
/// the WebRTC + Firestore-signaling transport of the RPG; tests use an
/// in-memory one. The game never knows which.
abstract interface class SurvivorTransport {
  /// Host: creates a room and returns its code; [onPeer] gets each link.
  Future<String> open(void Function(PeerLink link) onPeer);

  /// Client: joins room [code].
  Future<PeerLink> join(String code);

  Future<void> close();
}

/// Error with a text key for the player (`ui.survivor.net.*`).
class SurvivorNetError implements Exception {
  const SurvivorNetError(this.key, [this.detail = '']);
  final String key;
  final String detail;
  @override
  String toString() => '$key $detail';
}

/// The local player before joining a room.
class LocalPlayer {
  const LocalPlayer(
      {required this.name,
      required this.heroId,
      this.meta = const {},
      this.locked = const {}});
  final String name;
  final String heroId;
  final Map<String, int> meta;

  /// Weapons this player has not unlocked (achievements, § 13.13).
  final Set<String> locked;
}

class LobbySeat {
  LobbySeat(this.id, this.name, this.heroId, this.meta,
      [this.locked = const {}]);
  final String id;
  final String name;
  String heroId;
  Map<String, int> meta;
  Set<String> locked;

  /// Marked READY in the room (§ 13.22). Cleared when a run starts.
  bool ready = false;
}

/// Altar upgrades sent by a player, clamped to what exists.
Map<String, int> parseMeta(Object? raw) => {
      if (raw is Map)
        for (final e in raw.entries)
          if (MetaPerk.byName('${e.key}') case final perk?)
            if (e.value is int) perk.name: (e.value as int).clamp(0, perk.maxLevel),
      if (raw is Map)
        for (final e in raw.entries)
          if (_treeKey('${e.key}') && e.value is int && (e.value as int) >= 1)
            '${e.key}': (e.value as int).clamp(1, 5),
    };

/// Tree nodes (`t:<node>`) and the equipped ability (`act:<ability>`),
/// § 13.27: only real ones.
bool _treeKey(String k) =>
    (k.startsWith('t:') && TreeNode.byName(k.substring(2)) != null) ||
    (k.startsWith('act:') &&
        ActiveKind.values.any((a) => a.name == k.substring(4))) ||
    // § 13.33: the Marksman's chosen weapon.
    (k.startsWith('sw:') &&
        SurvivorCatalog.marksmanWeapons.any((w) => w.name == k.substring(3)));

/// Locked weapons sent by a player, only real ones.
Set<String> parseLocked(Object? raw) => {
      if (raw is List)
        for (final w in raw)
          if (WeaponKind.byName('$w') != null || PassiveKind.byName('$w') != null)
            '$w'
    };

enum SessionPhase { lobby, playing, closed }

/// Protocol constants (§ 8.2): a different game or version is rejected.
abstract final class SurvivorWire {
  static const game = 'vigil';
  static const version = 19;
  static const snapshotHz = 15.0;

  /// A link with this many bytes still queued skips snapshots until it
  /// drains (§ 13.19).
  static const maxQueued = 48 * 1024;
  static const helloTimeout = Duration(seconds: 10);
}

/// What the screen talks to: host and client behave the same for it.
abstract class SurvivorSession {
  bool get isHost;
  String get localId;
  String? get roomCode;
  SessionPhase get phase;
  List<LobbySeat> get seats;

  /// Latest state to draw (null in the lobby). Its `marks` are only the
  /// new ones since the previous [update].
  SurvivorView? get view;

  /// Set when the connection ends: a `ui.survivor.net.*` key.
  String? get error;

  void chooseHero(String heroId);

  /// Marks this player ready (or not) in the room.
  void setReady(bool on);
  void setInput(double x, double y);

  /// Where the mouse points from the hero, for a weapon aimed by hand
  /// (§ 13.33). (0, 0) = no aim.
  void setAim(double x, double y);
  void pick(int index);
  void useActive();
  void reroll();

  /// Always takes [option] when everything is maxed (§ 13.41); null asks.
  void setAlways(String? option);

  /// Drinks one of the hero's kept potions (§ 13.24).
  void drinkPotion();

  /// Trapper and Engineer (§ 13.34): place a ready mine or turret
  /// ([dx], [dy] in world units from the hero).
  void place(double dx, double dy);

  /// Throws out option [index] of the offer for the rest of the run.
  void banish(int index);

  /// Pauses ([on]) or resumes the whole room; anyone can do both.
  void setPaused(bool on);

  /// Points at a world spot for the whole party (mouse button 3).
  void ping(double x, double y);

  /// Map of the next run (host picks; clients only see it).
  int get mapIndex;
  void chooseMap(int index);

  /// Vigil level of the next run (§ 13.14; host picks).
  int get tier;
  void chooseTier(int tier);

  /// Host only: starts a run (from the lobby or after one ends).
  void start();

  /// Host only, after a run ends: everyone goes back to the room to pick
  /// hero, map and level again (§ 13.15).
  void backToLobby();

  /// Sends this player's altar and unlocks again (they change after a
  /// run).
  void refreshMe(Map<String, int> meta, Set<String> locked);

  /// Call once per frame.
  void update(double dt);

  Future<void> leave();
}

// ======================================================================
// Host
// ======================================================================

/// Authoritative side: runs [SurvivorEngine] and sends snapshots (§ 8).
/// With no transport it is a solo run with no network at all.
class SurvivorHost implements SurvivorSession {
  SurvivorHost(this._local, {SurvivorTransport? transport, int? seed})
      : _transport = transport,
        _seed = seed ?? DateTime.now().millisecondsSinceEpoch {
    seats.add(LobbySeat(
        hostId, _local.name, _local.heroId, _local.meta, _local.locked));
  }

  static const hostId = 'h';
  final LocalPlayer _local;
  final SurvivorTransport? _transport;
  int _seed;
  final _links = <String, PeerLink>{};
  final _subs = <StreamSubscription<String>>[];
  int _nextPeer = 1;

  SurvivorEngine? engine;
  @override
  final seats = <LobbySeat>[];
  @override
  SessionPhase phase = SessionPhase.lobby;
  @override
  SurvivorView? view;
  @override
  String? error;
  @override
  String? roomCode;
  @override
  bool get isHost => true;
  @override
  String get localId => hostId;

  int _localMark = 0;
  double _sendClock = 0;
  final _clock = Stopwatch()..start();
  final _markWindow = <int>[];
  int _sent = 0;
  @override
  int mapIndex = 0;
  @override
  int tier = 0;

  /// Opens the room (no-op for a solo run).
  Future<void> open() async {
    final t = _transport;
    if (t == null) return;
    try {
      roomCode = await t.open(_onPeer);
    } on Object catch (e) {
      throw SurvivorNetError('ui.survivor.net.create_failed', '$e');
    }
  }

  void _onPeer(PeerLink link) {
    String? id;
    final timer = Timer(SurvivorWire.helloTimeout, () {
      if (id == null) unawaited(link.close());
    });
    late StreamSubscription<String> sub;
    sub = link.incoming.listen((raw) {
      final m = _decode(raw);
      if (m == null) return;
      if (id == null) {
        timer.cancel();
        id = _hello(link, m);
        if (id == null) unawaited(link.close());
        return;
      }
      _onMessage(id!, m);
    }, onDone: () {
      timer.cancel();
      _subs.remove(sub);
      final who = id;
      if (who != null) _dropPeer(who);
    });
    _subs.add(sub);
  }

  /// Validates a `hello` and gives the peer its seat (§ 8.2).
  String? _hello(PeerLink link, Map<String, Object?> m) {
    void reject(String why) =>
        link.send(jsonEncode({'t': 'reject', 'r': why}));
    if (m['t'] != 'hello' ||
        m['g'] != SurvivorWire.game ||
        m['v'] != SurvivorWire.version) {
      reject('ui.survivor.net.wrong_game');
      return null;
    }
    if (phase != SessionPhase.lobby) {
      reject('ui.survivor.net.in_progress');
      return null;
    }
    if (seats.length >= SurvivorCatalog.maxPlayers) {
      reject('ui.survivor.net.room_full');
      return null;
    }
    final id = 'p${_nextPeer++}';
    final name = '${m['n'] ?? ''}'.trim();
    seats.add(LobbySeat(
        id,
        name.isEmpty ? id : name.substring(0, math.min(14, name.length)),
        SurvivorCatalog.hero('${m['h']}').id,
        parseMeta(m['m']),
        parseLocked(m['lk'])));
    _links[id] = link;
    link.send(jsonEncode({'t': 'welcome', 'id': id}));
    _sendLobby();
    return id;
  }

  void _onMessage(String id, Map<String, Object?> m) {
    switch (m['t']) {
      case 'hero':
        if (phase == SessionPhase.lobby) {
          _seat(id)?.heroId = SurvivorCatalog.hero('${m['h']}').id;
          _sendLobby();
        }
      case 'rd':
        if (phase == SessionPhase.lobby) {
          _seat(id)?.ready = m['on'] == true;
          _sendLobby();
        }
      case 'me':
        if (engine?.status != RunStatus.running) {
          _seat(id)
            ?..meta = parseMeta(m['m'])
            ..locked = parseLocked(m['lk']);
        }
      case 'in':
        final x = m['x'], y = m['y'];
        if (x is num && y is num) {
          engine?.setInput(id, x.toDouble(), y.toDouble());
        }
        final ax = m['ax'], ay = m['ay'];
        if (ax is num && ay is num) {
          engine?.setAim(id, ax.toDouble(), ay.toDouble());
        }
      case 'pick':
        final i = m['i'];
        if (i is int) engine?.pick(id, i);
      case 'act':
        engine?.useActive(id);
      case 'pz':
        engine?.setPaused(id, m['on'] == true);
      case 'pg':
        final x = m['x'], y = m['y'];
        if (x is num && y is num) engine?.ping(id, x.toDouble(), y.toDouble());
      case 'al':
        final o = m['o'];
        engine?.setAlways(id, o is String ? o : null);
      case 'rr':
        engine?.reroll(id);
      case 'bn':
        final i = m['i'];
        if (i is int) engine?.banish(id, i);
      case 'po':
        engine?.drinkPotion(id);
      case 'pl':
        final x = m['x'], y = m['y'];
        if (x is num && y is num) engine?.place(id, x.toDouble(), y.toDouble());
    }
  }

  void _dropPeer(String id) {
    _links.remove(id);
    seats.removeWhere((s) => s.id == id);
    engine?.removePlayer(id);
    _sendLobby();
  }

  LobbySeat? _seat(String id) {
    for (final s in seats) {
      if (s.id == id) return s;
    }
    return null;
  }

  void _sendLobby() => _sendAll({
        't': 'lobby',
        'ph': phase.index,
        'mp': mapIndex,
        'tr': tier,
        's': [
          for (final s in seats) [s.id, s.name, s.heroId, s.ready ? 1 : 0]
        ],
      });

  void _sendAll(Map<String, Object?> m) {
    if (_links.isEmpty) return;
    final text = jsonEncode(m);
    for (final l in _links.values) {
      l.send(text);
    }
  }

  @override
  void chooseHero(String heroId) {
    if (phase != SessionPhase.lobby) return;
    seats.first.heroId = SurvivorCatalog.hero(heroId).id;
    _sendLobby();
  }

  @override
  void setReady(bool on) {
    if (phase != SessionPhase.lobby) return;
    seats.first.ready = on;
    _sendLobby();
  }

  @override
  void setInput(double x, double y) => engine?.setInput(hostId, x, y);

  @override
  void setAim(double x, double y) => engine?.setAim(hostId, x, y);

  @override
  void pick(int index) => engine?.pick(hostId, index);

  @override
  void useActive() => engine?.useActive(hostId);

  @override
  void drinkPotion() => engine?.drinkPotion(hostId);

  @override
  void place(double dx, double dy) => engine?.place(hostId, dx, dy);

  @override
  void setPaused(bool on) => engine?.setPaused(hostId, on);
  @override
  void ping(double x, double y) => engine?.ping(hostId, x, y);

  @override
  void reroll() => engine?.reroll(hostId);

  @override
  void setAlways(String? option) => engine?.setAlways(hostId, option);

  @override
  void banish(int index) => engine?.banish(hostId, index);

  @override
  void chooseMap(int index) {
    if (phase == SessionPhase.playing && engine?.status == RunStatus.running) {
      return;
    }
    mapIndex = index.clamp(0, SurvivorCatalog.maps.length - 1);
    _sendLobby();
  }

  @override
  void chooseTier(int value) {
    if (phase == SessionPhase.playing && engine?.status == RunStatus.running) {
      return;
    }
    tier = value.clamp(0, SurvivorCatalog.maxTier);
    _sendLobby();
  }

  @override
  void start() {
    if (phase == SessionPhase.closed) return;
    if (phase == SessionPhase.playing &&
        engine?.status == RunStatus.running) {
      return;
    }
    engine = SurvivorEngine(heroes: {
      for (final s in seats)
        s.id: PlayerSetup(s.heroId, meta: s.meta, locked: s.locked)
    }, seed: _seed++ & 0x3fffffff, map: mapIndex, tier: tier);
    _localMark = 0;
    _markWindow.clear();
    phase = SessionPhase.playing;
    for (final s in seats) {
      s.ready = false;
    }
    _sendLobby();
  }

  @override
  void backToLobby() {
    if (phase != SessionPhase.playing || engine?.status == RunStatus.running) {
      return;
    }
    engine = null;
    view = null;
    phase = SessionPhase.lobby;
    _sendLobby();
  }

  @override
  void refreshMe(Map<String, int> meta, Set<String> locked) {
    seats.first
      ..meta = meta
      ..locked = locked;
  }

  @override
  void update(double dt) {
    final e = engine;
    if (e == null || phase != SessionPhase.playing) return;
    e.step(dt);
    final snap = e.toSnapshot(sinceMark: _localMark);
    _localMark = e.markCount;
    view = SurvivorView.fromJson(snap);
    _sendClock += dt;
    if (_links.isNotEmpty &&
        _sendClock >= 1 / SurvivorWire.snapshotHz) {
      _sendClock = 0;
      _sendSnapshots(e);
    }
  }

  /// One snapshot per player, of what is near its hero, on the lossy
  /// lane (§ 13.19). Marks of the last three sends ride along, so a lost
  /// snapshot doesn't lose damage numbers or sounds.
  void _sendSnapshots(SurvivorEngine e) {
    final since = _markWindow.isEmpty ? 0 : _markWindow.first;
    final stamp = _clock.elapsedMilliseconds;
    for (final MapEntry(key: id, value: link) in _links.entries) {
      if (link is LossyPeerLink && link.queued > SurvivorWire.maxQueued) {
        continue;
      }
      final p = e.players[id];
      final snap = e.toSnapshot(
          sinceMark: since,
          viewX: p?.x,
          viewY: p?.y,
          withGems: _sent.isEven)
        ..['q'] = stamp;
      final text = jsonEncode(snap);
      if (link is LossyPeerLink) {
        link.sendLossy(text);
      } else {
        link.send(text);
      }
    }
    _markWindow.add(e.markCount);
    if (_markWindow.length > 2) _markWindow.removeAt(0);
    _sent++;
  }

  @override
  Future<void> leave() async {
    phase = SessionPhase.closed;
    for (final s in [..._subs]) {
      await s.cancel();
    }
    for (final l in _links.values) {
      await l.close();
    }
    _links.clear();
    await _transport?.close();
  }
}

// ======================================================================
// Client
// ======================================================================

/// Remote side: sends input, draws the host's snapshots with
/// interpolation and predicts its own hero's movement (§ 8.4).
class SurvivorClient implements SurvivorSession {
  SurvivorClient(this._local, this._transport);

  final LocalPlayer _local;
  final SurvivorTransport _transport;
  PeerLink? _link;
  StreamSubscription<String>? _sub;

  @override
  String localId = '';
  @override
  String? roomCode;
  @override
  bool get isHost => false;
  @override
  SessionPhase phase = SessionPhase.lobby;
  @override
  final seats = <LobbySeat>[];
  @override
  SurvivorView? view;
  @override
  String? error;

  final _buffer = SnapshotBuffer();
  double _inX = 0, _inY = 0, _aimX = 0, _aimY = 0;
  double _faceX = 0, _faceY = 0;

  /// Local dash in course, and a while after it when the host's copy of
  /// our hero is still catching up (no pull-back then).
  double _dashLeft = 0, _dashGrace = 0, _dashVx = 0, _dashVy = 0;
  double? _px, _py;
  double _inputClock = 0;
  bool _inputDirty = false;
  @override
  int mapIndex = 0;
  @override
  int tier = 0;

  Future<void> join(String code) async {
    final c = code.trim().toUpperCase();
    if (c.length < 4) throw const SurvivorNetError('ui.survivor.net.enter_code');
    final PeerLink link;
    try {
      link = await _transport.join(c);
    } on Object catch (e) {
      throw SurvivorNetError('ui.survivor.net.join_failed', '$e');
    }
    _link = link;
    roomCode = c;
    final welcomed = Completer<void>();
    _sub = link.incoming.listen((raw) {
      final m = _decode(raw);
      if (m == null) return;
      if (m['t'] == 'welcome' && !welcomed.isCompleted) {
        localId = '${m['id']}';
        welcomed.complete();
      } else if (m['t'] == 'reject' && !welcomed.isCompleted) {
        welcomed.completeError(SurvivorNetError('${m['r']}'));
      } else {
        _onMessage(m);
      }
    }, onDone: () {
      if (!welcomed.isCompleted) {
        welcomed.completeError(
            const SurvivorNetError('ui.survivor.net.join_failed'));
      }
      if (phase != SessionPhase.closed) {
        phase = SessionPhase.closed;
        error ??= 'ui.survivor.net.lost';
      }
    });
    link.send(jsonEncode({
      't': 'hello',
      'g': SurvivorWire.game,
      'v': SurvivorWire.version,
      'n': _local.name,
      'h': _local.heroId,
      'm': _local.meta,
      'lk': _local.locked.toList(),
    }));
    try {
      await welcomed.future.timeout(SurvivorWire.helloTimeout);
    } on TimeoutException {
      await leave();
      throw const SurvivorNetError('ui.survivor.net.join_failed');
    } on Object {
      await leave();
      rethrow;
    }
  }

  void _onMessage(Map<String, Object?> m) {
    switch (m['t']) {
      case 'lobby':
        seats
          ..clear()
          ..addAll([
            for (final r in (m['s'] as List? ?? const []).whereType<List>())
              if (r.length >= 3)
                LobbySeat('${r[0]}', '${r[1]}', '${r[2]}', const {})
                  ..ready = r.length > 3 && r[3] == 1
          ]);
        final mp = m['mp'];
        if (mp is int) mapIndex = mp.clamp(0, SurvivorCatalog.maps.length - 1);
        final tr = m['tr'];
        if (tr is int) tier = tr.clamp(0, SurvivorCatalog.maxTier);
        final ph = m['ph'];
        if (ph == SessionPhase.lobby.index && phase == SessionPhase.playing) {
          // The host brought everyone back to the room.
          phase = SessionPhase.lobby;
          _buffer.reset();
          view = null;
          _px = _py = null;
        } else if (ph == SessionPhase.playing.index && phase == SessionPhase.lobby) {
          phase = SessionPhase.playing;
          _buffer.reset();
          view = null;
          _px = _py = null;
        } else if (ph == SessionPhase.playing.index &&
            _buffer.newest != null &&
            _buffer.newest!.status != RunStatus.running) {
          // The host started another run.
          _buffer.reset();
          view = null;
          _px = _py = null;
        }
      case 's':
        if (!_buffer.add(SurvivorView.fromJson(m))) return;
        if (phase == SessionPhase.lobby) phase = SessionPhase.playing;
    }
  }

  @override
  void chooseHero(String heroId) =>
      _send({'t': 'hero', 'h': SurvivorCatalog.hero(heroId).id});

  @override
  void banish(int index) => _send({'t': 'bn', 'i': index});

  @override
  void drinkPotion() => _send({'t': 'po'});

  @override
  void place(double dx, double dy) => _send({
        't': 'pl',
        'x': double.parse(dx.toStringAsFixed(1)),
        'y': double.parse(dy.toStringAsFixed(1)),
      });

  @override
  void setReady(bool on) => _send({'t': 'rd', 'on': on});

  @override
  void setInput(double x, double y) {
    if (x == _inX && y == _inY) return;
    _inX = x;
    _inY = y;
    if (x != 0 || y != 0) {
      _faceX = x;
      _faceY = y;
    }
    _inputDirty = true;
  }

  @override
  void setAim(double x, double y) {
    // Small turns aren't worth a message.
    if ((x - _aimX).abs() + (y - _aimY).abs() < 0.08) return;
    _aimX = x;
    _aimY = y;
    _inputDirty = true;
  }

  @override
  void pick(int index) => _send({'t': 'pick', 'i': index});

  @override
  void useActive() {
    _send({'t': 'act'});
    // Dash and roll start here right away, like the host will (§ 1.1).
    final h = _buffer.newest?.hero(localId);
    if (h == null || h.downed || h.activeCd > 0 || _dashLeft > 0) return;
    final kind = h.def.active;
    if (kind != ActiveKind.dash && kind != ActiveKind.roll) return;
    final l = math.sqrt(_faceX * _faceX + _faceY * _faceY);
    final ux = l == 0 ? (h.flip ? -1.0 : 1.0) : _faceX / l;
    final uy = l == 0 ? 0.0 : _faceY / l;
    final (dist, secs) = SurvivorCatalog.dashTravel(kind);
    _dashLeft = secs;
    _dashGrace = secs + 0.35;
    _dashVx = ux * dist / secs;
    _dashVy = uy * dist / secs;
  }

  @override
  void setPaused(bool on) => _send({'t': 'pz', 'on': on});
  @override
  void ping(double x, double y) =>
      _send({'t': 'pg', 'x': x.round(), 'y': y.round()});

  @override
  void reroll() => _send({'t': 'rr'});

  @override
  void setAlways(String? option) => _send({'t': 'al', 'o': option});

  @override
  void chooseMap(int index) {}
  @override
  void chooseTier(int value) {}

  @override
  void start() {}
  @override
  void backToLobby() {}
  @override
  void refreshMe(Map<String, int> meta, Set<String> locked) =>
      _send({'t': 'me', 'm': meta, 'lk': locked.toList()});

  void _send(Map<String, Object?> m) => _link?.send(jsonEncode(m));

  @override
  void update(double dt) {
    _inputClock += dt;
    if (_inputDirty && _inputClock >= 1 / 30) {
      _inputClock = 0;
      _inputDirty = false;
      _send({
        't': 'in',
        'x': double.parse(_inX.toStringAsFixed(2)),
        'y': double.parse(_inY.toStringAsFixed(2)),
        if (_aimX != 0 || _aimY != 0) ...{
          'ax': double.parse(_aimX.toStringAsFixed(2)),
          'ay': double.parse(_aimY.toStringAsFixed(2)),
        },
      });
    }
    final v = _buffer.frame(dt);
    if (v == null) return;
    final me = v.hero(localId);
    final host = _buffer.hostHero(localId);
    if (me != null && host != null) {
      // Where the delayed playback has our hero (orbs circle that spot).
      final hx = me.x, hy = me.y;
      _predict(me, host, dt,
          frozen: v.pausedBy != null || v.pickWait > 0, layout: v.layout);
      // Orbs circle our hero: move them with the predicted hero so they
      // don't trail behind it.
      final ox = me.x - hx, oy = me.y - hy;
      for (final sh in v.shots) {
        if (sh.kind != ShotKind.orb) continue;
        final dx = sh.x - hx, dy = sh.y - hy;
        if (dx * dx + dy * dy > 300 * 300) continue;
        sh.x += ox;
        sh.y += oy;
      }
    }
    view = v;
  }

  /// Own hero: move right away with the input and drift to the host's
  /// position (snap when too far).
  void _predict(ViewHero h, (double, double) host, double dt,
      {bool frozen = false, SurvivorLayout? layout}) {
    final (hostX, hostY) = host;
    var px = _px ?? hostX, py = _py ?? hostY;
    _dashGrace = math.max(0, _dashGrace - dt);
    if (_dashLeft > 0 && !h.downed && !frozen) {
      final t = math.min(dt, _dashLeft);
      _dashLeft -= dt;
      px += _dashVx * t;
      py += _dashVy * t;
      if (layout != null) (px, py) = layout.pushOut(px, py, 7);
    } else if (!h.downed && !frozen) {
      final def = SurvivorCatalog.hero(h.heroId);
      final speed = def.speed * (1 + 0.08 * (h.passives['agility'] ?? 0));
      var ix = _inX, iy = _inY;
      final l = math.sqrt(ix * ix + iy * iy);
      if (l > 1) {
        ix /= l;
        iy /= l;
      }
      px += ix * speed * dt;
      py += iy * speed * dt;
      if (layout != null) (px, py) = layout.pushOut(px, py, 7);
    }
    final dx = hostX - px, dy = hostY - py;
    if (_dashGrace > 0 && !h.downed) {
      // The host is still crossing the same dash a little behind us.
    } else if (dx * dx + dy * dy > 90 * 90 || h.downed) {
      px = hostX;
      py = hostY;
    } else {
      px += dx * math.min(1, dt * 5);
      py += dy * math.min(1, dt * 5);
    }
    _px = px;
    _py = py;
    h.x = px;
    h.y = py;
    h.dashing = _dashLeft > 0;
  }

  @override
  Future<void> leave() async {
    phase = SessionPhase.closed;
    await _sub?.cancel();
    await _link?.close();
    await _transport.close();
  }
}

Map<String, Object?>? _decode(String raw) {
  try {
    final m = jsonDecode(raw);
    return m is Map<String, Object?> ? m : null;
  } on FormatException {
    return null;
  }
}
