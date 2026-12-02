import 'dart:math' as math;

import '../data/renown_catalog.dart';
import '../data/tuning_catalog.dart';
import '../data/world_events_catalog.dart';
import '../models/world_save.dart';
import 'renown_rules.dart';

/// Mood levels (town_mood.md § 1).
enum MoodLevel { sad, normal, content, happy }

/// The town mood (town_mood.md): residents must be content for the town
/// to grow. Only what the group accepted counts, and only played world
/// days change it. Pure Dart.
class TownMoodRules {
  const TownMoodRules._();

  static TuningDef get t => tuning(TuningId.town);

  /// Text keys of the reasons (`ResidentState.why`).
  static const whyOverdueRequest = 'ui.town.mood.why.overdue_request';
  static const whyOverdueOrder = 'ui.town.mood.why.overdue_order';
  static const whyRequest = 'ui.town.mood.why.request';
  static const whyOrder = 'ui.town.mood.why.order';
  static const whyEvil = 'ui.town.mood.why.evil';
  static const whyYard = 'ui.town.mood.why.yard';

  static int moodOf(ResidentState r) =>
      (r.mood ?? t.i('moodStart')).clamp(0, 100);

  static MoodLevel levelOf(num v) => v >= t.i('moodHappy')
      ? MoodLevel.happy
      : v >= t.i('moodContent')
          ? MoodLevel.content
          : v >= t.i('moodNormal')
              ? MoodLevel.normal
              : MoodLevel.sad;

  static MoodLevel level(ResidentState r) => levelOf(moodOf(r));

  /// Text key of [l].
  static String levelKey(MoodLevel l) => switch (l) {
        MoodLevel.sad => 'ui.town.mood.sad',
        MoodLevel.normal => 'ui.town.mood.normal',
        MoodLevel.content => 'ui.town.mood.content',
        MoodLevel.happy => 'ui.town.mood.happy',
      };

  /// The residents that live in the town.
  static Iterable<ResidentState> living(TownState s) =>
      s.residents.values.where((r) => r.invited);

  /// Average mood of the town; no residents = content (never blocks).
  static double townMood(TownState s) {
    final l = living(s).toList();
    if (l.isEmpty) return math.max(t.i('moodContent'), t.i('moodStart')) * 1.0;
    return l.fold<int>(0, (a, r) => a + moodOf(r)) / l.length;
  }

  /// The town may grow (§ 4.1).
  static bool canGrow(TownState s) => townMood(s) >= t.i('moodContent');

  // ---------------- accept (§ 2) ----------------

  /// The group accepts the improvement request ([order] false) or the
  /// delivery order of [r] on [day]; `null` if there is none or it was
  /// already accepted.
  static ResidentState? accept(ResidentState r, int day,
      {required bool order}) {
    if (!r.invited) return null;
    final d = math.max(1, day);
    if (order) {
      if (r.order == null || r.orderAccepted > 0) return null;
      return r.copyWith(orderAccepted: d);
    }
    if (r.request == null || r.reqAccepted > 0) return null;
    return r.copyWith(reqAccepted: d);
  }

  /// Days left to meet what was accepted; `null` if nothing is accepted.
  static int? daysLeft(ResidentState r, int day, {required bool order}) {
    final at = order ? r.orderAccepted : r.reqAccepted;
    final open = order ? r.order != null : r.request != null;
    if (at <= 0 || !open) return null;
    final limit = t.i(order ? 'moodOrderDays' : 'moodRequestDays');
    return at + limit - day;
  }

  static bool overdue(ResidentState r, int day, {required bool order}) =>
      (daysLeft(r, day, order: order) ?? 1) < 0;

  // ---------------- changes (§ 3) ----------------

  /// Mood up or down by [by] now (a request met, an order delivered),
  /// with its reason.
  static ResidentState bump(ResidentState r, int by, String why) {
    if (!r.invited) return r;
    return r.copyWith(
        mood: (moodOf(r) + by).clamp(0, 100),
        why: [...r.why.where((w) => w != why), why]);
  }

  /// A new world [day] for [r]: overdue accepted things, evil rumors, a
  /// missing yard, or else back toward `moodStart`; and the sad streak.
  static ResidentState onDay(ResidentState r, int day,
      {bool evil = false, bool wantsYard = false}) {
    if (!r.invited) return r;
    var v = moodOf(r);
    final why = <String>[];
    if (overdue(r, day, order: false)) {
      v -= t.i('moodOverdue');
      why.add(whyOverdueRequest);
    }
    if (overdue(r, day, order: true)) {
      v -= t.i('moodOverdue');
      why.add(whyOverdueOrder);
    }
    if (evil) {
      v -= t.i('moodEvil');
      why.add(whyEvil);
    }
    if (wantsYard) {
      v -= t.i('moodYard');
      why.add(whyYard);
    }
    if (why.isEmpty) {
      final start = t.i('moodStart'), drift = t.i('moodDrift');
      if (v < start) v = math.min(start, v + drift);
      if (v > start) v = math.max(start, v - drift);
    }
    v = v.clamp(0, 100);
    final sad = levelOf(v) == MoodLevel.sad ? r.sad + 1 : 0;
    return r.copyWith(
        mood: v,
        sad: sad,
        why: why,
        unhappy: sad >= t.i('moodSadDays'));
  }

  /// Rumors that evil grows (§ 3): an echo rift open `moodEvilDays` or
  /// more.
  static bool evilRumors(TownState s, int day) {
    final days = t.i('moodEvilDays');
    return s.events.active.any((a) =>
        kWorldEvents.def(a.def)?.category == WorldEventCategory.echoPortal &&
        day - a.start >= days);
  }

  /// [onDay] for everyone who lives in the town.
  static TownState dayAll(TownState s, int day) {
    final evil = evilRumors(s, day);
    Map<String, ResidentState>? res;
    for (final r in s.residents.values) {
      if (!r.invited) continue;
      final next = onDay(r, day, evil: evil);
      if (next == r) continue;
      (res ??= {...s.residents})[r.npc] = next;
    }
    return res == null ? s : s.copyWith(residents: res);
  }

  // ---------------- town tier (§ 4.1) ----------------

  /// The tier the points give, without the mood cap.
  static int pointsTier(TownState s, [RenownConfig? cfg]) {
    final c = cfg ?? kRenown;
    return RenownRules.ladder(c.townTiers, RenownRules.townPoints(s, c)).index;
  }

  /// A new world day: an old save starts at its points; then the reached
  /// tier goes up one step when the points allow it and the residents
  /// are content. Never down.
  static TownState grow(TownState s, [RenownConfig? cfg]) {
    final pts = pointsTier(s, cfg);
    final cur = s.renown.tierReached;
    if (cur == null) {
      return s.copyWith(renown: s.renown.copyWith(tierReached: pts));
    }
    if (pts <= cur || !canGrow(s)) return s;
    return s.copyWith(renown: s.renown.copyWith(tierReached: cur + 1));
  }

  /// The points allow a higher tier but the mood holds it (§ 4.1).
  static bool held(TownState s, [RenownConfig? cfg]) {
    final cur = s.renown.tierReached;
    return cur != null && pointsTier(s, cfg) > cur && !canGrow(s);
  }
}
