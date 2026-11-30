import 'dart:convert';

import 'package:echos_del_tiempo/game_engine/data/biomes_catalog.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/renown.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_engine.dart';
import 'package:echos_del_tiempo/game_engine/rules/zone_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_test_helpers.dart';

/// Progress belongs to the world, not to the character (worldgen.md § 6.4).
void main() {
  PlayerProfile hero(String name, {int zone = 1}) =>
      newProfile(name, 'guerrero').copyWith(unlockedZone: zone);

  (WorldEngine, SessionWorld) open(TownState town, List<PlayerProfile> who) {
    final we = WorldEngine(sessionEngine(freeMovement: true, zones: true));
    final w = we.create(
        we.engine.setWorld(we.engine.create(), 'w1', 'W', town: town).state);
    for (final (i, p) in who.indexed) {
      we.addPlayer(w, 'p$i', p);
    }
    return (we, w);
  }

  TownState reload(TownState t) => TownState.fromJson(
      jsonDecode(jsonEncode(t.toJson())) as Map<String, Object?>);

  test('a level 1 guest goes wherever the world of the host got to', () {
    final (we, w) = open(
        const TownState(openZone: 5), [hero('Host', zone: 5), hero('Guest')]);
    expect(we.apply(w, 'p1', const ProposeMissionAction('z5')), isNotNull);
    expect(w.sessionOf('p1')!.mission!.zone, 5);
    expect(w.sessionOf('p1')!.players['p1']!.profile.unlockedZone, 1,
        reason: 'their record is their own');
  });

  test('a guest travels to the biomes of the world, not to their own', () {
    final (we, w) =
        open(const TownState(openZone: 3), [hero('Host'), hero('Guest')]);
    expect(we.apply(w, 'p1', const TravelAction(kRuinas)), isNotNull);
    final (we2, w2) =
        open(const TownState(openZone: 1), [hero('Host', zone: 10)]);
    expect(we2.apply(w2, 'p0', const TravelAction(kRuinas)), isNull);
  });

  test('an advanced character opens nothing in a new world', () {
    final book = WorldBook().create('New', WorldLabel.solitario,
        now: DateTime(2026), id: 'n');
    expect(book.worlds.single.town.openZone, 1);
    final (we, w) = open(book.worlds.single.town, [hero('Host', zone: 10)]);
    expect(we.apply(w, 'p0', const ProposeMissionAction('z2')), isNull);
    expect(we.apply(w, 'p0', const ProposeMissionAction('m1')), isNotNull);
  });

  test('an old world takes the zone of its owner once; guests add nothing',
      () {
    final (_, w) =
        open(const TownState(), [hero('Host', zone: 4), hero('G', zone: 9)]);
    expect(w.town.town.openZone, 4);
    // Saved: another character of the owner does not change it.
    final saved = reload(w.town.town);
    expect(saved.openZone, 4);
    final (_, again) = open(saved, [hero('Alt', zone: 8)]);
    expect(again.town.town.openZone, 4);
    // What the world beat counts too, even with a new character.
    final (_, beat) = open(
        const TownState(renown: RenownState(zones: {1, 2, 5})),
        [hero('Alt')]);
    expect(beat.town.town.openZone, 6);
  });

  test('never below what the world beat nor over the last zone', () {
    expect(ZoneRules.worldZone(const TownState(openZone: 1)), 1);
    expect(
        ZoneRules.worldZone(const TownState(
            openZone: 2, renown: RenownState(zones: {1, 2, 3}))),
        4);
    expect(
        ZoneRules.worldZone(
            const TownState(openZone: 10, renown: RenownState(zones: {10}))),
        10);
  });

  test('an open zone reaches every room', () {
    final (we, w) =
        open(const TownState(openZone: 1), [hero('Host'), hero('Guest')]);
    expect(we.apply(w, 'p0', const ProposeMissionAction('m1')), isNotNull);
    final key = w.roomOf('p0')!;
    expect(key, isNot(w.roomOf('p1')));
    expect(we.apply(w, 'p1', const ProposeMissionAction('z2')), isNull);
    we.setAll(w, (s) => s.copy()..town = s.town.copyWith(openZone: 2));
    expect(w.town.town.openZone, 2);
    expect(we.apply(w, 'p1', const ProposeMissionAction('z2')), isNotNull);
  });
}
