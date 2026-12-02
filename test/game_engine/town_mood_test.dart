import 'package:echos_del_tiempo/game_engine/models/localized_text.dart';
import 'package:echos_del_tiempo/game_engine/models/renown.dart';
import 'package:echos_del_tiempo/game_engine/models/session_action.dart';
import 'package:echos_del_tiempo/game_engine/models/world_event.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/renown_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/resident_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/town_mood_rules.dart';
import 'package:echos_del_tiempo/game_engine/serialization/action_json.dart';
import 'package:flutter_test/flutter_test.dart';

/// The town mood (docs/specs/town_mood.md).
void main() {
  final t = TownMoodRules.t;
  int start() => t.i('moodStart');

  const ilda = ResidentState('ilda',
      invited: true, house: 2, request: ResidentRequest.faro, requestDay: 1);

  test('what nobody accepted never lowers the mood', () {
    var r = ilda;
    for (var day = 2; day < 40; day++) {
      r = TownMoodRules.onDay(r, day);
    }
    expect(TownMoodRules.moodOf(r), start());
    expect(r.unhappy, isFalse);
  });

  test('accepted and overdue: it drops every day until it is met', () {
    final a = TownMoodRules.accept(ilda, 3, order: false)!;
    expect(TownMoodRules.accept(a, 4, order: false), isNull);
    expect(TownMoodRules.daysLeft(a, 3, order: false),
        t.i('moodRequestDays'));
    var r = a;
    final due = 3 + t.i('moodRequestDays');
    for (var day = 4; day <= due; day++) {
      r = TownMoodRules.onDay(r, day);
    }
    expect(TownMoodRules.moodOf(r), start(), reason: 'still on time');
    r = TownMoodRules.onDay(r, due + 1);
    expect(TownMoodRules.moodOf(r), start() - t.i('moodOverdue'));
    expect(r.why, [TownMoodRules.whyOverdueRequest]);
    // Met: up, the acceptance goes away, then back toward the start.
    final met = ResidentRules.fulfill(r, due + 2);
    expect(met.reqAccepted, 0);
    expect(TownMoodRules.moodOf(met),
        start() - t.i('moodOverdue') + t.i('moodRequest'));
    var back = met;
    for (var d = 0; d < 20; d++) {
      back = TownMoodRules.onDay(back, due + 3 + d);
    }
    expect(TownMoodRules.moodOf(back), start());
  });

  test('a long sad streak costs one benefit tier, and it recovers', () {
    var r = TownMoodRules.accept(ilda, 1, order: false)!;
    var day = 1 + t.i('moodRequestDays') + 1;
    while (TownMoodRules.level(r) != MoodLevel.sad) {
      r = TownMoodRules.onDay(r, day++);
    }
    for (var i = 1; i < t.i('moodSadDays'); i++) {
      r = TownMoodRules.onDay(r, day++);
    }
    expect(r.unhappy, isTrue);
    expect(ResidentRules.tier(r),
        ResidentRules.tier(r.copyWith(unhappy: false)) - 1);
    r = ResidentRules.fulfill(r, day);
    while (TownMoodRules.level(r) == MoodLevel.sad) {
      r = TownMoodRules.onDay(r, ++day);
    }
    expect(r.unhappy, isFalse);
    expect(r.sad, 0);
  });

  test('evil rumors: an echo rift left open', () {
    const ev = WorldEventsState(active: [
      ActiveWorldEvent('echo_rift', biome: 'abismo', start: 10, end: 20)
    ]);
    const s = TownState(events: ev, residents: {'ilda': ilda});
    expect(TownMoodRules.evilRumors(s, 10), isFalse);
    expect(TownMoodRules.evilRumors(s, 10 + t.i('moodEvilDays')), isTrue);
    final after = TownMoodRules.dayAll(s, 10 + t.i('moodEvilDays'));
    expect(TownMoodRules.moodOf(after.resident('ilda')),
        start() - t.i('moodEvil'));
  });

  test('the town grows one tier at a time, only when content', () {
    // Each resident is worth one point; tiers at 0, 1, 2 and 3 points.
    final cfg = RenownConfig(town: const {TownWeight.resident: 1}, townTiers: [
      for (var i = 0; i < 4; i++) RenownTier(i, LocalizedText('T$i')),
    ]);
    TownState town(List<int> moods, {int? reached}) => TownState(
        renown: RenownState(tierReached: reached),
        residents: {
          for (final (i, m) in moods.indexed)
            'n$i': ResidentState('n$i', invited: true, mood: m),
        });
    // Old save: starts where its points are (3 residents = tier 3).
    expect(TownMoodRules.grow(town([0, 0, 0]), cfg).renown.tierReached, 3);
    // Held at 1 while they are sad.
    final sad = town([0, 0, 0], reached: 1);
    expect(TownMoodRules.held(sad, cfg), isTrue);
    expect(TownMoodRules.grow(sad, cfg).renown.tierReached, 1);
    expect(RenownRules.townTier(sad, cfg).index, 1);
    // Content on average (one sad is fine): one step a day.
    final ok = town([10, 80, 80], reached: 1);
    final d1 = TownMoodRules.grow(ok, cfg);
    expect(d1.renown.tierReached, 2);
    expect(TownMoodRules.grow(d1, cfg).renown.tierReached, 3);
    // Never down.
    expect(TownMoodRules.grow(town([0], reached: 3), cfg).renown.tierReached,
        3);
  });

  test('no residents: the town is content', () {
    expect(TownMoodRules.canGrow(const TownState()), isTrue);
  });

  test('save round trip; the old "descontento" is dropped', () {
    final r = ilda.copyWith(
        mood: 33,
        sad: 2,
        reqAccepted: 4,
        orderAccepted: 5,
        unhappy: true,
        why: [TownMoodRules.whyEvil]);
    expect(ResidentState.fromJson(r.toJson()), r);
    final old = {...ilda.toJson(), 'u': true};
    expect(ResidentState.fromJson(old)!.unhappy, isFalse);
    const rn = RenownState(tierReached: 2);
    expect(RenownState.fromJson(rn.toJson()), rn);
    expect(RenownState.fromJson(const RenownState().toJson()).tierReached,
        isNull);
  });

  test('ACCEPTAR travels', () {
    const a = TownAction(TownOp.accept, id: 'ilda', n: 1);
    final back = ActionJson.fromJson(ActionJson.toJson(a)) as TownAction;
    expect(back.op, TownOp.accept);
    expect(back.n, 1);
  });
}
