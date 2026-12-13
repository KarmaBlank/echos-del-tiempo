import '../../support/legacy_solo_mode.dart';
import 'dart:collection';

import 'package:echos_del_tiempo/core/audio/music/music_catalog.dart';
import 'package:echos_del_tiempo/core/audio/music/music_service.dart';
import 'package:echos_del_tiempo/features/combat/presentation/scene/ult_cinematic.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_controller.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_music.dart';
import 'package:echos_del_tiempo/features/world/presentation/session_view.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_command.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_event.dart';
import 'package:echos_del_tiempo/game_engine/models/battle_state.dart';
import 'package:echos_del_tiempo/game_engine/models/game_session.dart';
import 'package:echos_del_tiempo/game_engine/models/profile_store.dart';
import 'package:echos_del_tiempo/game_engine/rules/map_generator.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/audio/fake_music_player.dart';
import '../../game_engine/session_test_helpers.dart';
import 'world_test_helpers.dart';

/// Field track of zone [z]: biome zones play their dungeon variant.
String _field(int z) =>
    Music.biomeZones.contains(z) ? Music.dungeon(z) : Music.zone(z);

/// The battle theme of the first battle of a session (id 1).
final _battle = MusicSelector.battleVariant(1);

void main() {
  useTimelineSoloDefault();
  test('de noche suena la variante calma del pueblo; la pesca gana', () {
    expect(
        MusicSelector.trackFor(
            mode: SessionMode.lobby, inTown: true, night: true),
        Music.townNight);
    expect(
        MusicSelector.trackFor(
            mode: SessionMode.lobby, inTown: true, night: true, fishing: true),
        Music.fishing);
    expect(
        MusicSelector.trackFor(
            mode: SessionMode.lobby, inTown: false, night: true),
        Music.overworld);
  });

  group('MusicSelector.trackFor', () {
    test('pueblo, mapa del mundo, preparación y resultado', () {
      expect(MusicSelector.trackFor(mode: SessionMode.lobby, inTown: true),
          Music.town);
      expect(MusicSelector.trackFor(mode: SessionMode.lobby, inTown: false),
          Music.overworld);
      expect(MusicSelector.trackFor(mode: SessionMode.prep, inTown: false),
          Music.town);
      expect(MusicSelector.trackFor(mode: SessionMode.result), Music.town);
    });

    test('pescando en el pueblo suena la variante de ocarina', () {
      expect(
          MusicSelector.trackFor(
              mode: SessionMode.lobby, inTown: true, fishing: true),
          Music.fishing);
      expect(
          MusicSelector.trackFor(
              mode: SessionMode.lobby, inTown: false, fishing: true),
          // Outside the town: the calm piece (cozy_life.md § 1).
          Music.cozy);
      expect(MusicSelector.trackFor(mode: SessionMode.prep, fishing: true),
          Music.town);
      expect(kMusicCatalog.containsKey(Music.fishing), isTrue);
    });

    test('cada zona en el campo (y en la pausa de nivel)', () {
      for (var z = 1; z <= 10; z++) {
        expect(
            MusicSelector.trackFor(mode: SessionMode.field, zone: z), _field(z));
        expect(MusicSelector.trackFor(mode: SessionMode.levelUp, zone: z),
            _field(z));
        expect(kMusicCatalog.containsKey(Music.zone(z)), isTrue, reason: '$z');
      }
    });

    test('las zonas 6–10 tienen pieza propia (no prestada)', () {
      expect([
        for (var z = 6; z <= 10; z++)
          MusicSelector.trackFor(
              mode: SessionMode.field, zone: z, theme: 'abismo'),
      ], [
        'zone6',
        'zone7.dungeon',
        'zone8',
        'zone9.dungeon',
        'zone10'
      ]);
    });

    test('misiones sin zona por el tema del mapa', () {
      for (final (theme, z) in [
        ('pradera', 1),
        ('bosque', 2),
        ('ruinas', 3),
        ('cavernas', 4),
        ('fortaleza', 5),
        ('laberinto', 6),
        ('grieta', 7),
        ('cementerio', 8),
        ('abismo', 9),
        ('corazon', 10),
        ('otro', 3),
        (null, 3),
      ]) {
        expect(
            MusicSelector.trackFor(
                mode: SessionMode.field, zone: 0, theme: theme),
            _field(z),
            reason: '$theme');
      }
    });

    test('batalla y jefe', () {
      expect(MusicSelector.trackFor(mode: SessionMode.battle, zone: 2),
          MusicSelector.battleVariant(0));
      expect(
          MusicSelector.trackFor(mode: SessionMode.battle, zone: 2, boss: true),
          Music.zoneBoss(2));
      expect(
          MusicSelector.trackFor(
              mode: SessionMode.battle,
              zone: 7,
              boss: true,
              bossId: 'bestiaMagma'),
          Music.zoneBoss(7));
    });

    test('jefe final: el Devorador tiene su variante', () {
      expect(
          MusicSelector.trackFor(
              mode: SessionMode.battle,
              zone: 10,
              boss: true,
              bossId: MusicSelector.finalBossId),
          Music.bossFinal);
      expect(MusicSelector.finalBossId, 'devorador');
      expect(kMusicCatalog.containsKey(Music.bossFinal), isTrue);
      // Sin jefe (un común del Corazón del Tiempo) es la de batalla.
      expect(
          MusicSelector.trackFor(
              mode: SessionMode.battle, zone: 10, bossId: 'devorador'),
          MusicSelector.battleVariant(0));
    });

    test('Jefes del Abismo: su pieza; el secreto, la suya (v0.8)', () {
      for (final id in const [
        'golemAbismo',
        'hechiceraAbismo',
        'espectroAbismo',
        'devoradorAbismo'
      ]) {
        expect(
            MusicSelector.trackFor(
                mode: SessionMode.battle, zone: 3, boss: true, bossId: id),
            Music.bossAbyss,
            reason: id);
      }
      expect(
          MusicSelector.trackFor(
              mode: SessionMode.battle, boss: true, bossId: 'ecoPrimordial'),
          Music.bossSecret);
      expect(MusicSelector.isBattleTrack(Music.bossAbyss), isTrue);
      expect(MusicSelector.isBattleTrack(Music.bossSecret), isTrue);
      expect(kMusicCatalog.keys, containsAll([Music.bossAbyss, Music.bossSecret]));
    });

    test('el id del jefe sale del enemigo marcado como jefe', () {
      Combatant enemy(String type, {bool boss = false}) => Combatant(
          id: type,
          name: type,
          isPlayer: false,
          hp: 10,
          maxHp: 10,
          speed: 1,
          attack: 1,
          critChance: 0,
          enemyType: type,
          boss: boss);
      expect(MusicSelector.bossIdOf(null), isNull);
      expect(
          MusicSelector.bossIdOf(
              BattleState(party: [], enemies: [enemy('heraldoEras')])),
          isNull);
      expect(
          MusicSelector.bossIdOf(BattleState(party: [], enemies: [
            enemy('fragmentoTiempo'),
            enemy('devorador', boss: true),
          ])),
          'devorador');
    });

    test('pueblo con histéresis en el borde', () {
      expect(MusicSelector.inTown(25, 13, wasInTown: false), isTrue);
      expect(MusicSelector.inTown(26, 5, wasInTown: false), isFalse);
      // Saliendo: recién a 2 tiles del borde deja de ser pueblo.
      expect(MusicSelector.inTown(27, 5, wasInTown: true), isTrue);
      expect(MusicSelector.inTown(28, 5, wasInTown: true), isFalse);
      expect(MusicSelector.inTown(5, 15, wasInTown: true), isTrue);
      expect(MusicSelector.inTown(5, 16, wasInTown: true), isFalse);
    });

    test('duración del duck: la ULT más larga del paso', () {
      final player = ultScriptFor('ult_espada').totalMs;
      expect(MusicSelector.ultMs(const [DamageEvent('e1', 3)]), 0);
      expect(
          MusicSelector.ultMs(const [
            ActionEvent('p', BattleActionKind.ultimate, skillId: 'ult_espada'),
          ]),
          player);
      expect(MusicSelector.ultMs(const [EnemyUltEvent('e1', 'x', 'X')]),
          kDefaultUltScript.totalMs);
    });
  });

  group('SessionMusic con una sesión real', () {
    SessionController? c;

    tearDown(() {
      final ctrl = c;
      if (ctrl != null && ctrl.mounted) ctrl.dispose();
      c = null;
    });

    test('pueblo → mapa → zona → batalla → victoria → ... → resultado',
        () async {
      final ctrl = c = SessionController(
        engine: sessionEngine(),
        store: InMemoryProfileStore(),
        clock: const SessionClock(autoStart: false),
      );
      await ctrl.start();
      final music = _RecMusic();
      final sm = SessionMusic(music,
          localId: ctrl.localId,
          themeOf: (id) => ctrl.engine.catalog.mission(id)?.theme);
      final jingles = music.played;
      final tracks = <String>[];
      final won = <int>{}, lost = <int>{};
      final remove = ctrl.addListener((v) {
        sm.onView(v);
        final b = v?.session.battle;
        final o = b?.state.outcome;
        if (b != null && o != null) (o.victory ? won : lost).add(b.id);
        final t = music.current;
        if (t != null && (tracks.isEmpty || tracks.last != t)) tracks.add(t);
        music.tick(0.05);
      });
      addTearDown(remove);

      // Arranca en el pueblo.
      expect(music.current, Music.town);

      // v0.21.0: sin overworld, cualquier rincón del pueblo es pueblo.
      const ts = MapGenerator.tileSize;
      ctrl.teleport(30.0 * ts, 18.0 * ts);
      ctrl.advance(0.05);
      expect(ctrl.view!.mode, SessionMode.lobby);
      expect(music.current, Music.town);

      // Misión de la pradera.
      ctrl.proposeMission('m1');
      ctrl.advance(0.1);
      expect(music.current, Music.town, reason: 'preparación');
      ctrl.setReady(true);
      ctrl.advance(0.1);
      expect(ctrl.view!.mode, SessionMode.field);
      expect(music.current, Music.zone(1));

      startBattleWithFirstGroup(ctrl);
      expect(ctrl.view!.mode, SessionMode.battle);
      expect(music.current, _battle);

      playUntilResult(ctrl);
      expect(ctrl.view!.mode, SessionMode.result);
      expect(music.current, Music.town);
      expect(
          tracks,
          containsAllInOrder([
            Music.town,
            Music.zone(1),
            _battle,
            Music.boss,
            Music.town,
          ]));
      // Un jingle por batalla terminada; el resultado no repite el de la
      // última (la del jefe).
      expect(won.length + lost.length, greaterThanOrEqualTo(2));
      expect(jingles.where((j) => j == Music.victory).length, won.length);
      expect(jingles.where((j) => j == Music.defeat).length, lost.length);
    });

    test('subir de nivel toca su jingle después de la victoria', () async {
      final ctrl = c = SessionController(
        engine: sessionEngine(),
        store: InMemoryProfileStore(),
        clock: const SessionClock(autoStart: false),
      );
      await ctrl.start();
      final music = _RecMusic();
      final sm = SessionMusic(music,
          localId: ctrl.localId,
          themeOf: (id) => ctrl.engine.catalog.mission(id)?.theme);
      addTearDown(ctrl.addListener(sm.onView));
      ctrl.proposeMission('m1');
      ctrl.advance(0.05);
      ctrl.setReady(true);
      ctrl.advance(0.05);
      for (var i = 0; i < 6 && ctrl.view!.mode != SessionMode.levelUp; i++) {
        if (ctrl.view!.mode != SessionMode.field) break;
        startBattleWithFirstGroup(ctrl);
        while (ctrl.view!.mode == SessionMode.battle) {
          if (ctrl.view!.myTurn) ctrl.battleCommand(const AttackCommand());
          ctrl.advance(0.05);
        }
      }
      expect(ctrl.view!.mode, SessionMode.levelUp);
      expect(music.played.sublist(music.played.length - 2),
          [Music.victory, '${Music.levelUp}!'],
          reason: 'la pantalla de nivel corta la victoria');
      expect(music.jingle, Music.levelUp);
      expect(music.current, Music.zone(1));
    });
  });

  group('fin de batalla: jingles y pieza de fondo (reloj falso)', () {
    SessionView view(GameSession s) =>
        SessionView(session: s, localId: 'p0', map: MapGenerator.town());

    Combatant enemy() => Combatant(
        id: 'e1',
        name: 'e1',
        isPlayer: false,
        hp: 10,
        maxHp: 10,
        speed: 1,
        attack: 1,
        critChance: 0,
        enemyType: 'slime');

    GameSession session(SessionMode mode,
            {int level = 1,
            BattleOutcome? outcome,
            MissionResult? result,
            double hold = 0}) =>
        GameSession(
          mode: mode,
          players: LinkedHashMap.of({
            'p0': SessionPlayer(
                id: 'p0',
                profile: newProfile('Ana', 'guerrero').copyWith(level: level),
                x: 0,
                y: 0,
                hp: 10,
                mp: 10,
                maxHp: 10,
                maxMp: 10),
          }),
          battle: mode == SessionMode.battle
              ? SessionBattle(
                  id: 1,
                  state: BattleState(
                      party: const [], enemies: [enemy()], outcome: outcome),
                  fieldEnemyId: 0,
                  boss: false,
                  elite: false,
                  endHold: hold)
              : null,
          result: result,
        );

    late _RecMusic music;
    late SessionMusic sm;

    /// Avanza el reloj falso [seconds] en pasos de 40 ms.
    void run(double seconds) {
      for (var t = 0.0; t < seconds - 1e-9; t += 0.04) {
        music.tick(0.04);
      }
    }

    /// El deck de bucle que tiene la pieza [id] (-1 si ninguno).
    int deckOf(String id) =>
        music.deckTrack(0) == id ? 0 : (music.deckTrack(1) == id ? 1 : -1);

    double secondsOf(String id) =>
        kMusicCatalog[id]!.seconds + MusicService.jingleTailSeconds;

    const won = BattleOutcome(victory: true, xp: 10);
    final zone = Music.dungeon(3); // sin misión: tema por defecto (mazmorra)
    const bed = MusicService.jingleBedLevel;

    setUp(() {
      music = _RecMusic()..volume = 1;
      sm = SessionMusic(music, localId: 'p0')
        ..onView(view(session(SessionMode.field)));
      run(2);
      sm.onView(view(session(SessionMode.battle)));
      run(2);
      expect(music.current, _battle);
    });

    test(
        'victoria: la batalla se corta, el jingle suena entero y la zona '
        'vuelve de fondo', () {
      sm.onView(view(session(SessionMode.battle, outcome: won)));
      expect(music.played, [Music.victory]);
      expect(music.jingle, Music.victory);
      expect(music.current, zone, reason: 'la zona entra ya, de fondo');
      expect(music.bedHeld, isTrue);
      final battleDeck = deckOf(_battle);
      run(0.2);
      expect(deckOf(_battle), -1, reason: 'cortada en ≤ 200 ms');
      expect(music.player.track[battleDeck], isNull);
      run(1.5);
      expect(music.deckVolume(deckOf(zone)), closeTo(bed, 1e-9),
          reason: 'de fondo, baja');
      // Vuelta al campo mientras suena el jingle: no lo corta.
      sm.onView(view(session(SessionMode.field)));
      expect(music.bedHeld, isFalse);
      expect(music.jingle, Music.victory);
      run(0.5);
      expect(music.deckVolume(deckOf(zone)), closeTo(bed, 1e-9));
      // Termina el jingle (entero) y la zona vuelve en ~1 s.
      run(secondsOf(Music.victory) - 2.2 - 0.1);
      expect(music.jingle, Music.victory, reason: 'suena entero');
      run(0.2);
      expect(music.jingle, isNull);
      run(0.5);
      expect(music.deckVolume(deckOf(zone)), inExclusiveRange(bed, 1.0));
      run(0.6);
      expect(music.deckVolume(deckOf(zone)), 1);
      expect(music.played, [Music.victory], reason: 'nada se repite');
    });

    test(
        'ULT / dúo que mata al último: ni jingle ni corte hasta que termina '
        'la cinemática', () {
      // El motor ya tiene el desenlace, pero el golpe se sigue viendo.
      for (final hold in [2.3, 1.2, 0.04]) {
        sm.onView(view(session(SessionMode.battle, outcome: won, hold: hold)));
        run(0.04);
      }
      expect(music.played, isEmpty);
      expect(music.current, _battle);
      expect(music.bedHeld, isFalse);
      sm.onView(view(session(SessionMode.battle, outcome: won)));
      expect(music.played, [Music.victory]);
      expect(music.current, zone);
      sm.onView(view(session(SessionMode.battle, outcome: won)));
      expect(music.played, [Music.victory], reason: 'una sola vez');
    });

    test('vuelta de la victoria: el resultado en el campo no repite el '
        'jingle', () {
      sm.onView(view(session(SessionMode.battle, outcome: won)));
      final lap = MissionResult(
        id: 9,
        missionId: 'z3',
        missionName: 'Grieta',
        success: true,
        rank: MissionRank.a,
        time: 100,
        xp: 0,
        credits: 0,
        bonus: 0,
        bonusPercent: 0,
        kos: 0,
        elites: 0,
        eliteDrops: const [],
        drops: const {},
        zone: 3,
        unlocked: const {},
      );
      for (var i = 0; i < 5; i++) {
        sm.onView(view(session(SessionMode.field, result: lap)));
        run(3);
      }
      expect(music.played.where((m) => m == Music.victory).length, 1);
    });

    test('derrota tras una ULT enemiga: espera igual', () {
      const lost = BattleOutcome(victory: false);
      sm.onView(view(session(SessionMode.battle, outcome: lost, hold: 2.3)));
      expect(music.played, isEmpty);
      expect(music.current, _battle);
      sm.onView(view(session(SessionMode.battle, outcome: lost)));
      expect(music.played, [Music.defeat]);
    });

    test('subida de nivel: la pantalla corta la victoria y entra su jingle',
        () {
      // El nivel sube con el desenlace (todavía en la batalla).
      sm.onView(view(session(SessionMode.battle, outcome: won, level: 2)));
      expect(music.played, [Music.victory], reason: 'nivel en espera');
      run(1);
      expect(music.jingle, Music.victory);
      // Se cierra la batalla: pantalla de subida de nivel.
      sm.onView(view(session(SessionMode.levelUp, level: 2)));
      expect(music.played, [Music.victory, '${Music.levelUp}!']);
      expect(music.jingle, Music.levelUp);
      expect(music.player.calls.last, 'play 2 ${Music.levelUp}');
      expect(music.current, zone);
      // Termina el jingle de nivel pero la pantalla sigue: retenido.
      run(secondsOf(Music.levelUp) + 0.1);
      expect(music.jingle, isNull);
      run(2);
      expect(music.deckVolume(deckOf(zone)), closeTo(bed, 1e-9),
          reason: 'la pantalla de nivel sigue abierta');
      // Se reparten los puntos: vuelve al campo y la zona sube.
      sm.onView(view(session(SessionMode.field, level: 2)));
      run(MusicService.jingleReturnSeconds + 0.05);
      expect(music.deckVolume(deckOf(zone)), 1);
      expect(music.played, [Music.victory, '${Music.levelUp}!']);
    });

    test('nivel sin pantalla (vuelve al campo): va en cola, no corta', () {
      sm.onView(view(session(SessionMode.battle, outcome: won, level: 2)));
      sm.onView(view(session(SessionMode.field, level: 2)));
      expect(music.jingle, Music.victory);
      expect(music.queuedJingles, [Music.levelUp]);
    });

    test(
        'derrota: jingle entero, la batalla se corta y el resultado retiene '
        'la música de fondo', () {
      sm.onView(view(session(SessionMode.battle,
          outcome: const BattleOutcome(victory: false))));
      expect(music.played, [Music.defeat]);
      run(0.2);
      expect(deckOf(_battle), -1);
      sm.onView(
          view(session(SessionMode.result, result: _result(success: false))));
      expect(music.played, [Music.defeat], reason: 'no repite');
      expect(music.jingle, Music.defeat, reason: 'el cambio de modo no corta');
      expect(music.current, Music.town);
      run(secondsOf(Music.defeat) + 2);
      expect(music.jingle, isNull);
      expect(music.deckVolume(deckOf(Music.town)), closeTo(bed, 1e-9),
          reason: 'resultados abiertos');
      sm.onView(view(session(SessionMode.lobby)));
      run(MusicService.jingleReturnSeconds + 0.05);
      expect(music.deckVolume(deckOf(Music.town)), 1);
    });
  });

  group('jingles del resultado', () {
    SessionView view(GameSession s) =>
        SessionView(session: s, localId: 'p0', map: MapGenerator.town());

    GameSession session(SessionMode mode, {MissionResult? result}) =>
        GameSession(
          mode: mode,
          players: LinkedHashMap.of({
            'p0': SessionPlayer(
                id: 'p0',
                profile: newProfile('Ana', 'guerrero'),
                x: 0,
                y: 0,
                hp: 10,
                mp: 10,
                maxHp: 10,
                maxMp: 10),
          }),
          result: result,
        );

    MissionResult result({required bool success, Map<String, int>? unlocked}) =>
        MissionResult(
          id: 7,
          missionId: 'z2',
          missionName: 'Bosque Hondo',
          success: success,
          rank: success ? MissionRank.a : MissionRank.d,
          time: 100,
          xp: 0,
          credits: 0,
          bonus: 0,
          bonusPercent: 0,
          kos: 0,
          elites: 0,
          eliteDrops: const [],
          drops: const {},
          zone: 2,
          unlocked: unlocked ?? const {},
        );

    test('misión ganada sin batalla final: victoria + zona desbloqueada', () {
      final music = _RecMusic();
      final sm = SessionMusic(music, localId: 'p0')
        ..onView(view(session(SessionMode.field)))
        ..onView(view(session(SessionMode.result,
            result: result(success: true, unlocked: {'p0': 3}))));
      expect(music.played, [Music.victory, Music.zoneUnlocked]);
      // La misma pantalla de resultado no vuelve a sonar.
      sm.onView(view(session(SessionMode.result,
          result: result(success: true, unlocked: {'p0': 3}))));
      expect(music.played, [Music.victory, Music.zoneUnlocked]);
      expect(music.current, Music.town);
    });

    test('la zona que desbloquea otro jugador no suena', () {
      final music = _RecMusic();
      SessionMusic(music, localId: 'p0')
        ..onView(view(session(SessionMode.field)))
        ..onView(view(session(SessionMode.result,
            result: result(success: true, unlocked: {'p1': 3}))));
      expect(music.played, [Music.victory]);
    });

    test('misión fallada: derrota', () {
      final music = _RecMusic();
      SessionMusic(music, localId: 'p0')
        ..onView(view(session(SessionMode.field)))
        ..onView(
            view(session(SessionMode.result, result: result(success: false))));
      expect(music.played, [Music.defeat]);
    });

    test('lo que ya pasó antes de mirar no suena (unirse a mitad)', () {
      final music = _RecMusic();
      SessionMusic(music, localId: 'p0').onView(view(session(SessionMode.result,
          result: result(success: true, unlocked: {'p0': 3}))));
      expect(music.played, isEmpty);
      expect(music.current, Music.town);
    });
  });
}

MissionResult _result({required bool success}) => MissionResult(
      id: 9,
      missionId: 'z2',
      missionName: 'Bosque Hondo',
      success: success,
      rank: success ? MissionRank.a : MissionRank.d,
      time: 100,
      xp: 0,
      credits: 0,
      bonus: 0,
      bonusPercent: 0,
      kos: 0,
      elites: 0,
      eliteDrops: const [],
      drops: const {},
      zone: 2,
      unlocked: const {},
    );

/// Música con el reproductor falso que registra los jingles pedidos (los
/// que cortan al anterior, con `!`).
class _RecMusic extends MusicService {
  _RecMusic() : this._(FakeMusicPlayer());
  _RecMusic._(this.player) : super(player: player, autoTick: false);

  final FakeMusicPlayer player;
  final played = <String>[];

  @override
  void playJingle(String id, {bool interrupt = false}) {
    played.add(interrupt ? '$id!' : id);
    super.playJingle(id, interrupt: interrupt);
  }
}
