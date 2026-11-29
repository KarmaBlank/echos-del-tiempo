import '../data/biomes_catalog.dart';
import '../data/mine_catalog.dart';
import '../data/world_events_catalog.dart';
import '../models/world_save.dart';
import 'mining_rules.dart';
import 'world_event_rules.dart';

/// Something a rumor points at inside a mine: tile [index] of [place].
typedef RumorFind = ({String place, int index});

/// Where the rumors a player heard point (docs/specs/world_events.md
/// § 3.6.1). Pure: the host picks and stores, everyone reads.
abstract final class RumorRules {
  /// `params.find` of a rumor: what it promises in the biome's mines.
  static const relic = 1, vein = 2;

  static String encode(RumorFind f) => '${f.place}#${f.index}';

  static RumorFind? decode(String? raw) {
    final at = raw?.lastIndexOf('#') ?? -1;
    if (at <= 0) return null;
    final i = int.tryParse(raw!.substring(at + 1));
    return i == null || i < 0 ? null : (place: raw.substring(0, at), index: i);
  }

  static bool _is(String code, int find) =>
      find == relic ? code == MineTile.relic : MineTile.veins.contains(code);

  /// Picks what [action] promises: the shallowest level of the biome's
  /// mines that still has one, stable by [uid]. A relic that no level has
  /// is buried in place of an untouched vein. `null` = nothing to mark.
  static (RumorFind, TownState)? pick(
      TownState town, EventNpcAction action, String uid, String? worldId) {
    final find = action.param('find').round();
    final lay = biomeLayout(action.target);
    if (lay == null || (find != relic && find != vein)) return null;
    final mines = MiningRules.entrances(lay).length;
    final salt = uid.codeUnits.fold(0, (a, c) => (a * 31 + c) & 0xffffff);

    List<RumorFind> all(int level, bool Function(String code) ok) {
      final out = <RumorFind>[];
      for (var m = 0; m < mines; m++) {
        final place = MiningRules.placeOf(lay.id, m, level);
        final lvl = MiningRules.level(place, worldId: worldId);
        if (lvl == null) continue;
        final rows = MiningRules.rowsOf(lvl, town.mine(place));
        for (var i = 0; i < lvl.width * lvl.height; i++) {
          if (ok(rows[i ~/ lvl.width][i % lvl.width])) {
            out.add((place: place, index: i));
          }
        }
      }
      return out;
    }

    for (var l = 0; l < MiningRules.levels; l++) {
      final found = all(l, (c) => _is(c, find));
      if (found.isNotEmpty) return (found[salt % found.length], town);
    }
    if (find != relic) return null;
    for (var l = 0; l < MiningRules.levels; l++) {
      final veins = all(l, MineTile.veins.contains);
      if (veins.isEmpty) continue;
      final f = veins[salt % veins.length];
      final st = town.mine(f.place);
      return (
        f,
        town.withMine(
            f.place,
            st.copyWith(
                grown: {...st.grown, f.index: MineTile.relic},
                opened: {...st.opened}..remove(f.index))),
      );
    }
    return null;
  }

  /// What the running rumors [player] heard point at in the mines, while
  /// it is still there.
  static List<RumorFind> finds(
      TownState town, String player, String? worldId,
      [WorldEventsConfig? cfg]) {
    final c = cfg ?? kWorldEvents;
    final s = town.events;
    final out = <RumorFind>[];
    for (final a in s.active) {
      final d = c.def(a.def);
      if (d == null) continue;
      for (var i = 0; i < d.actions.length; i++) {
        if (!s.doneBy(a.uid, i, player)) continue;
        final f = decode(s.finds[WorldEventsState.doneKey(a.uid, i)]);
        final lvl =
            f == null ? null : MiningRules.level(f.place, worldId: worldId);
        if (f == null || lvl == null || f.index >= lvl.width * lvl.height) {
          continue;
        }
        final (x, y) = lvl.xy(f.index);
        final code = MiningRules.tileAt(lvl, town.mine(f.place), x, y);
        if (_is(code, d.actions[i].param('find').round())) out.add(f);
      }
    }
    return out;
  }

  /// Rift portals at [biome] the player was told about (px).
  static List<(double, double)> rifts(
      TownState town, String player, String biome,
      [WorldEventsConfig? cfg]) {
    final c = cfg ?? kWorldEvents;
    final s = town.events;
    final told = s.active.any((a) {
      final d = c.def(a.def);
      return d != null &&
          [for (var i = 0; i < d.actions.length; i++) i].any((i) =>
              d.actions[i].kind == EventActionKind.rumor &&
              d.actions[i].target == EventNpcAction.rift &&
              s.doneBy(a.uid, i, player) &&
              WorldEventRules.rumorPlace(s, d.actions[i], c) == biome);
    });
    if (!told) return const [];
    return [
      for (final a in s.at(biome))
        if (c.def(a.def)?.category == WorldEventCategory.echoPortal &&
            !s.clearedBy(a.uid, player))
          if (WorldEventRules.spot(town, a, c) case final p?) p
    ];
  }

  /// Tile to mark in the mine level [place] on the way to [f]: the find
  /// itself, the shaft down or the way up. `null` outside [f]'s mine.
  static (int, int)? guide(RumorFind f, String? place, String? worldId) {
    final to = MiningRules.parse(f.place), here = MiningRules.parse(place);
    if (to == null || here == null) return null;
    if (to.$1 != here.$1 || to.$2 != here.$2) return null;
    final lvl = MiningRules.level(place, worldId: worldId);
    if (lvl == null) return null;
    if (to.$3 == here.$3) return lvl.xy(f.index);
    return to.$3 > here.$3 ? lvl.shaft : lvl.exit;
  }
}
