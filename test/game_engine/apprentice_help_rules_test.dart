import 'package:echos_del_tiempo/game_engine/models/apprentice.dart';
import 'package:echos_del_tiempo/game_engine/models/player_profile.dart';
import 'package:echos_del_tiempo/game_engine/models/world_event.dart';
import 'package:echos_del_tiempo/game_engine/models/world_save.dart';
import 'package:echos_del_tiempo/game_engine/rules/apprentice_help_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/biome_regions.dart';
import 'package:echos_del_tiempo/game_engine/rules/progression_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/resident_rules.dart';
import 'package:echos_del_tiempo/game_engine/rules/world_event_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// The daily helps of the apprentices (apprentices.md § 7, Phase 2a).
void main() {
  /// A town on world [day] where the apprentices of [npcs] arrived on
  /// day 1.
  TownState town(List<String> npcs, {int day = 3, int seed = 7}) =>
      TownState(
        sky: SkyState(seed: seed, day: day),
        events: WorldEventsState(seed: seed * 31 + 1),
        apprentices: {
          for (final n in npcs)
            n: ApprenticeState(n, name: 'Aldo', announceDay: 0, arrivalDay: 1),
        },
      );

  // Two town events and a quiet chance: every day may bring one or none.
  const cfg = WorldEventsConfig(
    interval: 1,
    chance: 0.6,
    maxPerRoll: 1,
    events: [
      WorldEventDef(
          id: 'feria', category: WorldEventCategory.visitor, duration: 1),
      WorldEventDef(
          id: 'mercader', category: WorldEventCategory.caravan, duration: 1),
    ],
  );
  const ctx = WorldEventContext();

  group('Velda: rumor del día', () {
    test('solo con el aprendiz en el pueblo', () {
      expect(ApprenticeHelpRules.rumor(town(const []), 3), isNull);
      expect(ApprenticeHelpRules.rumor(town(const ['ilda']), 3), isNull);
      // Announced but not arrived yet.
      final s = town(const ['velda']);
      expect(ApprenticeHelpRules.rumor(s, 0), isNull);
      expect(ApprenticeHelpRules.rumor(s, 3), isNotNull);
    });

    test('uno por día, determinista por semilla, y varía', () {
      final a = town(const ['velda'], seed: 5), b = town(const ['velda'], seed: 5);
      final seen = <int>{};
      for (var d = 1; d < 60; d++) {
        final r = ApprenticeHelpRules.rumor(a, d)!;
        expect(r, ApprenticeHelpRules.rumor(b, d));
        expect(r, inInclusiveRange(0, kApprenticeRumors - 1));
        seen.add(r);
      }
      expect(seen.length, greaterThan(kApprenticeRumors ~/ 2));
    });
  });

  group('Ilda: poción del día', () {
    final p = PlayerProfile(name: 'Ana', classId: 'guerrero', level: 5);

    test('solo con el aprendiz en el pueblo', () {
      expect(ApprenticeHelpRules.takeGift(town(const ['velda']), 'Ana', p),
          isNull);
      final got = ApprenticeHelpRules.takeGift(town(const ['ilda']), 'Ana', p);
      expect(got, isNotNull);
      expect(got!.$2.aethers, p.aethers + 1);
    });

    test('una vez por día y por jugador; al día siguiente otra', () {
      final s = town(const ['ilda']);
      final (s1, p1) = ApprenticeHelpRules.takeGift(s, 'Ana', p)!;
      expect(ApprenticeHelpRules.giftReady(s1, 'Ana'), isFalse);
      expect(ApprenticeHelpRules.takeGift(s1, 'Ana', p1), isNull);
      // Another player still has theirs.
      expect(ApprenticeHelpRules.takeGift(s1, 'Beto', p), isNotNull);
      // The next day, a new one.
      final next = s1.copyWith(sky: s1.sky.copyWith(day: 4));
      expect(ApprenticeHelpRules.takeGift(next, 'Ana', p1), isNotNull);
    });

    test('con la pila llena se queda en el cofre', () {
      final full = p.copyWith(aethers: ProgressionRules.maxItems);
      final s = town(const ['ilda']);
      expect(ApprenticeHelpRules.takeGift(s, 'Ana', full), isNull);
      expect(ApprenticeHelpRules.giftReady(s, 'Ana'), isTrue);
    });

    test('lo tomado sobrevive al guardado', () {
      final (s1, _) =
          ApprenticeHelpRules.takeGift(town(const ['ilda']), 'Ana', p)!;
      final back = TownState.fromJson(s1.toJson());
      expect(ApprenticeHelpRules.giftReady(back, 'Ana'), isFalse);
      expect(ApprenticeHelpRules.giftReady(back, 'Beto'), isTrue);
    });
  });

  group('Oren: predicción de mañana', () {
    test('solo con el aprendiz en el pueblo', () {
      final none = ApprenticeHelpRules.onDay(town(const ['ilda']), 3, cfg, ctx);
      expect(none.apprentices['ilda']!.forecast, isNull);
      expect(ApprenticeHelpRules.forecastToday(none, 3), isNull);
      final s = ApprenticeHelpRules.onDay(town(const ['oren']), 3, cfg, ctx);
      expect(ApprenticeHelpRules.forecastToday(s, 3), isNotNull);
      // Yesterday's forecast is not today's.
      expect(ApprenticeHelpRules.forecastToday(s, 4), isNull);
    });

    test('una vez por día', () {
      final s = ApprenticeHelpRules.onDay(town(const ['oren']), 3, cfg, ctx);
      final hacked = s.copyWith(apprentices: {
        'oren': s.apprentices['oren']!.copyWith(forecast: 'x')
      });
      expect(ApprenticeHelpRules.onDay(hacked, 3, cfg, ctx), same(hacked));
      final next = ApprenticeHelpRules.onDay(hacked, 4, cfg, ctx);
      expect(next.apprentices['oren']!.forecastDay, 4);
    });

    test('determinista por semilla', () {
      for (var d = 1; d < 30; d++) {
        expect(
            ApprenticeHelpRules.forecast(
                town(const ['oren'], seed: 9), d, cfg, ctx),
            ApprenticeHelpRules.forecast(
                town(const ['oren'], seed: 9), d, cfg, ctx));
      }
    });

    test('acierta el 75 % de los días (con tolerancia)', () {
      const days = 2000;
      var right = 0, quiet = 0;
      final s = town(const ['oren'], seed: 13);
      for (var d = 1; d <= days; d++) {
        final real = ApprenticeHelpRules.truth(s, d, cfg, ctx);
        if (real.isEmpty) quiet++;
        final said = ApprenticeHelpRules.forecast(s, d, cfg, ctx);
        expect(said == real, ApprenticeHelpRules.rightOn(s.sky.seed, d));
        if (said == real) right++;
        // A wrong answer is still plausible: an event of the catalog or
        // a quiet day.
        expect(['', 'feria', 'mercader'], contains(said));
      }
      expect(right / days, closeTo(0.75, 0.03));
      // Both quiet and busy days happen.
      expect(quiet, inExclusiveRange(0, days));
    });

    test('la verdad es lo que el día siguiente realmente trae', () {
      final s = town(const ['oren'], seed: 21);
      for (var d = 1; d < 40; d++) {
        final (_, started) =
            WorldEventRules.onDay(s.events, d + 1, cfg, ctx: ctx);
        final real = ApprenticeHelpRules.truth(s, d, cfg, ctx);
        expect(real, started.isEmpty ? '' : started.first.def);
      }
    });

    test('guardado ida y vuelta, y JSON viejo sin predicción', () {
      final s = ApprenticeHelpRules.onDay(town(const ['oren']), 3, cfg, ctx);
      final back = TownState.fromJson(s.toJson());
      expect(back.apprentices, s.apprentices);
      expect(ApprenticeHelpRules.forecastToday(back, 3),
          ApprenticeHelpRules.forecastToday(s, 3));
      final raw = s.toJson();
      final apr = (raw['apr'] as List).cast<Map>();
      for (final a in apr) {
        a.remove('fc');
        a.remove('fd');
      }
      final old = TownState.fromJson(raw);
      expect(old.apprentices['oren']!.forecast, isNull);
    });
  });

  // ---------------- Phase 2b (apprentices.md § 8) ----------------

  group('Brann: fusión gratis cada 3 días', () {
    test('solo con el aprendiz en el pueblo', () {
      expect(ApprenticeHelpRules.freeFusionIn(town(const ['ilda']), 'Ana'),
          isNull);
      expect(ApprenticeHelpRules.freeFusionReady(town(const ['ilda']), 'Ana'),
          isFalse);
      // Announced, not arrived yet.
      expect(
          ApprenticeHelpRules.freeFusionReady(
              town(const ['brann'], day: 0), 'Ana'),
          isFalse);
      expect(ApprenticeHelpRules.freeFusionReady(town(const ['brann']), 'Ana'),
          isTrue);
    });

    test('una cada 3 días por jugador', () {
      var s = town(const ['brann'], day: 3);
      s = ApprenticeHelpRules.useFreeFusion(s, 'Ana');
      TownState on(int d) => s.copyWith(sky: s.sky.copyWith(day: d));
      expect(ApprenticeHelpRules.freeFusionIn(on(3), 'Ana'), 3);
      expect(ApprenticeHelpRules.freeFusionReady(on(4), 'Ana'), isFalse);
      expect(ApprenticeHelpRules.freeFusionIn(on(5), 'Ana'), 1);
      expect(ApprenticeHelpRules.freeFusionReady(on(6), 'Ana'), isTrue);
      // Another player keeps theirs.
      expect(ApprenticeHelpRules.freeFusionReady(on(3), 'Beto'), isTrue);
    });

    test('gratis = no se gasta oro (sí lo demás)', () {
      final p = PlayerProfile(
          name: 'Ana', classId: 'guerrero', level: 5, credits: 50);
      // A paid step: 200 gold and one aether.
      PlayerProfile? paid(PlayerProfile q) => q.credits < 200
          ? null
          : q.copyWith(credits: q.credits - 200, aethers: q.aethers + 1);
      expect(paid(p), isNull);
      final got = ApprenticeHelpRules.withoutGold(p, paid)!;
      expect(got.credits, 50);
      expect(got.aethers, p.aethers + 1);
      // Nothing to make free: no gold charged, or the step fails.
      expect(ApprenticeHelpRules.withoutGold(p, (q) => q), isNull);
      expect(ApprenticeHelpRules.withoutGold(p, (q) => null), isNull);
    });

    test('se guarda y un guardado viejo carga sin usos', () {
      final s = ApprenticeHelpRules.useFreeFusion(
          town(const ['brann'], day: 4), 'Ana');
      final back = TownState.fromJson(s.toJson());
      expect(back.apprentices['brann']!.uses, {'fuse:Ana': 4});
      expect(back.apprentices['brann'], s.apprentices['brann']);
      expect(ApprenticeHelpRules.freeFusionReady(back, 'Ana'), isFalse);
      final raw = s.apprentices['brann']!.toJson()..remove('u');
      expect(ApprenticeState.fromJson(raw)!.uses, isEmpty);
    });
  });

  group('Tiendas: minerales raros y semillas raras', () {
    test('Brann: minerales de los niveles altos, solo con el aprendiz', () {
      expect(ApprenticeHelpRules.wares(town(const []), 'brann', 3), isEmpty);
      final w = ApprenticeHelpRules.wares(town(const ['brann']), 'brann', 3);
      expect(w.keys, containsAll(ApprenticeHelpRules.brannRare));
      expect(w.values.every((v) => v > 0), isTrue);
      final n = biomeNpc('brann')!;
      expect(ResidentRules.townStock(town(const []), n, 0)['ore_echo'],
          isNull);
      expect(ResidentRules.townStock(town(const ['brann']), n, 0)['ore_echo'],
          w['ore_echo']);
    });

    test('Ilda: la rara y la legendaria del bosque', () {
      expect(ApprenticeHelpRules.wares(town(const ['velda']), 'ilda', 3),
          isEmpty);
      final w = ApprenticeHelpRules.wares(town(const ['ilda']), 'ilda', 3);
      expect(w['arandano_sombra'], 110);
      expect(w['seta_reloj'], 330);
    });
  });

  group('Velda: sala secreta marcada', () {
    test('solo con el aprendiz en el pueblo', () {
      expect(ApprenticeHelpRules.marksSecrets(town(const ['ilda']), 3),
          isFalse);
      expect(ApprenticeHelpRules.marksSecrets(town(const ['velda']), 0),
          isFalse);
      expect(ApprenticeHelpRules.marksSecrets(town(const ['velda']), 3),
          isTrue);
    });
  });

  group('Kael: muñeco de práctica', () {
    test('sin aprendiz o sin casa no hay muñeco', () {
      expect(ApprenticeHelpRules.dummyAt(town(const []), 3), isNull);
      // The apprentice without Kael's house in this town: nowhere to stand.
      expect(ApprenticeHelpRules.dummyAt(town(const ['kael']), 3), isNull);
    });

    test('el número sale del ataque, determinista, y no da nada', () {
      for (var n = 0; n < 50; n++) {
        final (d, crit) = ApprenticeHelpRules.dummyHit(100, 0, 2, n);
        expect(crit, isFalse);
        expect(d, inInclusiveRange(90, 110));
        expect(ApprenticeHelpRules.dummyHit(100, 0, 2, n), (d, crit));
      }
      final (d, crit) = ApprenticeHelpRules.dummyHit(100, 1, 2, 3);
      expect(crit, isTrue);
      expect(d, inInclusiveRange(180, 220));
    });
  });
}
